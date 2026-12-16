import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'mushaf_remote_store.dart';
import 'mushaf_prefetch_window.dart';
import 'package:path_provider/path_provider.dart';

import 'mushaf_remote_appearance_manifest.dart';

class MushafRemoteAppearanceStore {
  MushafRemoteAppearanceStore({
    required Future<Directory> Function() directory,
    required Future<Directory> Function() permanentDirectory,
    Future<Uint8List> Function(Uri, int)? fetch,
  })  : _directory = directory,
        _permanentDirectory = permanentDirectory,
        _fetch = fetch ?? _download;

  static final instance = MushafRemoteAppearanceStore(
    directory: () async {
      final root = await getTemporaryDirectory();
      return Directory('${root.path}/mushaf-original-v1');
    },
    permanentDirectory: MushafRemoteStore.instance.offlineDirectory,
  );

  static const base =
      'https://muath-mushaf-api.fares-altaifi-it.workers.dev/v1/appearances/';

  static const themes = ['white', 'ivory', 'emerald', 'black'];

  static const totalBytes = mushafRemoteAppearanceBytes;

  static const approvedThemes = ['ivory', 'emerald'];

  static final int approvedBytes = mushafRemoteAppearances.entries
      .where((entry) => approvedThemes.any(
            (theme) => entry.key.endsWith('.$theme.mud'),
          ))
      .fold<int>(0, (sum, entry) => sum + entry.value.$1);

  final Future<Directory> Function() _directory;
  final Future<Directory> Function() _permanentDirectory;
  final Future<Uint8List> Function(Uri, int) _fetch;

  final Map<String, Future<File>> _reading = {};
  final Map<String, Future<File>> _saving = {};

  (int, String)? _prefetchTarget;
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

  void prefetchAfter(int page, String theme) {
    if (page < 1 || page > 604 || !themes.contains(theme)) {
      return;
    }

    _prefetchTarget = (page, theme);
    _prefetchWork ??= Future<void>.microtask(_prefetch);
  }

  void stopPrefetch() {
    _prefetchTarget = null;
  }

  Future<void> _prefetch() async {
    try {
      while (_prefetchTarget != null) {
        final target = _prefetchTarget!;

        try { await pageFile(target.$1, target.$2); } catch (_) {
          if (_prefetchTarget != target) continue;
          break;
        }
        for (var page = target.$1 + 1;
            page <= target.$1 + _prefetchCount && page <= 604;
            page += 2) {
          if (_prefetchTarget != target) break;

          try {
            await Future.wait([
              pageFile(page, target.$2),
              if (page + 1 <= target.$1 + _prefetchCount && page + 1 <= 604) pageFile(page + 1, target.$2),
            ], eagerError: true);
          } catch (_) {
            break;
          }
        }

        // The reader may also turn back.
        for (var before = target.$1 - 1; before >= target.$1 - 2 && before >= 1; before--) {
          if (_prefetchTarget != target) break;
          try { await pageFile(before, target.$2); } catch (_) { break; }
        }

        if (_prefetchTarget == target) break;
      }
    } finally {
      _prefetchTarget = null;
      _prefetchWork = null;
    }
  }

  static String fileName(int page, String theme) {
    if (page < 1 || page > 604 || !themes.contains(theme)) {
      throw ArgumentError('Invalid Mushaf page or appearance');
    }

    return '${page.toString().padLeft(3, '0')}.$theme.mud';
  }

  static String _hex(List<int> bytes) =>
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

  static bool isValid(String name, Uint8List data) {
    final entry = mushafRemoteAppearances[name];

    if (entry == null || data.length != entry.$1 || data.length < 76) {
      return false;
    }

    return String.fromCharCodes(data.take(4)) == 'MUD1' &&
        sha256.convert(data).toString() == entry.$2 &&
        _hex(data.sublist(12, 44)) == entry.$3 &&
        _hex(data.sublist(44, 76)) == entry.$4;
  }

  Future<File?> _verified(Directory folder, String name) async {
    final file = File('${folder.path}/$name');

    try {
      if (!await file.exists()) return null;

      final expected = mushafRemoteAppearances[name]!.$1;

      if (await file.length() != expected) return null;

      return isValid(name, await file.readAsBytes()) ? file : null;
    } on FileSystemException {
      return null;
    }
  }

  Future<File?> verifiedPermanent(int page, String theme) async {
    final name = fileName(page, theme);

    return _verified(await _permanentDirectory(), name);
  }

  // Files whose full content was checked since the app started.
  final Map<String, File> _checked = {};

  /// A file that can be shown at once, without checking its content again.
  File? readyFile(int page, String theme) {
    final name = fileName(page, theme);
    final file = _checked[name];
    if (file == null) return null;
    try {
      if (file.lengthSync() == mushafRemoteAppearances[name]!.$1) return file;
    } on FileSystemException {
      // Removed by the system or the listener.
    }
    _checked.remove(name);
    return null;
  }

  Future<File> pageFile(int page, String theme) async {
    final name = fileName(page, theme);
    final ready = readyFile(page, theme);
    if (ready != null) return ready;

    final existing = _saving[name] ?? _reading[name];

    if (existing != null) return existing;

    return _reading.putIfAbsent(name, () async {
      try {
        try {
          final saved = await verifiedPermanent(page, theme);
          if (saved != null) return _checked[name] = saved;
        } catch (_) {
          // Continue with verified temporary storage.
        }

        final folder = await _directory();

        final cached = await _verified(folder, name);
        if (cached != null) return _checked[name] = cached;

        final stopwatch = Stopwatch()..start();
        final data = await _fetch(
          Uri.parse('$base$theme/$name'),
          mushafRemoteAppearances[name]!.$1,
        );
        _observeDownload(data.length, stopwatch.elapsed);

        return _checked[name] = await _writeVerified(folder, name, data);
      } finally {
        _reading.remove(name);
      }
    });
  }

  Future<File> savePermanently(int page, String theme) async {
    final name = fileName(page, theme);

    final activeRead = _reading[name];

    return _saving.putIfAbsent(name, () async {
      try {
        final folder = await _permanentDirectory();

        final saved = await _verified(folder, name);
        if (saved != null) return saved;

        File? cached;

        if (activeRead != null) {
          cached = await activeRead;
        } else {
          cached = await _verified(await _directory(), name);
        }

        final data = cached != null
            ? await cached.readAsBytes()
            : await _fetch(
                Uri.parse('$base$theme/$name'),
                mushafRemoteAppearances[name]!.$1,
              );

        return await _writeVerified(folder, name, data);
      } finally {
        _saving.remove(name);
      }
    });
  }

  Future<File> _writeVerified(
    Directory folder,
    String name,
    Uint8List data,
  ) async {
    if (!isValid(name, data)) {
      throw const FormatException(
        'Mushaf appearance integrity verification failed',
      );
    }

    await folder.create(recursive: true);

    final target = File('${folder.path}/$name');
    final partial = File('${target.path}.partial');

    try {
      await partial.writeAsBytes(data, flush: true);
      return await partial.rename(target.path);
    } finally {
      if (await partial.exists()) await partial.delete();
    }
  }

  static final _httpClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..maxConnectionsPerHost = 3
    ..idleTimeout = const Duration(seconds: 30);

  static Future<Uint8List> _download(
    Uri uri,
    int expected,
  ) async {
    final client = _httpClient;

      return await (() async {
        final request = await client.getUrl(uri);

        request.followRedirects = false;
        request.headers.set(
          HttpHeaders.acceptEncodingHeader,
          'identity',
        );

        request.headers.set(
          HttpHeaders.userAgentHeader,
          'MuathMushaf/1.1.1',
        );

        final response = await request.close();

        if (response.statusCode != HttpStatus.ok ||
            (response.contentLength >= 0 &&
                response.contentLength != expected)) {
          throw HttpException(
            'Unexpected appearance response',
            uri: uri,
          );
        }

        final builder = BytesBuilder(copy: false);

        await for (final chunk in response) {
          if (builder.length + chunk.length > expected) {
            throw const FormatException('Appearance exceeds expected size');
          }

          builder.add(chunk);
        }

        if (builder.length != expected) {
          throw const FormatException('Incomplete appearance');
        }

        return builder.takeBytes();
      })()
          .timeout(const Duration(seconds: 60));
  }
}
