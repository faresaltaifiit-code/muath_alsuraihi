import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

import 'ima_wav.dart';

/// Recitations shared with us, by readers who agreed, to improve Tasmee.
/// The whole feature is absent until the build names where they are kept:
/// --dart-define=VOICE_ENDPOINT=https://...
abstract final class VoiceShare {
  static const _built = String.fromEnvironment('VOICE_ENDPOINT');
  @visibleForTesting
  static String? testEndpoint;
  @visibleForTesting
  static http.Client Function() client = http.Client.new;

  static String get _endpoint => testEndpoint ?? _built;
  static bool get available => _endpoint.isNotEmpty;

  static const _allowedKey = 'tasmee_voice_share', _codeKey = 'tasmee_voice_code',
      _deleteKey = 'tasmee_voice_delete';
  static const _keptFor = Duration(days: 14);
  static const _mostKept = 30;

  /// Whether the reader agreed. False until they do.
  static final allowed = ValueNotifier(false);
  static Future<void>? _sending;
  static http.Client? _sender;

  /// Reads the answer. True when the reader has not been asked yet.
  static Future<bool> mustAsk() async {
    if (!available) return false;
    final answer = (await SharedPreferences.getInstance()).getBool(_allowedKey);
    allowed.value = answer ?? false;
    return answer == null;
  }

  /// Refusing also marks what was sent before for deletion: [deleteSent].
  static Future<void> answer(bool agreed) async {
    allowed.value = agreed;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_allowedKey, agreed);
    if (agreed) return;
    _sender?.close(); // What is on its way stops too.
    // Who agrees again gets another code, which this deletion leaves alone.
    if (prefs.getString(_codeKey) case final code?) {
      await prefs.setStringList(_deleteKey, [
        ...?prefs.getStringList(_deleteKey),
        code,
      ]);
      await prefs.remove(_codeKey);
    }
    await _sending;
    final folder = await _folder();
    if (await folder.exists()) await folder.delete(recursive: true);
  }

  static Future<Directory> _folder() async =>
      Directory('${(await getApplicationCacheDirectory()).path}/voice');

  /// A random code, so that a reader can have their recordings deleted
  /// without telling us who they are.
  static Future<String> _code() async {
    final prefs = await SharedPreferences.getInstance();
    final old = prefs.getString(_codeKey);
    if (old != null) return old;
    final code = _random();
    await prefs.setString(_codeKey, code);
    return code;
  }

  static String _random() {
    final random = Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  /// Whether the reader has sent anything that could be deleted.
  static Future<bool> hasSent() async =>
      (await SharedPreferences.getInstance()).getString(_codeKey) != null;

  static Future<bool>? _deleting;

  /// Deletes what was sent by a reader who stopped sharing since. What fails,
  /// as when there is no connection, waits for the next time. True when
  /// nothing is left to delete.
  static Future<bool> deleteSent() => _deleting ??= _deleteSent()
      .catchError((Object _) => false)
      .whenComplete(() => _deleting = null);

  static Future<bool> _deleteSent() async {
    if (!available) return false;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getStringList(_deleteKey)?.isEmpty ?? true) return true;
    // A recording on its way is waited for, not to arrive after this.
    await _sending;
    final connection = client();
    try {
      for (final code in prefs.getStringList(_deleteKey)!) {
        final reply = await connection
            .delete(Uri.parse('$_endpoint/takes/$code'))
            .timeout(const Duration(seconds: 30));
        if (reply.statusCode != 200) return false;
        await prefs.setStringList(_deleteKey, [
          for (final left in prefs.getStringList(_deleteKey)!)
            if (left != code) left,
        ]);
      }
    } finally {
      connection.close();
    }
    return prefs.getStringList(_deleteKey)!.isEmpty;
  }

  /// Sends what waits, over Wi-Fi or mobile data. What fails, as when there is
  /// no connection, waits for the next time.
  static Future<void> send() =>
      _sending ??= _send().catchError((Object _) {}).whenComplete(() => _sending = null);

  static Future<void> _send() async {
    if (!available || !allowed.value) return;
    final folder = await _folder();
    if (!await folder.exists()) return;
    final files = [
      await for (final item in folder.list())
        if (item is File) (file: item, at: (await item.stat()).modified),
    ]..sort((a, b) => b.at.compareTo(a.at));
    final oldest = DateTime.now().subtract(_keptFor);
    for (final (n, old) in files.indexed) {
      if (n >= _mostKept * 2 || old.at.isBefore(oldest)) {
        await old.file.delete();
      }
    }
    if (files.isEmpty) return;
    final code = await _code();
    final connection = _sender = client();
    try {
      for (final (:file, at: _) in files) {
        if (!file.path.endsWith('.json') || !await file.exists()) continue;
        final audio = File('${file.path.substring(0, file.path.length - 5)}.wav');
        if (!await audio.exists()) {
          await file.delete();
          continue;
        }
        final meta = await file.readAsString();
        final voice = await audio.readAsBytes();
        // Asked last, so that nothing leaves the phone once it is stopped.
        if (!allowed.value) return;
        final request =
            http.MultipartRequest('POST', Uri.parse('$_endpoint/takes/$code'))
              ..fields['meta'] = meta
              ..files.add(
                http.MultipartFile.fromBytes(
                  'audio',
                  voice,
                  filename: 'audio.wav',
                ),
              );
        final status = (await connection
                .send(request)
                .timeout(const Duration(minutes: 3)))
            .statusCode;
        // One the server will never take is not offered again.
        if (status != 200 && !const {400, 409, 413}.contains(status)) return;
        await file.delete();
        await audio.delete();
      }
    } finally {
      _sender = null;
      connection.close();
    }
  }
}

/// The voice of one session of the engine, from its start to its end.
class VoiceTake {
  VoiceTake._(this._recorder, this._file, this.id) {
    _working = _record();
  }

  /// Null when it cannot be recorded: Tasmee goes on without it.
  static Future<VoiceTake?> start(TilawaSession session) async {
    if (!VoiceShare.available || !VoiceShare.allowed.value) return null;
    try {
      final folder = await VoiceShare._folder();
      await folder.create(recursive: true);
      final id = VoiceShare._random();
      final recorder = await session.startRecording(
        source: 'moeen',
        consent: const ReportConsent(
          policy: 'moeen-voice',
          version: '1',
          send: true,
          training: true,
        ),
      );
      return VoiceTake._(recorder, File('${folder.path}/$id.wav'), id);
    } catch (_) {
      return null;
    }
  }

  final TilawaRecorder _recorder;
  final File _file;
  final String id;
  final _wav = ImaWav();
  late final Future<void> _working;
  bool _dropped = false, _finished = false;

  /// What the app showed for each surah recited in it, in their order.
  final _shown = <Object, Map<String, Object?>>{};
  bool get isDescribed => _shown.isNotEmpty;

  /// The engine gives 15 seconds around a moment, so moments 15 seconds apart
  /// give it all. It keeps 45, which leaves time when the phone is slow.
  static const _before = 10000, _step = 15000, _longest = 30 * 60 * 1000;

  Future<void> _record() async {
    var written = 0; // Milliseconds.
    try {
      await _file.writeAsBytes(Uint8List(ImaWav.headerBytes));
      while (written < _longest && !_dropped) {
        final report = await _recorder.report(
          IncidentKind.other,
          atMs: (written + _before).toDouble(),
        );
        if (_dropped) break;
        final start = ((jsonDecode(report.json) as Map)['audio'] as Map)['startMs'] as num;
        final pcm = pcmOf(report.wav);
        final missing = start.round() - written;
        await _file.writeAsBytes([
          // A piece the phone was too slow for is silent, so times still hold.
          if (missing > 0) ..._wav.add(Int16List(missing * 16)),
          ..._wav.add(pcm),
        ], mode: FileMode.append);
        final end = start.round() + pcm.length ~/ 16;
        if (end < written + _step) break; // The session ended here.
        written = end;
      }
    } catch (_) {
      // The session ended just where the last piece did, or was closed.
    }
  }

  /// Waits for the last piece. Call it once the session has ended and before
  /// it is disposed.
  Future<void> finish() async {
    await _working.timeout(const Duration(seconds: 5), onTimeout: () => _dropped = true);
    unawaited(_recorder.dispose().catchError((Object _) {}));
    _finished = true;
    if (isDescribed) await _keep();
  }

  /// Keeps it for sending, with what the app showed for one [surah] of it. The
  /// reader may have gone on to another, so it waits until all is recorded.
  Future<void> describe(Object surah, Map<String, Object?> about) async {
    _shown[surah] = about;
    if (_finished) await _keep();
  }

  Future<void> _keeping = Future.value();
  Future<void> _keep() => _keeping = _keeping.then((_) => _write());

  Future<void> _write() async {
    if (_dropped) return drop();
    try {
      if (_wav.samples < ImaWav.rate) return await drop();
      // One recited after the longest recording ended is not in it.
      final length = _wav.samples * 1000 ~/ ImaWav.rate;
      final [first, ...more] = [
        for (final about in _shown.values)
          if ((about['fromMs'] as int? ?? 0) < length) about,
      ];
      if (!_ended) {
        _ended = true;
        await _file.writeAsBytes(_wav.end(), mode: FileMode.append);
        final out = await _file.open(mode: FileMode.append);
        try {
          await out.setPosition(0);
          await out.writeFrom(_wav.header());
        } finally {
          await out.close();
        }
      }
      if (!await _file.exists()) return; // Already sent.
      await File('${_file.parent.path}/$id.json').writeAsString(
        jsonEncode({
          'v': 1,
          'id': id,
          'os': Platform.operatingSystem,
          ...first,
          if (more.isNotEmpty) 'more': more,
        }),
      );
    } catch (_) {
      await drop();
    }
  }

  bool _ended = false;

  Future<void> drop() async {
    _dropped = true;
    unawaited(_recorder.dispose().catchError((Object _) {}));
    for (final file in [_file, File('${_file.parent.path}/$id.json')]) {
      try {
        await file.delete();
      } catch (_) {
        // Not there.
      }
    }
  }

  /// The samples of a PCM16 WAV file.
  @visibleForTesting
  static Int16List pcmOf(Uint8List wav) {
    final bytes = ByteData.sublistView(wav);
    for (var at = 12; at + 8 <= wav.length;) {
      final size = bytes.getUint32(at + 4, Endian.little);
      if (String.fromCharCodes(wav, at, at + 4) == 'data') {
        final count = min(size, wav.length - at - 8) ~/ 2;
        return Int16List.fromList([
          for (var i = 0; i < count; i++)
            bytes.getInt16(at + 8 + i * 2, Endian.little),
        ]);
      }
      at += 8 + size + (size & 1);
    }
    return Int16List(0);
  }
}
