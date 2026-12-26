import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/app_colors.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_engine.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_page_view.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_pages.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_screen.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/recitations_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _surah = SurahModel(
  id: 'baqara',
  number: 2,
  name: 'البقرة',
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
  List<SurahModel> get surahs => [_surah];
}

class _Player extends PlayerProvider {
  _Player(this.events);
  final List<String> events;
  @override
  Future<void> beginTasmeeAudio(Future<void> Function() finishTasmee) async =>
      events.add('pause-player');
  @override
  void endTasmeeAudio() => events.add('release-microphone');
  @override
  Future<void> prepareSurah(
    SurahModel surah, {
    bool autoplay = false,
    Duration? initialPosition,
    bool keepCurrentPlaylist = false,
    bool Function()? shouldAutoplay,
  }) async {
    expect(surah, _surah);
    expect(autoplay, isTrue);
    events.add('play-surah');
  }
}

void main() {
  setUp(TasmeeEngine.reset);
  // Reading a page takes real time, which the tests' own clock does not give.
  setUp(() async {
    TasmeePages.instance.clear();
    for (final page in [2, 3, 4]) {
      expect(await TasmeePages.instance.load(page), isNotNull);
    }
  });
  // Cached asset futures belong to the test zone that first loaded them.
  setUp(rootBundle.clear);

  testWidgets(
    'explicit start, range, download retry, hidden Quran and listening after microphone release',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final log = <String>[];
      late MockStreamHandlerEventSink engine;
      final player = _Player(log);
      final catalog = _Catalog();
      final messenger = tester.binding.defaultBinaryMessenger;
      const methods = MethodChannel('dev.tilawa/methods');
      const events = EventChannel('dev.tilawa/events');
      const audio = MethodChannel('com.ryanheise.audio_session');
      messenger.setMockMethodCallHandler(audio, (_) async => null);
      const screen = MethodChannel('com.faresaltaifi.muath_alsuraihi/screen');
      final awake = <Object?>[], bells = <Object?>[];
      messenger.setMockMethodCallHandler(screen, (call) async {
        if (call.method == 'bell') {
          bells.add(call.arguments);
        } else {
          awake.add(call.arguments);
        }
        return null;
      });
      var attempts = 0;
      messenger.setMockStreamHandler(
        events,
        MockStreamHandler.inline(
          onListen: (_, sink) {
            engine = sink;
          },
        ),
      );
      messenger.setMockMethodCallHandler(methods, (call) async {
        log.add(call.method);
        switch (call.method) {
          case 'create':
            final options = (call.arguments as Map)['options'] as Map;
            expect(options['telemetry'], isFalse);
            expect(options['tier'], 'lite');
            expect(options['models'], 'v3');
            if (++attempts == 1) throw PlatformException(code: 'DownloadError');
            return {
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
            };
          case 'start':
            expect((call.arguments as Map)['passage'], {
              'surah': 2,
              'fromAyah': 2,
              'toAyah': 2,
            });
            return {'id': 'tasmee-test-session', 'mode': 'memorization'};
          case 'stop':
            // Audio queued before the stop still reports its last word.
            engine.success({
              'session': 'tasmee-test-session',
              'event': jsonEncode({
                'type': 'position',
                'timeMs': 20,
                'state': 'locked',
                'referenceVersion': 'ref-v3',
                'observed': [
                  {
                    'word': {'surah': 2, 'ayah': 2, 'word': 2},
                    'span': {
                      'start': {'surah': 2, 'ayah': 2, 'word': 2},
                      'end': {'surah': 2, 'ayah': 2, 'word': 2},
                    },
                    'confidence': .95,
                    'cost': 0,
                    'per': 0,
                  },
                ],
              }),
            });
            await Future<void>.delayed(const Duration(milliseconds: 5));
            return <String>[];
          default:
            return null;
        }
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(methods, null);
        messenger.setMockMethodCallHandler(audio, null);
        messenger.setMockMethodCallHandler(screen, null);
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
          child: const MaterialApp(home: TasmeeScreen()),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      // It opens on the Mushaf; the surahs are one touch away.
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('اختر سورة'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), '٢');
      await tester.pumpAndSettle();
      await tester.tap(find.text('سورة البقرة'));
      await tester.pumpAndSettle();
      expect(log, isEmpty);
      await tester.tap(find.text('نطاق الآيات'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '٢');
      await tester.enterText(find.byType(TextFormField).last, '٢');
      await tester.tap(find.text('اعتماد'));
      await tester.pumpAndSettle();
      expect(find.textContaining('ذَٰلِكَ'), findsNothing);
      await tester.tap(find.text('إظهار الآيات للمساعدة'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('ذَٰلِكَ', findRichText: true),
        150,
      );
      expect(
        find.textContaining('ذَٰلِكَ', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('استماع'), findsNothing);
      await tester.scrollUntilVisible(find.text('ابدأ التسميع'), -150);
      await tester.tap(find.text('ابدأ التسميع'));
      await tester.pumpAndSettle();
      expect(log, ['create']);
      expect(find.textContaining('تعذر تجهيز نموذج'), findsOneWidget);
      await tester.tap(find.text('ابدأ التسميع'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(log, ['create', 'create', 'pause-player', 'start', 'listen']);
      expect(awake.last, isTrue, reason: 'A locked screen ends the session');
      expect(find.text('إنهاء'), findsOneWidget);
      // The choice made before starting is kept, and can be changed live.
      expect(find.text('إخفاء'), findsOneWidget);
      await tester.tap(find.text('إخفاء'));
      await tester.pumpAndSettle();
      expect(find.text('إظهار'), findsOneWidget);
      // The page shows the place of a word; here the first of the ayah.
      TasmeeLook first() {
        final view = tester.widget<TasmeePageView>(find.byType(TasmeePageView));
        final word = TasmeePages.instance
            .ready(2)!
            .rows
            .whereType<TasmeeLineRow>()
            .expand((row) => row.words)
            .firstWhere((w) => w.ayah == 2 && w.word == 1);
        return view.look(word);
      }

      void checker(String id, String kind) => engine.success({
        'session': 'tasmee-test-session',
        'event': jsonEncode({
          'type': 'checker',
          'id': id,
          'timeMs': 10,
          'state': 'confirmed',
          'confidence': .95,
          'errorClass': kind,
          'location': {'surah': 2, 'ayah': 2, 'word': 1},
        }),
      });
      expect(first().visible, isFalse);
      final beforeMistake = first().tone;
      final vibrations = <Object?>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          vibrations.add(call.arguments);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      checker('t', 'madd_natural');
      await tester.pumpAndSettle();
      expect(vibrations, isEmpty);
      expect(bells, isEmpty);
      expect(first().tone, beforeMistake);
      expect(first().mark, isNull);
      checker('m', 'omitted_word');
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      // Two full vibrations and one bell, without having to turn anything on.
      expect(vibrations, [null, null]);
      expect(bells, ['assets/audio/tasmee_bell.wav']);
      // Marked red, yet the unread word itself stays hidden.
      expect(first().visible, isFalse);
      final red = Theme.of(
        tester.element(find.byType(PageView)),
      ).colorScheme.error;
      expect(first().mark, red);
      expect(find.text('خطأ واحد'), findsOneWidget);
      // Without a recording of the ayah the session goes on.
      await tester.tap(find.text('استماع'));
      await tester.pumpAndSettle();
      expect(find.text('لا يتوفر تسجيل لهذه الآية.'), findsOneWidget);
      expect(log.last, 'listen');
      ScaffoldMessenger.of(tester.element(find.text('إنهاء')))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.tap(find.text('إنهاء'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(
        log,
        containsAllInOrder([
          'listen',
          'stop',
          'disposeSession',
          'release-microphone',
        ]),
      );
      expect(awake.last, isFalse);
      final prefs = await SharedPreferences.getInstance();
      final saved =
          jsonDecode(prefs.getStringList('tasmee_sessions_v1')!.single) as Map;
      expect(saved['surah'], 2);
      expect(saved['first'], 2);
      expect(saved['last'], 2);
      expect(saved['revealed'], 1);
      // Shown and missed, so it is not recited clean.
      expect(saved['clean'], isEmpty);
      expect(saved['errors'], hasLength(1));
      expect(saved['notes'], isEmpty);
      // The result shows the missed word itself, red on its own page.
      expect(first().visible, isTrue);
      expect((first().ink, first().mark), (red, red));
      expect(find.textContaining('خطأ واحد · '), findsOneWidget);
      await tester.tap(find.byIcon(Icons.expand_more));
      await tester.pumpAndSettle();
      expect(find.text('أخطاء الحفظ: 1'), findsOneWidget);
      // Without a verified recording the ayah can still be read.
      expect(find.text('اسمع الآية'), findsNothing);
      await tester.tap(find.textContaining('الآية 2 ·'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('ذَٰلِكَ ٱلْكِتَـٰبُ', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('ملاحظات التجويد'), findsNothing);
      expect(saved['total'], 7);
      expect(prefs.getStringList('tasmee_weak_v1'), ['2:2']);
      await tester.tap(find.text('من جديد'));
      await tester.pumpAndSettle();
      // Still unread, so the earlier mistake does not give its place away.
      expect(first(), (visible: false, tone: null, ink: null, mark: null));
      expect(attempts, 2);
      expect(log.where((event) => event == 'listen'), hasLength(2));
      // An engine that ends by itself ends the session on screen too.
      engine.success({'session': 'tasmee-test-session', 'ended': true});
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      expect(find.text('إنهاء'), findsNothing);
      expect(find.text('إعادة التسميع'), findsOneWidget);
      expect(awake.last, isFalse);
      // Nothing was recited, so nothing was saved.
      expect(prefs.getStringList('tasmee_sessions_v1'), hasLength(1));

      // A session whose last word was recited ends by itself after a silence.
      await tester.tap(find.text('إعادة التسميع'));
      await tester.pumpAndSettle();
      Future<void> recite(int from) async {
        engine.success({
          'session': 'tasmee-test-session',
          'event': jsonEncode({
            'type': 'position',
            'timeMs': 20,
            'state': 'locked',
            'referenceVersion': 'ref-v3',
            'observed': [
              {
                'word': {'surah': 2, 'ayah': 2, 'word': 7},
                'span': {
                  'start': {'surah': 2, 'ayah': 2, 'word': from},
                  'end': {'surah': 2, 'ayah': 2, 'word': 7},
                },
                'confidence': .95,
                'cost': 0,
                'per': 0,
              },
            ],
          }),
        });
        await tester.pump();
        await tester.pump();
      }

      await recite(2);
      expect(first().visible, isFalse);
      await tester.pump(const Duration(seconds: 6));
      expect(find.text('إنهاء'), findsOneWidget);
      await recite(1);
      // Recited now: the mistake of the earlier session shows behind it.
      expect(first().tone, isNotNull);
      expect(first().mark, isNull);
      expect(find.text('أتممت المقطع'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('إنهاء'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      expect(find.text('إنهاء'), findsNothing);
      expect(find.text('ما شاء الله'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      // Recited whole from memory: no longer to be reviewed.
      expect(prefs.getStringList('tasmee_weak_v1'), isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );

  for (final stored in [null, true]) {
    testWidgets('tajweed is off by default and remembers the choice: $stored', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        if (stored != null) 'tasmee_tajweed': stored,
      });
      final player = _Player([]);
      final catalog = _Catalog();
      addTearDown(() {
        player.dispose();
        catalog.dispose();
      });
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PlayerProvider>.value(value: player),
            ChangeNotifierProvider<RecitationsProvider>.value(value: catalog),
          ],
          child: const MaterialApp(home: TasmeeScreen()),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();
      // Set once, on the first page, for every surah.
      await tester.tap(find.byTooltip('إعدادات التسميع'));
      await tester.pumpAndSettle();
      expect(find.text('إرسال تسجيلي لتحسين التسميع'), findsNothing);
      expect(find.text('التلقين عند التوقف'), findsNothing);
      final stop = find.widgetWithText(SwitchListTile, 'التوقف عند الخطأ');
      expect(tester.widget<SwitchListTile>(stop).value, isFalse);
      await tester.tap(stop);
      await tester.pumpAndSettle();
      expect(find.text('يطلب إعادة الكلمة عند الخطأ أو الشك.'), findsOneWidget);
      expect(
        (await SharedPreferences.getInstance()).getBool(
          'tasmee_stop_at_mistakes',
        ),
        isTrue,
      );
      final toggle = find.widgetWithText(SwitchListTile, 'فحص التجويد');
      expect(tester.widget<SwitchListTile>(toggle).value, stored ?? false);
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('tasmee_tajweed'), !(stored ?? false));
      // The bell and the vibration are one choice.
      final alert = find.widgetWithText(SwitchListTile, 'التنبيه عند الخطأ');
      expect(tester.widget<SwitchListTile>(alert).value, isTrue);
      await tester.tap(alert);
      await tester.pumpAndSettle();
      expect(prefs.getBool('tasmee_bell'), isFalse);
      expect(prefs.getBool('tasmee_haptic'), isFalse);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      await tester.tap(find.text('اختر سورة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('سورة البقرة'));
      await tester.pumpAndSettle();
      // The page of the surah keeps only what belongs to this recitation.
      expect(find.text('إظهار الآيات للمساعدة'), findsOneWidget);
      expect(find.byType(SwitchListTile), findsOneWidget);
      await tester.tap(find.byTooltip('إعدادات التسميع'));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(stop).value, isTrue);
      expect(tester.widget<SwitchListTile>(alert).value, isFalse);
    });
  }

  testWidgets('one engine serves every visit, and a lost microphone reconnects', (
    tester,
  ) async {
    // The smallest iPhone, so that the extra notices must fit too.
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final messenger = tester.binding.defaultBinaryMessenger;
    const methods = MethodChannel('dev.tilawa/methods');
    const events = EventChannel('dev.tilawa/events');
    const audio = MethodChannel('com.ryanheise.audio_session');
    messenger.setMockMethodCallHandler(audio, (_) async => null);
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(onListen: (_, sink) {}),
    );
    final log = <String>[];
    final passages = <Object?>[];
    messenger.setMockMethodCallHandler(methods, (call) async {
      log.add(call.method);
      switch (call.method) {
        case 'create':
          return {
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
          };
        case 'start':
          passages.add((call.arguments as Map)['passage']);
          return {'id': 's${passages.length}', 'mode': 'memorization'};
        case 'stop':
          return <String>[];
      }
      return null;
    });
    final player = _Player([]);
    final catalog = _Catalog();
    addTearDown(() {
      messenger.setMockMethodCallHandler(methods, null);
      messenger.setMockStreamHandler(events, null);
      messenger.setMockMethodCallHandler(audio, null);
      player.dispose();
      catalog.dispose();
    });
    Widget app(Widget home) => MultiProvider(
      providers: [
        ChangeNotifierProvider<PlayerProvider>.value(value: player),
        ChangeNotifierProvider<RecitationsProvider>.value(value: catalog),
      ],
      child: MaterialApp(home: home),
    );
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    for (var visit = 1; visit <= 3; visit++) {
      await tester.pumpWidget(app(TasmeeScreen(key: ValueKey(visit))));
      await settle();
      await tester.tap(find.text('اختر سورة'));
      await settle();
      await tester.tap(find.text('سورة البقرة'));
      await settle();
      await tester.tap(find.text('ابدأ التسميع'));
      await settle();
      expect(find.text('إنهاء'), findsOneWidget);
      if (visit < 3) {
        await tester.pumpWidget(app(const SizedBox()));
        await settle();
      }
    }
    expect(log.where((m) => m == 'create'), hasLength(1));
    expect(log, isNot(contains('dispose')));

    Future<void> recite(int ayah, int word) async {
      // The plugin listens once for the whole run, so speak on its channel.
      final event = const StandardMethodCodec().encodeSuccessEnvelope({
        'session': 's${passages.length}',
        'event': jsonEncode({
          'type': 'position',
          'timeMs': 20,
          'state': 'locked',
          'referenceVersion': 'ref-v3',
          'observed': [
            {
              'word': {'surah': 2, 'ayah': ayah, 'word': word},
              'span': {
                'start': {'surah': 2, 'ayah': ayah, 'word': 1},
                'end': {'surah': 2, 'ayah': ayah, 'word': word},
              },
              'confidence': .95,
              'cost': 0,
              'per': 0,
            },
          ],
        }),
      });
      await messenger.handlePlatformMessage(events.name, event, (_) {});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    int page() => tester
        .widget<PageView>(find.byType(PageView))
        .controller!
        .page!
        .round();
    // The page turns with the reader, not with each ayah.
    await recite(1, 1);
    expect(page(), 0);
    await recite(6, 1);
    await settle();
    expect(page(), 1);
    expect(find.text('البقرة ٣'), findsOneWidget);
    // Turned back by the reader, who can go on where they were.
    expect(find.text('ارجع لموضعك'), findsNothing);
    await tester.tap(find.byTooltip('الصفحة السابقة'));
    await settle();
    expect(page(), 0);
    expect(find.text('البقرة ٢'), findsOneWidget);
    await recite(6, 2);
    await settle();
    expect(page(), 0);
    await tester.tap(find.text('ارجع لموضعك'));
    await settle();
    expect(page(), 1);
    expect(find.text('ارجع لموضعك'), findsNothing);
    await recite(3, 2);
    await settle();
    expect(page(), 0);
    expect(find.text('أعد الاتصال'), findsNothing);
    await tester.pump(const Duration(seconds: 13));
    expect(find.text('لا أسمعك'), findsOneWidget);
    await recite(3, 3);
    expect(find.text('أعد الاتصال'), findsNothing);
    TasmeeLook look(int word) {
      final view = tester
          .widgetList<TasmeePageView>(find.byType(TasmeePageView))
          .firstWhere((view) => view.number == 2);
      return view.look(
        TasmeePages.instance
            .ready(2)!
            .rows
            .whereType<TasmeeLineRow>()
            .expand((row) => row.words)
            .firstWhere((w) => w.ayah == 3 && w.word == word),
      );
    }

    // The word being recited is green, and no other is.
    expect(look(3).ink, AppColors.emerald);
    expect(look(2).ink, isNull);
    // A reader who stops is prompted with the next word, and with it alone.
    await tester.pump(const Duration(seconds: 5));
    expect(look(4).visible, isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(look(4).visible, isTrue);
    await tester.pump(const Duration(seconds: 6));
    expect(look(5).visible, isFalse);
    log.clear();
    await tester.tap(find.text('أعد الاتصال'));
    await settle();
    expect((passages.last as Map)['fromAyah'], 3);
    // Audio waiting in a stalled engine is dropped with the old session.
    expect(log, containsAllInOrder(['disposeSession', 'start', 'listen']));
    expect(log, isNot(contains('stop')));
    await recite(3, 4);
    expect(find.text('لا أسمعك'), findsNothing);
    final mistake = const StandardMethodCodec().encodeSuccessEnvelope({
      'session': 's${passages.length}',
      'event': jsonEncode({
        'type': 'checker',
        'id': 'm',
        'timeMs': 30,
        'state': 'confirmed',
        'confidence': .8,
        'errorClass': 'omitted_word',
        'location': {'surah': 2, 'ayah': 3, 'word': 2},
      }),
    });
    final bells = <Object?>[];
    const screen = MethodChannel('com.faresaltaifi.muath_alsuraihi/screen');
    messenger.setMockMethodCallHandler(screen, (call) async {
      if (call.method == 'bell') bells.add(call.arguments);
      return null;
    });
    await messenger.handlePlatformMessage(events.name, mistake, (_) {});
    await tester.pump(const Duration(milliseconds: 700));
    expect(bells, hasLength(1));
    expect(find.text('خطأ واحد'), findsOneWidget);
    expect(find.textContaining('غير مؤكد'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp('الآية 3: .*تحتاج مراجعة')),
      findsOneWidget,
    );
    Future<void> judge(String id, String state, int word) async {
      await messenger.handlePlatformMessage(
        events.name,
        const StandardMethodCodec().encodeSuccessEnvelope({
          'session': 's${passages.length}',
          'event': jsonEncode({
            'type': 'checker',
            'id': id,
            'timeMs': 40,
            'state': state,
            'confidence': .95,
            'errorClass': 'omitted_word',
            'location': {'surah': 2, 'ayah': 3, 'word': word},
          }),
        }),
        (_) {},
      );
      await tester.pump(const Duration(milliseconds: 700));
    }

    // It wavers back and forth: no second bell.
    await judge('m', 'uncertain', 2);
    expect(find.text('لا أخطاء'), findsOneWidget);
    await judge('m', 'confirmed', 2);
    expect(bells, hasLength(1));
    expect(
      find.bySemanticsLabel(RegExp('الآية 3: .*تحتاج مراجعة')),
      findsOneWidget,
    );
    await tester.tap(find.text('إنهاء'));
    await settle();
    expect(look(2).mark, isNotNull);
    await tester.tap(find.byIcon(Icons.expand_more));
    await settle();
    await tester.scrollUntilVisible(
      find.text('أخطاء الحفظ: 1'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    Future<void> showDrill() => tester.scrollUntilVisible(
      find.text('مواضع الخطأ فقط'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await showDrill();
    expect(find.text('من عند الخطأ'), findsOneWidget);
    expect(find.text('من جديد'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('tasmee_sessions_v1'), hasLength(2));
    expect(prefs.getStringList('tasmee_weak_v1'), isNotEmpty);
    // «ما أخطأت» takes the place out of the saved session, and can be undone.
    List<dynamic> saved() =>
        (jsonDecode(prefs.getStringList('tasmee_sessions_v1')!.first)
                as Map)['errors']
            as List;
    expect(saved(), hasLength(1));
    await tester.ensureVisible(find.textContaining('للمراجعة').last);
    await settle();
    await tester.tap(find.textContaining('للمراجعة').last);
    await settle();
    await tester.ensureVisible(find.text('ما أخطأت'));
    await settle();
    await tester.tap(find.text('ما أخطأت'));
    await settle();
    expect(find.text('أخطاء الحفظ: 1'), findsNothing);
    expect(find.text('مواضع الخطأ فقط'), findsNothing);
    expect(saved(), isEmpty);
    expect(prefs.getStringList('tasmee_sessions_v1'), hasLength(2));
    await tester.tap(find.text('تراجع'));
    await settle();
    await showDrill();
    expect(saved(), hasLength(1));
    expect(prefs.getStringList('tasmee_sessions_v1'), hasLength(2));
    // On from the mistake to the end, then again from where it all began.
    final whole = passages.first as Map;
    await tester.tap(find.text('من عند الخطأ'));
    await settle();
    expect((passages.last as Map)['fromAyah'], 3);
    expect((passages.last as Map)['toAyah'], whole['toAyah']);
    await tester.tap(find.text('إنهاء'));
    await settle();
    await tester.tap(find.text('إعادة التسميع'));
    await settle();
    expect((passages.last as Map)['fromAyah'], whole['fromAyah']);
    // A place repeated alone is no dead end: going on reaches the same end.
    await recite(3, 3);
    await judge('n', 'confirmed', 2);
    await tester.tap(find.text('إنهاء'));
    await settle();
    await tester.tap(find.byIcon(Icons.expand_more));
    await settle();
    await showDrill();
    await tester.ensureVisible(find.text('مواضع الخطأ فقط'));
    await settle();
    await tester.tap(find.text('مواضع الخطأ فقط'));
    await settle();
    expect((passages.last as Map)['fromAyah'], 3);
    expect((passages.last as Map)['toAyah'], 3);
    await recite(3, 3);
    await judge('o', 'confirmed', 2);
    await tester.tap(find.text('إنهاء'));
    await settle();
    await tester.tap(find.text('من عند الخطأ'));
    await settle();
    expect((passages.last as Map)['fromAyah'], 3);
    expect((passages.last as Map)['toAyah'], whole['toAyah']);
    await tester.tap(find.text('إنهاء'));
    await settle();
    await tester.tap(find.text('إعادة التسميع'));
    await settle();
    expect((passages.last as Map)['fromAyah'], whole['fromAyah']);
    expect((passages.last as Map)['toAyah'], whole['toAyah']);
    await tester.tap(find.text('إنهاء'));
    await settle();
    await tester.pumpWidget(app(const SizedBox()));
    await settle();
    await TasmeeEngine.unload();
    expect(log, contains('dispose'));
  });

  testWidgets('a reader who chose no surah is found, and goes on there', (
    tester,
  ) async {
    // The smallest iPhone.
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final messenger = tester.binding.defaultBinaryMessenger;
    const methods = MethodChannel('dev.tilawa/methods');
    const events = EventChannel('dev.tilawa/events');
    const audio = MethodChannel('com.ryanheise.audio_session');
    messenger.setMockMethodCallHandler(audio, (_) async => null);
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(onListen: (_, sink) {}),
    );
    final log = <String>[];
    final passages = <Object?>[];
    var denied = false;
    messenger.setMockMethodCallHandler(methods, (call) async {
      log.add(call.method);
      switch (call.method) {
        case 'create':
          return {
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
          };
        case 'start':
          passages.add((call.arguments as Map)['passage']);
          return {'id': 'f${passages.length}', 'mode': 'free'};
        case 'listen':
          if (denied) {
            throw PlatformException(code: 'MicrophoneError', details: 'denied');
          }
        case 'stop':
          return <String>[];
      }
      return null;
    });
    final player = _Player([]);
    final catalog = _Catalog();
    addTearDown(() {
      messenger.setMockMethodCallHandler(methods, null);
      messenger.setMockStreamHandler(events, null);
      messenger.setMockMethodCallHandler(audio, null);
      player.dispose();
      catalog.dispose();
    });
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    Future<void> tell(Map<String, Object?> event) =>
        messenger.handlePlatformMessage(
          events.name,
          const StandardMethodCodec().encodeSuccessEnvelope({
            'session': 'f${passages.length}',
            'event': jsonEncode(event),
          }),
          (_) {},
        );
    Map<String, Object?> position(int surah, int ayah, int word, String state) {
      final ref = {'surah': surah, 'ayah': ayah, 'word': word};
      return {
        'type': 'position',
        'timeMs': 20,
        'state': state,
        'referenceVersion': 'ref-v3',
        'observed': [
          {
            'word': ref,
            'span': {
              'start': {'surah': surah, 'ayah': ayah, 'word': 1},
              'end': ref,
            },
            'confidence': .95,
            'cost': 0,
            'per': 0,
          },
        ],
      };
    }

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PlayerProvider>.value(value: player),
          ChangeNotifierProvider<RecitationsProvider>.value(value: catalog),
        ],
        child: const MaterialApp(home: TasmeeScreen()),
      ),
    );
    await settle();
    expect(find.text('اختبرني'), findsOneWidget);

    // Without a microphone the reader is told, on the Mushaf.
    denied = true;
    await tester.tap(find.text('سمّع من أي آية'));
    await settle();
    expect(find.textContaining('إذن الميكروفون'), findsOneWidget);
    expect(find.text('سمّع من أي آية'), findsOneWidget);
    denied = false;
    ScaffoldMessenger.of(tester.element(find.text('سمّع من أي آية')))
        .removeCurrentSnackBar();
    await settle();

    // Back goes to the Mushaf at rest, and nothing is kept.
    await tester.tap(find.text('سمّع من أي آية'));
    await settle();
    expect(passages.last, isNull);
    expect(find.text('اقرأ من أي آية'), findsOneWidget);
    expect(find.text('نبحث عن موضعك…'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle();
    expect(find.text('سمّع من أي آية'), findsOneWidget);
    expect(find.textContaining('لم نجد موضعك'), findsNothing);
    expect(log.last, 'disposeSession');

    // Ended before anything was found.
    await tester.tap(find.text('سمّع من أي آية'));
    await settle();
    await tell(position(2, 5, 1, 'ambiguous'));
    await settle();
    expect(find.text('اقرأ من أي آية'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    expect(find.textContaining('لم يتضح الموضع'), findsOneWidget);
    await tester.tap(find.byTooltip('إنهاء'));
    await settle();
    expect(find.textContaining('لم نجد موضعك'), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.text('سمّع من أي آية')))
        .removeCurrentSnackBar();
    await settle();

    // Left open, it does not listen for ever.
    await tester.tap(find.text('سمّع من أي آية'));
    await settle();
    await tester.pump(const Duration(minutes: 11));
    await settle();
    expect(find.textContaining('لم نجد موضعك'), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.text('سمّع من أي آية')))
        .removeCurrentSnackBar();
    await settle();

    await tester.tap(find.text('سمّع من أي آية'));
    await settle();
    // The ways to begin have gone, and the ayahs can be hidden.
    expect(find.text('اختبرني'), findsNothing);
    await tester.tap(find.text('أخفِ الآيات'));
    await settle();
    await tell({
      'type': 'place',
      'surah': 2,
      'ayah': 6,
      'word': 1,
      'to': 286,
      'timeMs': 2500,
    });
    await tell(position(2, 6, 3, 'locked'));
    await settle();
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('سورة البقرة · الآية ٦'), findsOneWidget);
    final view = tester.widget<TasmeePageView>(
      find.byType(TasmeePageView).first,
    );
    expect(view.number, 3);
    TasmeeLook look(int ayah, int word) => view.look(
      TasmeePages.instance
          .ready(3)!
          .rows
          .whereType<TasmeeLineRow>()
          .expand((row) => row.words)
          .firstWhere((w) => w.ayah == ayah && w.word == word),
    );
    expect(look(6, 1).visible, isTrue);
    expect(look(6, 5).visible, isFalse);
    // Told for a moment only.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('سورة البقرة · صفحة ٣'), findsOneWidget);
    expect(log.where((m) => m == 'listen'), hasLength(5));
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('إنهاء'));
    await settle();
    final prefs = await SharedPreferences.getInstance();
    final saved =
        jsonDecode(prefs.getStringList('tasmee_sessions_v1')!.single) as Map;
    expect((saved['surah'], saved['first'], saved['last']), (2, 6, 286));
    await tester.pumpWidget(const SizedBox());
    await settle();
  });

  testWidgets('cancelling does not wait for the download', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final download = Completer<Object?>();
    final messenger = tester.binding.defaultBinaryMessenger;
    const methods = MethodChannel('dev.tilawa/methods');
    const events = EventChannel('dev.tilawa/events');
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(onListen: (_, sink) {}),
    );
    var created = 0;
    messenger.setMockMethodCallHandler(methods, (call) {
      if (call.method == 'create') created++;
      return download.future;
    });
    final player = _Player([]);
    final catalog = _Catalog();
    addTearDown(() {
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
        child: const MaterialApp(home: TasmeeScreen()),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    await settle();
    await tester.tap(find.text('اختر سورة'));
    await settle();
    await tester.tap(find.text('سورة البقرة'));
    await settle();
    await tester.tap(find.text('ابدأ التسميع'));
    await settle();
    expect(created, 1);
    await tester.tap(find.text('إلغاء البدء'));
    await settle();
    expect(find.text('ابدأ التسميع'), findsOneWidget);
    // Starting again joins the same download.
    await tester.tap(find.text('ابدأ التسميع'));
    await settle();
    expect(created, 1);
    download.completeError(PlatformException(code: 'DownloadError'));
    await settle();
    expect(find.textContaining('تعذر تجهيز نموذج'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await settle();
  });

  testWidgets('damaged records do not close the screen', (tester) async {
    SharedPreferences.setMockInitialValues({
      'tasmee_weak_v1': ['2:5', 'x', '2:9999', '300:1'],
      'tasmee_sessions_v1': ['{broken', '{"surah": "2"}', '[]'],
    });
    final player = _Player([]);
    final catalog = _Catalog();
    addTearDown(() {
      player.dispose();
      catalog.dispose();
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PlayerProvider>.value(value: player),
          ChangeNotifierProvider<RecitationsProvider>.value(value: catalog),
        ],
        child: const MaterialApp(home: TasmeeScreen()),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
    expect(find.text('أخطاؤك'), findsOneWidget);
    await tester.tap(find.byTooltip('جلسات التسميع'));
    await tester.pumpAndSettle();
    expect(find.text('لا توجد جلسات محفوظة.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    // The basmala stands above the first ayah, apart from its words.
    await tester.tap(find.text('اختر سورة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('سورة البقرة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إظهار الآيات للمساعدة'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('الٓمٓ', findRichText: true),
      150,
    );
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            (widget.data?.startsWith('بِسْمِ') ?? false) &&
            widget.data!.split(' ').length == 4,
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('ٱلرَّحِيمِ الٓمٓ', findRichText: true),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved sessions separate memorization errors from tajweed', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'tasmee_sessions_v1': [
        jsonEncode({
          'date': '2026-12-15T10:00:00',
          'seconds': 30,
          'surah': 2,
          'first': 1,
          'last': 2,
          'revealed': 5,
          'errors': [
            {'ayah': 2, 'token': 0, 'kind': 'wrong_word'},
          ],
          'notes': [
            {'ayah': 2, 'token': 1, 'kind': 'madd_natural'},
          ],
        }),
        // Saved by Build 259, before notes and corrections existed.
        jsonEncode({
          'date': '2026-12-14T10:00:00',
          'seconds': 12,
          'surah': 2,
          'first': 1,
          'last': 1,
          'revealed': 1,
          'errors': <Object>[],
        }),
      ],
    });
    final player = _Player([]);
    final catalog = _Catalog();
    addTearDown(() {
      player.dispose();
      catalog.dispose();
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PlayerProvider>.value(value: player),
          ChangeNotifierProvider<RecitationsProvider>.value(value: catalog),
        ],
        child: const MaterialApp(home: TasmeeScreen()),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.tap(find.byTooltip('جلسات التسميع'));
    await tester.pumpAndSettle();
    expect(find.textContaining('أخطاء الحفظ 1 · التجويد 1'), findsOneWidget);
    expect(find.textContaining('أخطاء الحفظ 0 · التجويد 0'), findsOneWidget);
    await tester.tap(find.textContaining('أخطاء الحفظ 1'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Icon>(find.byIcon(Icons.graphic_eq)).color,
      AppColors.goldAccent,
    );
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });

  testWidgets('ayahs chosen in the Mushaf open at once, and back returns to it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final player = _Player([]);
    final catalog = _Catalog();
    addTearDown(player.dispose);
    addTearDown(catalog.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<PlayerProvider>.value(value: player),
        ChangeNotifierProvider<RecitationsProvider>.value(value: catalog),
      ],
      child: MaterialApp(home: Builder(builder: (context) => TextButton(
        child: const Text('mushaf page'),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const TasmeeScreen(passage: (surah: 2, first: 6, last: 16)))))))));
    await tester.tap(find.text('mushaf page'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.text('الآيات 6 إلى 16'), findsOneWidget);
    expect(find.text('ابدأ التسميع'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('mushaf page'), findsOneWidget);
  });

  testWidgets('a weak ayah opens its practice range and the engine warms up', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'tasmee_model_ready': true,
      'tasmee_sessions_v1': [
        jsonEncode({
          'date': '2026-12-14T10:00:00',
          'seconds': 12,
          'surah': 2,
          'first': 1,
          'last': 5,
          'revealed': 9,
          'errors': [
            {'ayah': 5, 'token': 0, 'kind': 'wrong_word'},
          ],
        }),
      ],
    });
    final log = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    const methods = MethodChannel('dev.tilawa/methods');
    const events = EventChannel('dev.tilawa/events');
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(onListen: (_, sink) {}),
    );
    messenger.setMockMethodCallHandler(methods, (call) async {
      log.add(call.method);
      throw PlatformException(code: 'DownloadError');
    });
    final player = _Player(log);
    final catalog = _Catalog();
    addTearDown(() {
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
        child: const MaterialApp(home: TasmeeScreen()),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
    // Readied as Tasmee opens: a recitation is one tap away.
    expect(log, ['create']);
    await tester.tap(find.text('أخطاؤك'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('البقرة · الآية 5'));
    await tester.pumpAndSettle();
    expect(find.text('الآيات 4 إلى 5'), findsOneWidget);
    // Loading ahead never opens the microphone, and its failure stays quiet.
    expect(log.toSet(), {'create'});
    expect(find.textContaining('تعذر'), findsNothing);
    expect(find.text('ابدأ التسميع'), findsOneWidget);
  });

  testWidgets('Tasmee opens where it was left, apart from the Mushaf, and listens only when asked', (tester) async {
    for (final size in const [Size(393, 852), Size(320, 568)]) {
      SharedPreferences.setMockInitialValues({
        'qcf4_last_page': 20,
        'tasmee_last_page': 598,
      });
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = size;
      addTearDown(tester.view.reset);
      final messenger = tester.binding.defaultBinaryMessenger;
      const methods = MethodChannel('dev.tilawa/methods');
      final log = <String>[];
      messenger.setMockMethodCallHandler(methods, (call) async {
        log.add(call.method);
        return null;
      });
      final player = _Player([]);
      final catalog = _Catalog();
      addTearDown(() {
        messenger.setMockMethodCallHandler(methods, null);
        player.dispose();
        catalog.dispose();
      });
      Future<void> settle() async {
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 60)),
          );
          await tester.pump(const Duration(milliseconds: 400));
        }
      }

      await tester.pumpWidget(
        MultiProvider(
          key: UniqueKey(),
          providers: [
            ChangeNotifierProvider<PlayerProvider>.value(value: player),
            ChangeNotifierProvider<RecitationsProvider>.value(value: catalog),
          ],
          child: MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Builder(
                builder: (context) => TextButton(
                  onPressed: () => TasmeeScreen.open(context),
                  child: const Text('الرئيسية'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('الرئيسية'));
      // A second touch opens it no second time.
      await tester.tap(find.text('الرئيسية'), warnIfMissed: false);
      await settle();
      expect(find.byType(TasmeeScreen, skipOffstage: false), findsOneWidget);
      expect(find.text('سورة العلق · صفحة ٥٩٨'), findsOneWidget);
      expect(tester.widget<TasmeePageView>(find.byType(TasmeePageView).first).number, 598);
      expect(log.where((m) => m == 'listen' || m == 'start'), isEmpty);
      // The page ends above the ways to begin, and they above the strip.
      final page = tester.getRect(find.byType(TasmeePageView).first);
      final ways = tester.getRect(find.text('أخطاؤك'));
      expect(page.bottom, lessThanOrEqualTo(ways.top));
      expect(ways.bottom, lessThan(tester.getRect(find.text('سمّع من أي آية')).top));

      await tester.tap(find.text('أخطاؤك'));
      await settle();
      expect(find.textContaining('لا أخطاء تراجعها'), findsOneWidget);
      ScaffoldMessenger.of(tester.element(find.text('أخطاؤك'))).removeCurrentSnackBar();
      await settle();

      // From the list, and from a surah of it, back leads to the page turned to.
      await tester.drag(find.byType(PageView), const Offset(-260, 0));
      await settle();
      final turned = tester.widget<TasmeePageView>(
        find.byType(TasmeePageView).hitTestable().first,
      ).number;
      expect(turned, isNot(598));
      await tester.tap(find.text('اختر سورة'));
      await settle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.tap(find.text('سورة البقرة'));
      await settle();
      expect(find.text('ابدأ التسميع'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle();
      expect(
        tester
            .widget<TasmeePageView>(
              find.byType(TasmeePageView).hitTestable().first,
            )
            .number,
        turned,
      );
      expect(find.text('سورة العلق · صفحة ٥٩٨'), findsNothing);
      expect(find.text('سمّع من أي آية'), findsOneWidget);
      await tester.tap(find.byTooltip('رجوع'));
      await settle();
      expect(find.byType(TasmeeScreen), findsNothing);
      // The place in the Mushaf has not moved, and Tasmee keeps its own.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('qcf4_last_page'), 20);
      expect(prefs.getInt('tasmee_last_page'), turned);
      await tester.tap(find.text('الرئيسية'));
      await settle();
      expect(
        tester.widget<TasmeePageView>(find.byType(TasmeePageView).first).number,
        turned,
      );
      expect(tester.takeException(), isNull);
    }
  });
}
