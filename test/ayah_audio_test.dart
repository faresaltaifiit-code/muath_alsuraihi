import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:muath_alsuraihi/core/services/mp3_frames.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/features/tasmee/ayah_audio.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_page_view.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_engine.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_pages.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_screen.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/recitations_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Catalog extends RecitationsProvider {
  @override
  List<SurahModel> get surahs => [
    SurahModel.fromJson(const {'number': 67, 'name': 'الملك', 'bundled': true}),
  ];
}

class _Player extends PlayerProvider {
  Future<void> Function()? stopBeforePlayback;
  @override
  Future<void> beginTasmeeAudio(Future<void> Function() finish) async =>
      stopBeforePlayback = finish;
  @override
  void endTasmeeAudio() => stopBeforePlayback = null;
}

class _Audio implements AyahAudio {
  final log = <String>[];
  bool slow = false, failNext = false;
  VoidCallback? ready;
  final _progress = StreamController<double>.broadcast();
  Completer<void>? _playing;

  void finish() {
    final playing = _playing;
    _playing = null;
    playing?.complete();
  }

  @override
  Future<void> play(
    AyahClip clip, {
    required SurahModel surah,
    required bool repeat,
    required VoidCallback onReady,
  }) {
    finish();
    if (failNext) {
      failNext = false;
      return Future.error(const SocketException('offline'));
    }
    ready = onReady;
    if (!slow) onReady();
    log.add('${clip.start} $repeat');
    return (_playing = Completer<void>()).future;
  }

  @override
  Future<void> setRepeat(bool repeat) async => log.add('repeat $repeat');
  @override
  Future<void> stop() async {
    log.add('stop');
    finish();
  }

  @override
  Stream<double> get progress => _progress.stream;
  @override
  Future<void> dispose() async => log.add('dispose');
}

void main() {
  setUp(TasmeeEngine.reset);
  setUp(rootBundle.clear);

  test('a range is the shipped recording itself, uncut', () async {
    final times = AyahTimes(File('assets/data/ayah-times.json').readAsStringSync());
    final surah = SurahModel.fromJson(const {'number': 67, 'bundled': true});
    final pieces = times.flow(surah);
    final source = File(pieces.first.clip.asset!).readAsBytesSync();
    final cache = Directory.systemTemp.createTempSync('range');
    addTearDown(() => cache.deleteSync(recursive: true));
    TestWidgetsFlutterBinding.ensureInitialized();
    final recordings = AyahRecordings(cache: () async => cache, downloaded: (_) async => null);

    final sound = BytesBuilder();
    final lengths = <int>[];
    for (var from = 0; from < pieces.length;) {
      final passage = await recordings.passage(pieces.sublist(from), surah);
      final bytes = File.fromUri(passage.uri).readAsBytesSync();
      final whole = mp3Times(bytes, const []);
      sound.add(bytes.sublist(whole.start));
      lengths.add(bytes.length);
      // The index names the true number of frames.
      final tag = String.fromCharCodes(bytes.take(200)).indexOf('Xing');
      expect(tag, greaterThan(0));
      final frames = ByteData.sublistView(bytes).getUint32(tag + 8);
      final rate = passage.length.inMicroseconds / frames;
      expect(rate, anyOf(closeTo(26122, 1), closeTo(24000, 1)));
      // Each ayah begins where the one before it ends.
      for (var i = 0; i + 1 < passage.until; i++) {
        expect((passage.at[i + 1] - passage.at[i]).inMilliseconds,
            closeTo(times.clip(67, pieces[from + i].ayah)!.duration.inMilliseconds, i == 0 && from == 0 ? 9000 : 120));
      }
      from += passage.until;
    }
    final start = mp3Times(source, const []).start;
    expect(sound.toBytes(), source.sublist(start, pieces.last.clip.end));
    expect(lengths.length, greaterThan(1));
    expect(lengths[0], lessThan(lengths[1]));

    // A step inside a passage is cut from it, without the recording.
    final inside = await recordings.passage(pieces.sublist(2),
        SurahModel.fromJson(const {'number': 67}));
    final cut = File.fromUri(inside.uri).readAsBytesSync();
    expect(cut.sublist(mp3Times(cut, const []).start).take(2000),
        source.skip(pieces[2].clip.start).take(2000));
    expect(inside.at.first, Duration.zero);
  });

  test('a surah flows in pieces with nothing left out or heard twice', () {
    final source = File('assets/data/ayah-times.json').readAsStringSync();
    final times = AyahTimes(source);
    final json = jsonDecode(source) as Map<String, dynamic>;
    for (final MapEntry(:key, :value) in json.entries) {
      final number = int.parse(key);
      final surah = SurahModel.fromJson({'number': number, 'checksum': value['sha256']});
      final pieces = times.flow(surah);
      expect(pieces.first.clip.start, 0, reason: 'surah $number brings its basmala');
      expect(pieces.first.ayah, number == 1 ? 2 : 1);
      for (var i = 1; i < pieces.length; i++) {
        expect(pieces[i].ayah, greaterThan(pieces[i - 1].ayah));
        expect(pieces[i].clip.start, inInclusiveRange(
            pieces[i - 1].clip.end - 2000, pieces[i - 1].clip.end), reason: '$number:${pieces[i].ayah}');
        expect(pieces[i].clip.duration, greaterThan(Duration.zero));
      }
      expect(pieces.length, (value['ayahs'] as Map).length +
          (const {7: 1, 22: 1, 24: 1, 29: 1, 30: 1, 34: 1}[number] ?? 0));
      expect(pieces.last.clip.end, times.clip(number, pieces.last.ayah)!.end);
    }
    // Another recording than the one that was measured.
    expect(times.flow(SurahModel.fromJson(const {'number': 2, 'checksum': 'other'})), isEmpty);
  });

  test('ayah times belong to the shipped recitations, in order', () {
    final source = File('assets/data/ayah-times.json').readAsStringSync();
    final times = AyahTimes(source);
    final json = jsonDecode(source) as Map<String, dynamic>;
    final quran = <int, int>{};
    for (final line in File(
      'assets/data/quran-uthmani.txt',
    ).readAsLinesSync()) {
      final surah = int.tryParse(line.split('|').first);
      if (surah != null) quran[surah] = (quran[surah] ?? 0) + 1;
    }
    expect(json.keys.map(int.parse), [
      for (var surah = 1; surah <= 114; surah++) surah,
    ]);
    // Places whose cut is not certain stay silent rather than play a wrong
    // ayah; the first has no basmala in the recording.
    const silent = {
      (1, 1),
      (7, 1),
      (7, 2),
      (22, 1),
      (22, 2),
      (24, 1),
      (29, 1),
      (30, 26),
      (34, 52),
      (34, 53),
    };
    for (final key in json.keys) {
      final surah = int.parse(key);
      final count = quran[surah]!;
      final entry = json[key] as Map;
      // A replaced recording needs its times measured again.
      Uint8List? recording;
      if (entry['asset'] case final String asset) {
        recording = File(asset).readAsBytesSync();
        expect(sha256.convert(recording).toString(), entry['sha256']);
        expect(recording.length, entry['size']);
      }
      var previous = 0;
      for (var ayah = 1; ayah <= count; ayah++) {
        final clip = times.clip(surah, ayah);
        if (silent.contains((surah, ayah))) {
          expect(clip, isNull, reason: '$surah:$ayah');
          continue;
        }
        expect(
          clip!.duration,
          greaterThan(const Duration(seconds: 1)),
          reason: '$surah:$ayah',
        );
        // Neighbours may share the breath between them, no more.
        final length = clip.end - clip.start;
        expect(clip.start, greaterThan(previous - length ~/ 2));
        expect(clip.start, greaterThan(0));
        expect(clip.end, lessThanOrEqualTo(entry['size'] as int));
        if (recording != null) {
          // Each ayah begins with a whole MP3 frame.
          expect(recording[clip.start], 0xff, reason: '$surah:$ayah');
          expect(recording[clip.start + 1] & 0xe0, 0xe0);
        }
        previous = clip.end;
      }
      expect(times.clip(surah, count + 1), isNull);
    }
  });

  test('a single ayah tells the player how long it really lasts', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final times = AyahTimes(File('assets/data/ayah-times.json').readAsStringSync());
    final cache = Directory.systemTemp.createTempSync('verse');
    addTearDown(() => cache.deleteSync(recursive: true));
    final recordings = AyahRecordings(cache: () async => cache, downloaded: (_) async => null);
    var checked = 0;
    for (final number in [1, 67]) {
      final surah = SurahModel.fromJson({'number': number, 'bundled': true});
      for (var ayah = 1; ayah <= 30; ayah++) {
        final clip = times.clip(number, ayah);
        if (clip?.asset == null) continue;
        final bytes = File.fromUri(await recordings.find(clip!, surah)).readAsBytesSync();
        final tag = String.fromCharCodes(bytes.take(200)).indexOf('Xing');
        expect(tag, greaterThan(0), reason: '$number:$ayah');
        final frames = ByteData.sublistView(bytes).getUint32(tag + 8);
        final hertz = const [44100, 48000, 32000][bytes[2] >> 2 & 3];
        expect(frames * 1152000 / hertz, closeTo(clip.duration.inMilliseconds, 60), reason: '$number:$ayah');
        final source = File(clip.asset!).readAsBytesSync();
        expect(bytes.sublist(mp3Times(bytes, const []).start),
            source.sublist(clip.start, clip.end), reason: '$number:$ayah');
        checked++;
      }
    }
    expect(checked, greaterThan(30));
  });

  test('only the ayah is fetched, once, from the measured recording', () async {
    final folder = Directory.systemTemp.createTempSync('ayah');
    addTearDown(() => folder.deleteSync(recursive: true));
    final recording = List.generate(1000, (i) => i % 251);
    const digest = 'abc';
    SurahModel surah(String? checksum) => SurahModel.fromJson({
      'number': 78,
      'remote_audio_url': 'https://example.com/078.mp3',
      'checksum': checksum,
    });
    final times = AyahTimes(
      jsonEncode({
        '78': {
          'sha256': digest,
          'size': recording.length,
          'ayahs': {
            '1': [100, 300, 2000],
          },
        },
      }),
    );
    final clip = times.clipFor(surah(digest), 1)!;
    expect(clip.duration, const Duration(seconds: 2));
    expect(times.clipFor(surah('other'), 1), isNull);
    expect(times.clipFor(surah(null), 1), isNull);

    final ranges = <String?>[];
    var served = recording;
    var whole = false;
    File? download;
    AyahRecordings recordings() => AyahRecordings(
      client: () => MockClient((request) async {
        ranges.add(request.headers['range']);
        return whole
            ? http.Response.bytes(served, 200)
            : http.Response.bytes(
                served.sublist(100, 300),
                206,
                headers: {'content-range': 'bytes 100-299/${served.length}'},
              );
      }),
      downloaded: (_) async => download,
      cache: () async => folder,
    );
    Future<void> refused() => expectLater(
      recordings().find(clip, surah(digest)),
      throwsA(isA<HttpException>()),
    );
    // Another recording, or a server that would send all of it.
    served = [...recording, 1];
    await refused();
    served = recording;
    whole = true;
    await refused();
    whole = false;
    expect(folder.listSync(), isEmpty);

    final kept = await recordings().find(clip, surah(digest));
    expect(File.fromUri(kept).readAsBytesSync(), recording.sublist(100, 300));
    expect(ranges.toSet(), {'bytes=100-299'});
    expect(await recordings().find(clip, surah(digest)), kept);
    expect(ranges, hasLength(3));
    // The reader's own download needs no connection.
    File.fromUri(kept).deleteSync();
    download = File('${folder.path}/own.mp3')..writeAsBytesSync(recording);
    final cut = await recordings().find(clip, surah(digest));
    expect(File.fromUri(cut).readAsBytesSync(), recording.sublist(100, 300));
    expect(ranges, hasLength(3));
  });

  testWidgets('listening in a session plays the ayah, then goes on from it', (tester) async {
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final messenger = tester.binding.defaultBinaryMessenger;
    const methods = MethodChannel('dev.tilawa/methods');
    const events = EventChannel('dev.tilawa/events');
    const session = MethodChannel('com.ryanheise.audio_session');
    final calls = <String>[], passages = <Object?>[];
    messenger.setMockMethodCallHandler(session, (_) async => null);
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
    messenger.setMockMethodCallHandler(
      methods,
      (call) async {
        calls.add(call.method);
        if (call.method == 'start') {
          passages.add((call.arguments as Map)['passage']);
        }
        return switch (call.method) {
        'create' => {
          'model': jsonEncode({
            'id': 'lite',
            'sha256':
                '532f6195f75e4801ce4f99797de891debc5dc6bde27d9cfc4d9a8ab87409533a',
            'backend': 'test',
          }),
          'capabilities': jsonEncode({
            'type': 'capabilities',
            'modelVersion': 'v3',
            'referenceVersion': 'ref-v3',
            'supported': [],
            'unsupported': [],
          }),
        },
        'start' => {'id': 's', 'mode': 'memorization'},
        'stop' => <String>[],
        _ => null,
        };
      },
    );
    await tester.runAsync(() async {
      for (final page in [562, 563]) {
        expect(await TasmeePages.instance.load(page), isNotNull);
      }
    });
    final player = _Player();
    final catalog = _Catalog();
    final audio = _Audio();
    addTearDown(() {
      messenger.setMockMethodCallHandler(session, null);
      messenger.setMockMethodCallHandler(methods, null);
      messenger.setMockStreamHandler(events, null);
      player.dispose();
      catalog.dispose();
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PlayerProvider>.value(value: player),
          ChangeNotifierProvider<RecitationsProvider>.value(value: catalog),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (_, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
          home: TasmeeScreen(createAyahAudio: () => audio),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    await settle();
    await tester.tap(find.text('اختر سورة'));
    await settle();
    await tester.enterText(find.byType(TextField), 'الملك');
    await settle();
    await tester.tap(find.text('سورة الملك'));
    await settle();
    await tester.tap(find.text('ابدأ التسميع'));
    await settle();
    // The SDK listens to its channel once for all tests.
    void send(Map<String, Object?> event) => unawaited(
      messenger.handlePlatformMessage(
        events.name,
        const StandardMethodCodec().encodeSuccessEnvelope({
          'session': 's',
          'event': jsonEncode(event),
        }),
        (_) {},
      ),
    );
    Map<String, int> at(int ayah, int word) => {
      'surah': 67,
      'ayah': ayah,
      'word': word,
    };
    send({
      'type': 'position',
      'timeMs': 10,
      'state': 'locked',
      'referenceVersion': 'ref-v3',
      'observed': [
        {
          'word': at(3, 6),
          'span': {'start': at(1, 1), 'end': at(3, 6)},
          'confidence': .9,
          'cost': 0,
          'per': 0,
        },
      ],
    });
    send({
      'type': 'checker',
      'id': 'a',
      'timeMs': 20,
      'state': 'confirmed',
      'confidence': .95,
      'errorClass': 'wrong_word',
      'location': at(3, 4),
    });
    await settle();
    final times = AyahTimes(
      File('assets/data/ayah-times.json').readAsStringSync(),
    );
    String start(int ayah) => '${times.clip(67, ayah)!.start} false';
    expect(find.text('خطأ واحد'), findsOneWidget);

    // Only the mistaken ayah is heard, with the microphone closed meanwhile.
    await tester.tap(find.text('استماع'));
    await settle();
    expect(audio.log, [start(3)]);
    expect(calls.where((c) => c == 'stop'), hasLength(1));
    expect(calls.where((c) => c == 'listen'), hasLength(1));
    expect(find.text('تستمع إلى الآية 3'), findsOneWidget);
    expect(find.text('إيقاف'), findsOneWidget);

    // It ends: the microphone opens by itself, and the session goes on.
    audio.finish();
    await settle();
    expect(passages.last, {'surah': 67, 'fromAyah': 3, 'toAyah': 30});
    expect(calls.where((c) => c == 'listen'), hasLength(2));
    expect(find.text('أعد الآية 3 ثم أكمل'), findsOneWidget);
    expect(find.text('استماع'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('tasmee_sessions_v1'), isNull);

    // Said right now, it is corrected and the next ayahs follow.
    void recite(int from, int ayah, int word) => send({
      'type': 'position',
      'timeMs': 10,
      'state': 'locked',
      'referenceVersion': 'ref-v3',
      'observed': [
        {
          'word': at(ayah, word),
          'span': {'start': at(from, 1), 'end': at(ayah, word)},
          'confidence': .9,
          'cost': 0,
          'per': 0,
        },
      ],
    });
    recite(3, 4, 3);
    await settle();
    expect(find.text('لا أخطاء'), findsOneWidget);
    expect(find.textContaining('أعد الآية'), findsNothing);

    // Stopped early, or failing to load, the reader goes on all the same.
    audio.slow = true;
    await tester.tap(find.text('استماع'));
    await settle();
    expect(audio.log.last, start(4));
    await tester.tap(find.text('إيقاف'));
    await settle();
    expect(calls.where((c) => c == 'listen'), hasLength(3));
    audio
      ..slow = false
      ..failNext = true;
    await tester.tap(find.text('استماع'));
    await settle();
    expect(find.textContaining('تعذر تشغيل الآية'), findsOneWidget);
    expect(calls.where((c) => c == 'listen'), hasLength(4));

    // Ended while the ayah plays: silent, saved once, the microphone closed.
    ScaffoldMessenger.of(tester.element(find.text('إنهاء')))
        .removeCurrentSnackBar();
    await settle();
    await tester.tap(find.text('استماع'));
    await settle();
    await tester.tap(find.text('إنهاء'));
    await settle();
    expect(audio.log.last, 'stop');
    expect(calls.where((c) => c == 'listen'), hasLength(4));
    expect(find.text('من جديد'), findsOneWidget);
    expect(player.stopBeforePlayback, isNull);
    final saved =
        jsonDecode(prefs.getStringList('tasmee_sessions_v1')!.single) as Map;
    expect((saved['first'], saved['last']), (1, 30));
    expect(saved['errors'], isEmpty);
    expect(saved['corrected'], hasLength(1));
    // Heard, so not recited from memory.
    expect(saved['clean'], [1, 2]);
    await tester.tap(find.byIcon(Icons.expand_more));
    await settle();
    expect(find.textContaining('استمعت إلى الآيات 3، 4'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await settle();
  });

  testWidgets('the result plays the ayah of a mistake', (tester) async {
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final messenger = tester.binding.defaultBinaryMessenger;
    const methods = MethodChannel('dev.tilawa/methods');
    const events = EventChannel('dev.tilawa/events');
    const session = MethodChannel('com.ryanheise.audio_session');
    messenger.setMockMethodCallHandler(session, (_) async => null);
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
    messenger.setMockMethodCallHandler(
      methods,
      (call) async => switch (call.method) {
        'create' => {
          'model': jsonEncode({
            'id': 'lite',
            'sha256':
                '532f6195f75e4801ce4f99797de891debc5dc6bde27d9cfc4d9a8ab87409533a',
            'backend': 'test',
          }),
          'capabilities': jsonEncode({
            'type': 'capabilities',
            'modelVersion': 'v3',
            'referenceVersion': 'ref-v3',
            'supported': [],
            'unsupported': [],
          }),
        },
        'start' => {'id': 's', 'mode': 'memorization'},
        'stop' => <String>[],
        _ => null,
      },
    );
    await tester.runAsync(() async {
      for (final page in [562, 563]) {
        expect(await TasmeePages.instance.load(page), isNotNull);
      }
    });
    final player = _Player();
    final catalog = _Catalog();
    final audio = _Audio();
    addTearDown(() {
      messenger.setMockMethodCallHandler(session, null);
      messenger.setMockMethodCallHandler(methods, null);
      messenger.setMockStreamHandler(events, null);
      player.dispose();
      catalog.dispose();
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PlayerProvider>.value(value: player),
          ChangeNotifierProvider<RecitationsProvider>.value(value: catalog),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (_, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
          home: TasmeeScreen(createAyahAudio: () => audio),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    await settle();
    await tester.tap(find.text('اختر سورة'));
    await settle();
    await tester.enterText(find.byType(TextField), 'الملك');
    await settle();
    await tester.tap(find.text('سورة الملك'));
    await settle();
    await tester.tap(find.text('ابدأ التسميع'));
    await settle();
    // The SDK listens to its channel once for all tests.
    void send(Map<String, Object?> event) => unawaited(
      messenger.handlePlatformMessage(
        events.name,
        const StandardMethodCodec().encodeSuccessEnvelope({
          'session': 's',
          'event': jsonEncode(event),
        }),
        (_) {},
      ),
    );
    Map<String, int> at(int ayah, int word) => {
      'surah': 67,
      'ayah': ayah,
      'word': word,
    };
    send({
      'type': 'position',
      'timeMs': 10,
      'state': 'locked',
      'referenceVersion': 'ref-v3',
      'observed': [
        {
          'word': at(3, 6),
          'span': {'start': at(1, 1), 'end': at(3, 6)},
          'confidence': .9,
          'cost': 0,
          'per': 0,
        },
      ],
    });
    for (final (id, ayah, word) in [('a', 2, 7), ('b', 3, 5)]) {
      send({
        'type': 'checker',
        'id': id,
        'timeMs': 20,
        'state': 'confirmed',
        'confidence': .95,
        'errorClass': 'wrong_word',
        'location': at(ayah, word),
      });
    }
    await settle();
    await tester.tap(find.text('إنهاء'));
    await settle();
    // Touching a mistake on its page opens the ayah, and beside it closes.
    expect(find.textContaining('خطآن · '), findsOneWidget);
    expect(find.text('اسمع الآية'), findsNothing);
    final view = find.byType(TasmeePageView);
    final page = TasmeePages.instance.ready(
      tester.widget<TasmeePageView>(view.first).number,
    )!;
    Future<void> touch(int ayah, int word) async {
      final layout = TasmeePageLayout.of(page, tester.getSize(view.first));
      await tester.tapAt(
        tester.getTopLeft(view.first) +
            layout.rectOf(page.wordOf(67, ayah, word)!).center,
      );
      await settle();
    }

    await touch(2, 3);
    expect(find.text('اسمع الآية'), findsNothing);
    await touch(2, 7);
    expect(find.text('اسمع الآية'), findsOneWidget);
    expect(find.textContaining('الآية 2 ·'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await settle();
    expect(audio.log, hasLength(1));
    await tester.tapAt(tester.getTopLeft(view.first) + const Offset(60, 4));
    await settle();
    expect(find.text('اسمع الآية'), findsNothing);
    expect(audio.log.last, 'stop');
    audio.log.clear();
    await tester.tap(find.byIcon(Icons.expand_more));
    await settle();
    expect(find.text('أخطاء الحفظ: 2'), findsOneWidget);
    // Accuracy and completion are told apart, and the rest can be recited.
    expect(
      tester
          .widgetList<Text>(find.byType(Text))
          .where((text) => RegExp(r'^\d+/\d{3}$').hasMatch(text.data ?? '')),
      hasLength(1),
    );
    expect(find.textContaining('لا لإكمال المقطع'), findsOneWidget);
    expect(find.text('أكمل من الآية 3'), findsOneWidget);
    expect(find.text('استماع للسورة'), findsOneWidget);
    expect(find.text('اسمع الآية'), findsNWidgets(2));
    expect(player.stopBeforePlayback, isNull);

    final times = AyahTimes(
      File('assets/data/ayah-times.json').readAsStringSync(),
    );
    String start(int ayah) => '${times.clip(67, ayah)!.start}';
    await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
    await settle();
    expect(audio.log, ['${start(2)} false']);
    expect(find.text('إيقاف'), findsOneWidget);
    expect(
      find.textContaining('لِيَبْلُوَكُمْ', findRichText: true),
      findsOneWidget,
    );
    audio._progress.add(.4);
    await tester.pump();
    await tester.pump();
    // SHOT
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      .4,
    );
    await tester.tap(find.text('تكرار الآية'));
    await settle();
    expect(audio.log.last, 'repeat true');

    // Another ayah takes over, and the first one's end does not stop it.
    await tester.tap(find.byIcon(Icons.play_arrow_rounded).last);
    await settle();
    expect(audio.log.last, '${start(3)} true');
    expect(find.text('إيقاف'), findsOneWidget);

    // The recitation player stops the ayah before it plays.
    await player.stopBeforePlayback!();
    await settle();
    expect(audio.log.last, 'stop');
    expect(find.text('إيقاف'), findsNothing);
    expect(player.stopBeforePlayback, isNull);

    // An ayah that ends by itself offers to play again.
    await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
    await settle();
    audio.finish();
    await settle();
    expect(find.text('اسمع الآية'), findsNWidgets(2));
    expect(player.stopBeforePlayback, isNull);

    // While a recording is fetched the button says so, and a failure explains.
    audio.slow = true;
    await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
    await settle();
    expect(find.text('تحميل…'), findsOneWidget);
    audio.ready!();
    await settle();
    expect(find.text('إيقاف'), findsOneWidget);
    audio
      ..slow = false
      ..failNext = true;
    await tester.tap(find.byIcon(Icons.play_arrow_rounded).last);
    await settle();
    expect(find.textContaining('تعذر تشغيل الآية'), findsOneWidget);
    expect(find.text('اسمع الآية'), findsNWidgets(2));

    // A mistake opens and closes without playing.
    final plays = audio.log.length;
    await tester.tap(find.textContaining('الآية 3 ·'));
    await settle();
    expect(find.text('تكرار الآية'), findsNothing);
    await tester.tap(find.textContaining('الآية 3 ·'));
    await settle();
    expect(find.text('تكرار الآية'), findsOneWidget);
    expect(audio.log, hasLength(plays));

    // Reciting again silences it before the microphone opens.
    await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
    await settle();
    await tester.tap(find.text('من جديد'));
    await settle();
    expect(audio.log.last, 'stop');
    expect(find.text('إنهاء'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await settle();
    expect(audio.log.last, 'dispose');
  });
}
