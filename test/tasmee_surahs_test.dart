import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_engine.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_page_view.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_pages.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_screen.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/recitations_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

SurahModel _surah(int number, String name) => SurahModel(
  id: 's$number',
  number: number,
  name: name,
  reciterName: 'معاذ السريحي',
  durationSeconds: 1,
  durationText: '',
  audioPath: 'bundled',
  available: true,
  fileSizeBytes: 0,
  fileSizeText: '',
  isBundled: true,
);

class _Catalog extends RecitationsProvider {
  @override
  List<SurahModel> get surahs => [
    _surah(96, 'العلق'),
    _surah(97, 'القدر'),
    _surah(98, 'البينة'),
  ];
}

class _Player extends PlayerProvider {
  final audio = <String>[];
  @override
  Future<void> beginTasmeeAudio(Future<void> Function() finish) async =>
      audio.add('begin');
  @override
  void endTasmeeAudio() => audio.add('end');
}

/// Page 598 holds the end of Al-Alaq, Al-Qadr and the start of Al-Bayyinah.
void main() {
  setUp(TasmeeEngine.reset);
  setUp(rootBundle.clear);
  setUp(() async {
    TasmeePages.instance.clear();
    for (final page in [597, 598, 599]) {
      expect(await TasmeePages.instance.load(page), isNotNull);
    }
  });

  late List<Map<Object?, Object?>> passages;
  late List<String> log;
  late _Player player;
  late WidgetTester tester;
  const events = EventChannel('dev.tilawa/events');

  Future<void> settle() async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester t, {int surah = 97, int last = 5}) async {
    tester = t;
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(375, 812);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'tasmee_bell': false});
    passages = [];
    log = [];
    const methods = MethodChannel('dev.tilawa/methods');
    const audio = MethodChannel('com.ryanheise.audio_session');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(audio, (_) async => null);
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(onListen: (_, sink) {}),
    );
    messenger.setMockMethodCallHandler(methods, (call) async {
      log.add(call.method);
      switch (call.method) {
        case 'create':
          return {
            'model': jsonEncode({'id': 'lite', 'sha256': '532f6195f75e4801ce4f99797de891debc5dc6bde27d9cfc4d9a8ab87409533a', 'backend': 'test'}),
            'capabilities': jsonEncode({
              'type': 'capabilities',
              'modelVersion': 'v3',
              'referenceVersion': 'ref-v3',
              'supported': <String>[],
              'unsupported': <String>[],
            }),
          };
        case 'start':
          passages.add((call.arguments as Map)['passage'] as Map);
          return {'id': 's${passages.length}', 'mode': 'memorization'};
        case 'stop':
          return <String>[];
      }
      return null;
    });
    player = _Player();
    final catalog = _Catalog();
    addTearDown(() {
      messenger.setMockMethodCallHandler(methods, null);
      messenger.setMockStreamHandler(events, null);
      messenger.setMockMethodCallHandler(audio, null);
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
          home: TasmeeScreen(passage: (surah: surah, first: 1, last: last)),
        ),
      ),
    );
    await settle();
    await tester.tap(find.text('ابدأ التسميع'));
    await settle();
  }

  Future<void> send(Map<String, Object?> event) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      events.name,
      const StandardMethodCodec().encodeSuccessEnvelope({
        'session': 's${passages.length}',
        'event': jsonEncode(event),
      }),
      (_) {},
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
  }

  Future<void> recite(int surah, int ayah, int words) => send({
    'type': 'position',
    'timeMs': 20,
    'state': 'locked',
    'referenceVersion': 'ref-v3',
    'observed': [
      {
        'word': {'surah': surah, 'ayah': ayah, 'word': words},
        'span': {
          'start': {'surah': surah, 'ayah': ayah, 'word': 1},
          'end': {'surah': surah, 'ayah': ayah, 'word': words},
        },
        'confidence': .95,
        'cost': 0,
        'per': 0,
      },
    ],
  });

  Future<void> miss(String id, int surah, int ayah, int word) => send({
    'type': 'checker',
    'id': id,
    'timeMs': 30,
    'state': 'confirmed',
    'confidence': .95,
    'errorClass': 'omitted_word',
    'location': {'surah': surah, 'ayah': ayah, 'word': word},
  });

  /// One sound event of 160 ms: silence, or a voice.
  Future<void> sounds(bool voice) {
    final frame = String.fromCharCodes([
      for (var i = 0; i < 38; i++) 256 + (i == (voice ? 5 : 0) ? 1 : 900),
    ]);
    return send({'type': 'sounds', 'start': 0, 'n': 4, 'frames': frame * 4});
  }

  Future<void> qadr() async {
    for (final (ayah, words) in [(1, 5), (2, 5), (3, 6), (4, 9), (5, 5)]) {
      await recite(97, ayah, words);
    }
  }

  (int, int, int) at(Map<Object?, Object?> passage) => (
    passage['surah'] as int,
    passage['fromAyah'] as int,
    passage['toAyah'] as int,
  );

  TasmeePageView view() => tester
      .widgetList<TasmeePageView>(find.byType(TasmeePageView))
      .firstWhere((view) => view.number == 598);

  Offset number(int surah, int ayah) {
    final page = TasmeePages.instance.ready(598)!;
    final box = tester.getRect(find.byWidget(view()));
    final layout = TasmeePageLayout.of(page, box.size);
    for (final (index, row) in page.rows.indexed) {
      if (row is! TasmeeLineRow) continue;
      for (final (s, a, bounds) in row.markers) {
        if (s == surah && a == ayah) {
          return box.topLeft +
              Offset(layout.at(page, bounds.center.dx), layout.middle(index));
        }
      }
    }
    throw StateError('no such ayah');
  }

  testWidgets('a touch on any ayah of the page begins there', (tester) async {
    await open(tester);
    expect(find.text('اقرأ من الآية 1، أو المس آية أخرى'), findsOneWidget);
    await tester.tapAt(number(98, 3));
    await settle();
    expect(at(passages.last), (98, 3, 8));
    expect(view().inRange(98, 3), isTrue);
    expect(view().inRange(97, 1), isFalse);
    await tester.tapAt(number(96, 15));
    await settle();
    expect(at(passages.last), (96, 15, 19));
    // The page stays, and the audio is not opened anew.
    expect(player.audio, ['begin']);

    // Once recited, a touch asks first.
    await recite(96, 15, 5);
    await tester.tapAt(number(97, 2));
    await settle();
    expect(passages, hasLength(3));
    expect(find.text('سورة القدر، الآية 2'), findsOneWidget);
    await tester.tap(find.text('سمّع من هنا'));
    await settle();
    expect(at(passages.last), (97, 2, 5));
    await recite(97, 2, 5);
    await miss('m', 97, 2, 3);
    await tester.tap(find.text('إنهاء'));
    await settle();
    // One result for both, the mistake on its own ayah.
    expect(find.text('العلق · القدر'), findsOneWidget);
    expect(find.textContaining('خطأ واحد · '), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(
      [
        for (final entry in prefs.getStringList('tasmee_sessions_v1')!)
          (jsonDecode(entry) as Map)['surah'],
      ],
      [97, 96],
    );
    expect(prefs.getStringList('tasmee_weak_v1'), ['97:2']);
    expect(player.audio, ['begin', 'end']);
    await tester.tap(find.byIcon(Icons.expand_more));
    await settle();
    expect(find.textContaining('الآية 2 من القدر ·'), findsOneWidget);
    expect(find.text('السور'), findsOneWidget);
    await tester.tap(find.text('من عند الخطأ'));
    await settle();
    expect(at(passages.last), (97, 2, 5));
    await tester.tap(find.text('إنهاء'));
    await settle();
    // Nothing recited: again goes back to where the session began.
    await tester.tap(find.text('إعادة التسميع'));
    await settle();
    expect(at(passages.last), (96, 15, 19));
    await tester.tap(find.text('إنهاء'));
    await settle();
  });

  testWidgets('reading on goes into the next surah by itself', (tester) async {
    await open(tester);
    await qadr();
    expect(passages, hasLength(1));
    // Silence is told by the engine too, and does not hold the session open.
    for (var i = 0; i < 8; i++) {
      await sounds(false);
      await tester.pump(const Duration(milliseconds: 200));
    }
    await settle();
    expect(at(passages.last), (98, 1, 8));
    expect(find.textContaining('أكمل سورة البينة'), findsOneWidget);
    // The basmala is heard, so the session waits for the first words.
    for (var i = 0; i < 4; i++) {
      await sounds(true);
      await tester.pump(const Duration(seconds: 2));
    }
    expect(find.text('إنهاء'), findsOneWidget);
    // The first word said while the microphone opened is no mistake.
    await miss('a', 98, 1, 1);
    await recite(98, 1, 5);
    expect(find.text('لا أخطاء'), findsOneWidget);
    await miss('b', 98, 1, 7);
    expect(find.text('خطأ واحد'), findsOneWidget);
    expect(view().inRange(97, 5), isTrue);
    expect(player.audio, ['begin']);
    await tester.tap(find.text('إنهاء'));
    await settle();
    expect(find.text('القدر · البينة'), findsOneWidget);
    await tester.tap(find.text('من جديد'));
    await settle();
    expect(at(passages.last), (97, 1, 5));
    await tester.tap(find.text('إنهاء'));
    await settle();
  });

  testWidgets('a reader who stops with the surah gets its result alone', (
    tester,
  ) async {
    await open(tester);
    await qadr();
    for (var i = 0; i < 45; i++) {
      await sounds(false);
      await tester.pump(const Duration(milliseconds: 200));
      if (i % 5 == 0) await settle();
    }
    await settle();
    expect(find.text('إنهاء'), findsNothing);
    expect(find.text('ما شاء الله'), findsOneWidget);
    expect(find.text('القدر'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('tasmee_sessions_v1'), hasLength(1));
    await tester.tap(find.text('إعادة التسميع'));
    await settle();
    expect(at(passages.last), (97, 1, 5));
    await tester.tap(find.text('إنهاء'));
    await settle();
  });

  testWidgets('ayahs chosen short of the end of a surah stop there', (
    tester,
  ) async {
    await open(tester, last: 2);
    await recite(97, 1, 5);
    await recite(97, 2, 5);
    for (var i = 0; i < 25; i++) {
      await sounds(false);
      await tester.pump(const Duration(milliseconds: 200));
    }
    await settle();
    expect(passages, hasLength(1));
    expect(find.text('إنهاء'), findsNothing);
  });
}
