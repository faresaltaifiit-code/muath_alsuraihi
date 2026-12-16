import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'mushaf_remote_manifest.dart';
import 'mushaf_prefetch_window.dart';

/// Verified temporary reading cache and separately managed permanent downloads.
class MushafRemoteStore {
  MushafRemoteStore({required Future<Directory> Function() directory,
    Future<Directory> Function()? permanentDirectory,
    Future<Uint8List> Function(Uri, int)? fetch})
    : _directory = directory, _permanentDirectory = permanentDirectory,
      _fetch = fetch ?? _download;

  static final instance = MushafRemoteStore(directory: () async {
    final root = await getTemporaryDirectory();
    return Directory('${root.path}/mushaf-original-v1');
  }, permanentDirectory: () async {
    final root = await getApplicationSupportDirectory();
    final folder = Directory('${root.path}/mushaf-original-v1');
    await folder.create(recursive: true);
    if (Platform.isIOS) {
      await const MethodChannel('mushaf_vector_view/storage')
          .invokeMethod<void>('excludeDownloadsFromBackup');
    }
    return folder;
  });
  static bool get pilotEnabled => (Platform.isIOS || Platform.isAndroid) &&
      const bool.fromEnvironment('MUSHAF_REMOTE_PILOT');
  static int get totalBytes => mushafRemotePages.values.fold(0, (sum, e) => sum + e.$1);
  Future<Directory>? _permanentRoot;
  Future<Directory> _persistent() async {
    if (_permanentDirectory == null) throw StateError('Permanent storage not configured');
    try {
      return await (_permanentRoot ??= _permanentDirectory());
    } catch (_) { _permanentRoot = null; rethrow; }
  }
  Future<Directory> offlineDirectory() => _persistent();
  Future<File?> verifiedPermanent(int page) async {
    if (_permanentDirectory == null) return null;
    final folder = await _persistent();
    final file = File('${folder.path}/${fileName(page)}');
    try {
      if (!await file.exists()) return null;
      final entry = mushafRemotePages[page]!;
      if (await file.length() == entry.$1 &&
          await compute(_isValid, (page, await file.readAsBytes()))) return file;
      return null;
    } on FileSystemException { return null; }
  }
  final Map<int, Future<File>> _saving = {};
  Future<File> savePermanently(int page) {
    if (!mushafRemotePages.containsKey(page)) {
      return Future.error(ArgumentError.value(page, 'page'));
    }
    final reading = _inFlight[page];
    return _saving.putIfAbsent(page, () async {
      try {
        final existing = await verifiedPermanent(page);
        if (existing != null) return existing;
        Uint8List? cached;
        if (reading != null) {
          cached = await (await reading).readAsBytes();
        } else {
          final folder = await _directory();
          final file = File('${folder.path}/${fileName(page)}');
          if (await file.exists() && await file.length() == mushafRemotePages[page]!.$1) {
            final candidate = await file.readAsBytes();
            if (await compute(_isValid, (page, candidate))) cached = candidate;
          }
        }
        final bytes = cached ?? await _fetch(Uri.parse('$base${fileName(page)}'), mushafRemotePages[page]!.$1);
        if (!await compute(_isValid, (page, bytes))) {
          throw const FormatException('Mushaf page integrity verification failed');
        }
        final folder = await _persistent();
        await folder.create(recursive: true);
        final target = File('${folder.path}/${fileName(page)}');
        final temp = File('${target.path}.partial');
        try {
          await temp.writeAsBytes(bytes, flush: true);
          return await temp.rename(target.path);
        } finally { if (await temp.exists()) await temp.delete(); }
      } finally { _saving.remove(page); }
    });
  }
  Future<void> deletePermanent() async {
    if (_saving.isNotEmpty) throw StateError('Download active');
    final folder = await _persistent();
    if (await folder.exists()) await folder.delete(recursive: true);
    _permanentRoot = null;
  }
  Future<int> storageBytes({required bool permanent}) async {
    final folder = permanent ? await _persistent() : await _directory();
    if (!await folder.exists()) return 0;
    var bytes = 0;
    await for (final item in folder.list(followLinks: false)) {
      if (item is File) bytes += await item.length();
    }
    return bytes;
  }
  // One bounded prefetch loop follows the latest requested page.
  int? _prefetchTarget;
  Future<void>? _prefetchWork;
  int _prefetchCount = 6;

  @visibleForTesting
  int get prefetchCount => _prefetchCount;

  void _observeDownload(int bytes, Duration elapsed) {
    _prefetchCount = mushafPrefetchWindow(bytes, elapsed, previous: _prefetchCount);
  }

  @visibleForTesting
  Future<void> get prefetchIdle =>
      _prefetchWork ?? Future<void>.value();

  void prefetchAfter(int page) {
    if (!mushafRemotePages.containsKey(page)) return;

    _prefetchTarget = page;
    unawaited(_prefetchWork ??= _prefetch());
  }

  void stopPrefetch() {
    _prefetchTarget = null;
  }

  Future<void> _prefetch() async {
    try {
      while (_prefetchTarget != null) {
        final target = _prefetchTarget!;

        try {
          await pageFile(target);
        } catch (_) {
          if (_prefetchTarget != target) continue;
          break;
        }

        if (_prefetchTarget != target) continue;

        for (var next = target + 1;
            next <= target + _prefetchCount && next <= 604;
            next += 2) {
          if (_prefetchTarget != target) break;

          try {
            await Future.wait([
              pageFile(next),
              if (next + 1 <= target + _prefetchCount && next + 1 <= 604) pageFile(next + 1),
            ], eagerError: true);
          } catch (_) {
            break;
          }
        }

        // The reader may also turn back.
        for (var before = target - 1; before >= target - 2 && before >= 1; before--) {
          if (_prefetchTarget != target) break;
          try { await pageFile(before); } catch (_) { break; }
        }

        if (_prefetchTarget == target) break;
      }
    } finally {
      _prefetchTarget = null;
      _prefetchWork = null;
    }
  }
  static const base = 'https://muath-mushaf-api.fares-altaifi-it.workers.dev/v1/pages/';
  final Future<Directory> Function() _directory;
  final Future<Directory> Function()? _permanentDirectory;
  final Future<Uint8List> Function(Uri, int) _fetch;
  final Map<int, Future<File>> _inFlight = {};

  final readingDiagnostics = ValueNotifier<List<String>>(
    const <String>[],
  );

  void _recordRead(int page, String source) {
    readingDiagnostics.value = [
      '$source | ${fileName(page)}',
      ...readingDiagnostics.value,
    ].take(12).toList(growable: false);
  }


  // Files whose full content was checked since the app started.
  final Map<int, File> _checked = {};

  /// A page that can be shown at once, without checking its content again.
  File? readyFile(int page) {
    final file = _checked[page];
    if (file == null) return null;
    try {
      if (file.lengthSync() == mushafRemotePages[page]!.$1) return file;
    } on FileSystemException { /* Removed by the system or the listener. */ }
    _checked.remove(page);
    return null;
  }

  static String fileName(int page) => '${page.toString().padLeft(3, '0')}.aiz';

  Future<File> pageFile(int page) {
    if (!mushafRemotePages.containsKey(page)) {
      return Future.error(ArgumentError.value(page, 'page'));
    }
    final ready = readyFile(page);
    if (ready != null) return Future.value(ready);
    final active = _inFlight[page] ?? _saving[page];
    if (active != null) return active;
    return _inFlight.putIfAbsent(page, () async {
      try { return _checked[page] = await _load(page); }
      finally { _inFlight.remove(page); }
    });
  }

  Future<File> _load(int page) async {
    final entry = mushafRemotePages[page]!;
    // A storage permission failure must not prevent online reading.
    try {
      final saved = await verifiedPermanent(page);
      if (saved != null) {
        _recordRead(page, 'OFFLINE');
        return saved;
      }
    } catch (_) { /* Continue with verified temporary cache. */ }
    final folder = await _directory();
    await folder.create(recursive: true);
    final file = File('${folder.path}/${fileName(page)}');
    if (await file.exists()) {
      if (await file.length() == entry.$1 &&
          await compute(_isValid, (page, await file.readAsBytes()))) {
        _recordRead(page, 'CACHE');
        return file;
      }
      await file.delete();
    }
    final stopwatch = Stopwatch()..start();
    final bytes = await _fetch(Uri.parse('$base${fileName(page)}'), entry.$1);
    _observeDownload(bytes.length, stopwatch.elapsed);
    if (!await compute(_isValid, (page, bytes))) {
      throw const FormatException('Mushaf page integrity verification failed');
    }
    final temp = File('${file.path}.partial');
    try {
      await temp.writeAsBytes(bytes, flush: true);
      final verified = await temp.rename(file.path);
      _recordRead(page, 'NETWORK');
      return verified;
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  static bool _isValid((int, Uint8List) input) {
    final entry = mushafRemotePages[input.$1];
    final bytes = input.$2;
    if (entry == null || bytes.length != entry.$1 ||
        sha256.convert(bytes).toString() != entry.$2) return false;
    try {
      // Decompress only after the compressed bytes match the trusted hash.
      final original = zlib.decode(bytes);
      return original.length == entry.$3 &&
          sha256.convert(original).toString() == entry.$4 &&
          String.fromCharCodes(original.take(5)) == '%PDF-';
    } on FormatException { return false; }
  }

  static final _httpClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..maxConnectionsPerHost = 3
    ..idleTimeout = const Duration(seconds: 30);

  static Future<Uint8List> _download(Uri uri, int expected) async {
    final client = _httpClient;
      return await (() async {
        final request = await client.getUrl(uri);
        request.headers.set(HttpHeaders.userAgentHeader, 'MuathMushaf/1.1.1');
        request.followRedirects = false;
        request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok ||
            (response.contentLength >= 0 && response.contentLength != expected)) {
          throw HttpException('Unexpected Mushaf response: ${response.statusCode}', uri: uri);
        }
        final builder = BytesBuilder(copy: false);
        await for (final chunk in response) {
          if (builder.length + chunk.length > expected) {
            throw const FormatException('Mushaf response exceeds expected length');
          }
          builder.add(chunk);
        }
        if (builder.length != expected) throw const FormatException('Incomplete Mushaf response');
        return builder.takeBytes();
      })().timeout(const Duration(seconds: 60));
  }
}
