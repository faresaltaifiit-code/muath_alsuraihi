import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:muath_alsuraihi/features/tasmee/ima_wav.dart';
import 'package:muath_alsuraihi/features/tasmee/voice_share.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

const _methods = MethodChannel('dev.tilawa/methods');
const _paths = MethodChannel('plugins.flutter.io/path_provider');

/// A voice of [ms] milliseconds: two tones that swell and fade.
Int16List _voice(int ms) => Int16List.fromList([
  for (var i = 0; i < ms * 16; i++)
    (sin(i / 16000 * 2 * pi * 220) * 6000 * (1 + sin(i / 9000)) +
            sin(i / 16000 * 2 * pi * 900) * 2000)
        .round(),
]);

Uint8List _wav(Int16List pcm) {
  final head = ByteData(44);
  for (final (at, text) in [(0, 'RIFF'), (8, 'WAVE'), (12, 'fmt '), (36, 'data')]) {
    for (var i = 0; i < 4; i++) {
      head.setUint8(at + i, text.codeUnitAt(i));
    }
  }
  head.setUint32(16, 16, Endian.little);
  head.setUint32(40, pcm.length * 2, Endian.little);
  return Uint8List.fromList([
    ...head.buffer.asUint8List(),
    ...Uint8List.sublistView(pcm),
  ]);
}

/// Reads the file back as any player does.
Int16List _unpack(Uint8List file) {
  final data = ByteData.sublistView(file);
  final samples = data.getUint32(48, Endian.little), out = <int>[];
  expect(data.getUint32(56, Endian.little), file.length - ImaWav.headerBytes);
  for (var at = ImaWav.headerBytes; at < file.length; at += ImaWav.blockBytes) {
    var value = data.getInt16(at, Endian.little), index = file[at + 2];
    out.add(value);
    for (var i = 0; i < ImaWav.blockSamples - 1; i++) {
      final byte = file[at + 4 + (i >> 1)];
      final code = i.isEven ? byte & 15 : byte >> 4;
      final exact = _table[index];
      var change = exact >> 3;
      if (code & 4 != 0) change += exact;
      if (code & 2 != 0) change += exact >> 1;
      if (code & 1 != 0) change += exact >> 2;
      value = (code & 8 != 0 ? value - change : value + change).clamp(-32768, 32767);
      index = (index + const [-1, -1, -1, -1, 2, 4, 6, 8][code & 7]).clamp(0, 88);
      out.add(value);
    }
  }
  return Int16List.fromList(out.sublist(0, samples));
}

const _table = [
    7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, //
    45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209,
    230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876,
    963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749,
    3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630,
    9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623,
    27086, 29794, 32767,
];

double _noise(Int16List a, Int16List b) {
  var signal = 0.0, error = 0.0;
  for (var i = 0; i < a.length; i++) {
    signal += a[i] * a[i];
    error += pow(a[i] - b[i], 2);
  }
  return 10 * log(signal / error) / ln10;
}

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late Directory cache;
  late Int16List spoken;
  // Milliseconds the engine no longer has when asked for the second piece.
  var lost = 0;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cache = await Directory.systemTemp.createTemp('voice');
    spoken = _voice(37250);
    lost = 0;
    VoiceShare.testEndpoint = 'https://voice.test';
    VoiceShare.allowed.value = false;
    messenger.setMockMethodCallHandler(_paths, (_) async => cache.path);
    messenger.setMockMethodCallHandler(_methods, (call) async {
      final arguments = call.arguments as Map;
      switch (call.method) {
        case 'create':
          return {
            'model': jsonEncode({'id': 'lite', 'backend': 'test'}),
            'capabilities': jsonEncode({
              'type': 'capabilities', 'modelVersion': 'v3', //
              'referenceVersion': 'ref-v3', 'supported': [], 'unsupported': [],
            }),
          };
        case 'start':
          return {'id': 's', 'mode': 'memorization'};
        case 'record':
          expect((arguments['consent'] as Map)['send'], isTrue);
          expect((arguments['consent'] as Map)['publicDataset'], isFalse);
          return 'r';
        case 'report':
          final at = (arguments['atMs'] as double).round();
          final length = spoken.length ~/ 16;
          final from = at - 10000 + (at > 20000 && at < 30000 ? lost : 0);
          final to = min(at + 5000, length);
          if (to <= from) throw PlatformException(code: 'RecorderError');
          return {
            'json': jsonEncode({
              'reportId': 'x',
              'audio': {'startMs': from, 'durationMs': to - from},
            }),
            'wav': _wav(Int16List.sublistView(spoken, from * 16, to * 16)),
          };
      }
      return null;
    });
  });
  tearDown(() async {
    VoiceShare.testEndpoint = null;
    VoiceShare.client = http.Client.new;
    for (final channel in [_methods, _paths]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
    if (await cache.exists()) await cache.delete(recursive: true);
  });

  Future<VoiceTake?> take() async {
    final engine = await Tilawa.create(TilawaOptions(telemetry: false));
    return VoiceTake.start(
      await engine.startMemorization(
        const Passage(surah: 1, fromAyah: 1, toAyah: 7),
      ),
    );
  }

  List<String> kept() => [
    for (final item in Directory('${cache.path}/voice').existsSync()
        ? Directory('${cache.path}/voice').listSync()
        : <FileSystemEntity>[])
      item.path.split('.').last,
  ]..sort();

  test('a recording is packed to a quarter and sounds the same', () async {
    final pcm = _voice(5000), packer = ImaWav();
    final body = [
      for (var at = 0; at < pcm.length; at += 777)
        ...packer.add(Int16List.sublistView(pcm, at, min(at + 777, pcm.length))),
      ...packer.end(),
    ];
    final file = Uint8List.fromList([...packer.header(), ...body]);
    expect(file.length, lessThan(pcm.length * 2 * .27));
    final back = _unpack(file);
    expect(back.length, pcm.length);
    expect(_noise(pcm, back), greaterThan(25));
    if (Platform.environment['KEEP_WAV'] case final path?) {
      File(path).writeAsBytesSync(file);
    }
  });

  test('nothing is recorded without the feature or the consent', () async {
    expect(await VoiceShare.mustAsk(), isTrue);
    expect(await take(), isNull);
    await VoiceShare.answer(false);
    expect(await VoiceShare.mustAsk(), isFalse);
    expect(await take(), isNull);
    VoiceShare.allowed.value = true;
    VoiceShare.testEndpoint = '';
    expect(await VoiceShare.mustAsk(), isFalse);
    expect(await take(), isNull);
    expect(kept(), isEmpty);
  });

  test('the whole recitation is kept, then sent once', () async {
    await VoiceShare.answer(true);
    final it = (await take())!;
    await it.finish();
    await it.describe('surah', {'shown': {'surah': 1}, 'denied': []});
    // Said again, as when a mistake is taken out of the result.
    await it.describe('surah', {'shown': {'surah': 1}, 'denied': [1]});
    expect(kept(), ['json', 'wav']);
    VoiceShare.client = () => MockClient((_) => throw const SocketException('offline'));
    await VoiceShare.send();
    expect(kept(), ['json', 'wav']); // No connection, so it waits.
    final sent = <http.Request>[];
    var status = 500;
    VoiceShare.client = () => MockClient((request) async {
      sent.add(request);
      return http.Response('{}', status);
    });
    await VoiceShare.send();
    expect(kept(), ['json', 'wav']); // Failed, so it waits.
    status = 200;
    final file = File('${cache.path}/voice/${it.id}.wav').readAsBytesSync();
    await VoiceShare.send();
    await VoiceShare.send();
    expect(sent, hasLength(2));
    expect(kept(), isEmpty);
    expect(sent.last.url.path, matches(RegExp(r'^/takes/[0-9a-f]{32}$')));
    expect(latin1.decode(sent.last.bodyBytes), contains('"denied":[1]'));
    final back = _unpack(file);
    expect(back.length, spoken.length);
    expect(_noise(spoken, back), greaterThan(25));
    // While shared, nothing is deleted.
    expect(await VoiceShare.deleteSent(), isTrue);
    expect(sent, hasLength(2));
    // Stopped, it all is, and then nothing ties the phone to it.
    await VoiceShare.answer(false);
    expect(await VoiceShare.hasSent(), isFalse);
    status = 503;
    expect(await VoiceShare.deleteSent(), isFalse);
    VoiceShare.client = () => MockClient((_) => throw const SocketException('offline'));
    expect(await VoiceShare.deleteSent(), isFalse);
    // Tried again later, also by who agreed anew meanwhile: what they send
    // from then on goes by another code.
    await VoiceShare.answer(true);
    final next = (await take())!;
    await next.finish();
    await next.describe('surah', {});
    status = 200;
    VoiceShare.client = () => MockClient((request) async {
      sent.add(request);
      return http.Response('{}', status);
    });
    await VoiceShare.send();
    expect(sent.last.method, 'POST');
    expect(sent.last.url, isNot(sent[1].url));
    expect(await VoiceShare.deleteSent(), isTrue);
    expect(sent.last.method, 'DELETE');
    expect(sent.last.url, sent[1].url);
    final count = sent.length;
    expect(await VoiceShare.deleteSent(), isTrue);
    expect(sent, hasLength(count));
    expect(await VoiceShare.hasSent(), isTrue);
  });

  test('surahs recited one after another share it', () async {
    await VoiceShare.answer(true);
    final it = (await take())!;
    final seconds = spoken.length ~/ 16000;
    // The reader goes on to the second while the first is being recorded.
    await it.describe('first', {'shown': 112, 'denied': []});
    expect(kept(), isNot(contains('json')));
    await it.finish();
    await it.describe('second', {'shown': 113, 'fromMs': 9000});
    // After the longest recording there is no voice to tell of.
    await it.describe('last', {'shown': 114, 'fromMs': seconds * 1000 + 500});
    await it.describe('first', {'shown': 112, 'denied': [1]});
    expect(kept(), ['json', 'wav']);
    final file = '${cache.path}/voice/${it.id}';
    final about = jsonDecode(File('$file.json').readAsStringSync()) as Map;
    expect((about['v'], about['id'], about['shown']), (1, it.id, 112));
    expect(about['denied'], [1]);
    expect(about['more'], [
      {'shown': 113, 'fromMs': 9000},
    ]);
    expect(_unpack(File('$file.wav').readAsBytesSync()).length, spoken.length);
  });

  test('stopping ends what is on its way, and it is deleted too', () async {
    await VoiceShare.answer(true);
    final it = (await take())!;
    await it.finish();
    await it.describe('surah', {});
    final asked = <String>[];
    final arrives = Completer<http.Response>(), begun = Completer<void>();
    VoiceShare.client = () => MockClient((request) async {
      asked.add(request.method);
      if (request.method == 'DELETE') return http.Response('{}', 200);
      begun.complete();
      return arrives.future;
    });
    final sending = VoiceShare.send();
    await begun.future;
    final stopped = VoiceShare.answer(false);
    final deleted = stopped.then((_) => VoiceShare.deleteSent());
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(asked, ['POST']); // Not before the other is over.
    arrives.complete(http.Response('{}', 200));
    await sending;
    expect(await deleted, isTrue);
    expect(asked, ['POST', 'DELETE']);
    expect(kept(), isEmpty);
  });

  test('a piece the phone was too slow for leaves the times right', () async {
    await VoiceShare.answer(true);
    lost = 2000;
    final it = (await take())!;
    await it.finish();
    await it.describe('surah', {});
    final back = _unpack(File('${cache.path}/voice/${it.id}.wav').readAsBytesSync());
    expect(back.length, spoken.length);
    expect(back.sublist(15500 * 16, 16500 * 16).every((v) => v.abs() < 50), isTrue);
    expect(
      _noise(
        Int16List.sublistView(spoken, 18000 * 16),
        Int16List.sublistView(back, 18000 * 16),
      ),
      greaterThan(25),
    );
  });

  test('a take of whole pieces ends, and a moment is not kept', () async {
    await VoiceShare.answer(true);
    spoken = _voice(30000);
    final whole = (await take())!;
    await whole.finish();
    await whole.describe('surah', {});
    expect(
      _unpack(File('${cache.path}/voice/${whole.id}.wav').readAsBytesSync()).length,
      spoken.length,
    );
    spoken = _voice(600);
    final short = (await take())!;
    await short.finish();
    await short.describe('surah', {});
    expect(kept(), ['json', 'wav']);
    // Changing one's mind leaves nothing on the phone.
    await VoiceShare.answer(false);
    expect(kept(), isEmpty);
  });
}
