import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/features/tasmee/ayah_audio.dart';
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
  final _progress = StreamController<double>.broadcast();
  Completer<void>? _playing;

  void finish() {
    final playing = _playing;
    _playing = null;
    playing?.complete();
  }

  @override
  Future<void> play(AyahClip clip, {required bool repeat}) {
    finish();
    log.add('${clip.start.inMilliseconds} $repeat');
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
  setUp(rootBundle.clear);

  test('ayah times belong to the shipped recitations, in order', () {
    final source = File('assets/data/ayah-times.json').readAsStringSync();
    final times = AyahTimes(source);
    final counts = {1: 7, 67: 30, 112: 4, 113: 5, 114: 6};
    final json = jsonDecode(source) as Map<String, dynamic>;
    expect(json.keys.map(int.parse), counts.keys);
    for (final MapEntry(key: surah, value: count) in counts.entries) {
      final entry = json['$surah'] as Map;
      // A replaced recording needs its times measured again.
      expect(
        sha256
            .convert(File(entry['asset'] as String).readAsBytesSync())
            .toString(),
        entry['sha256'],
      );
      var previous = Duration.zero;
      for (var ayah = 1; ayah <= count; ayah++) {
        final clip = times.clip(surah, ayah);
        if (surah == 1 && ayah == 1) {
          expect(clip, isNull, reason: 'The recording has no basmala');
          continue;
        }
        expect(clip!.end - clip.start, greaterThan(const Duration(seconds: 2)));
        // Neighbours may share the breath between them, no more.
        expect(
          clip.start,
          greaterThanOrEqualTo(previous - const Duration(milliseconds: 400)),
        );
        previous = clip.end;
      }
      expect(times.clip(surah, count + 1), isNull);
    }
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
    late MockStreamHandlerEventSink engine;
    messenger.setMockMethodCallHandler(session, (_) async => null);
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(
        onListen: (_, sink) {
          engine = sink;
        },
      ),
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
    await tester.tap(find.text('الملك'));
    await settle();
    await tester.tap(find.text('ابدأ التسميع'));
    await settle();
    void send(Map<String, Object?> event) =>
        engine.success({'session': 's', 'event': jsonEncode(event)});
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
    await tester.tap(find.text('إنهاء التسميع'));
    await settle();
    expect(find.text('أخطاء الحفظ: 2'), findsOneWidget);
    expect(find.text('استماع للسورة'), findsOneWidget);
    expect(find.text('اسمع الآية'), findsNWidgets(2));
    expect(player.stopBeforePlayback, isNull);

    final times = AyahTimes(
      File('assets/data/ayah-times.json').readAsStringSync(),
    );
    String start(int ayah) => '${times.clip(67, ayah)!.start.inMilliseconds}';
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

    // Reciting again silences it before the microphone opens.
    await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
    await settle();
    await tester.tap(find.text('إعادة التسميع'));
    await settle();
    expect(audio.log.last, 'stop');
    expect(find.text('إنهاء التسميع'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await settle();
    expect(audio.log.last, 'dispose');
  });
}
