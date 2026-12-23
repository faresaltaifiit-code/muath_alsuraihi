import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_engine.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_quiz.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_quiz_screen.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_quran.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_review.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Player extends PlayerProvider {
  var held = 0;
  @override
  Future<void> beginTasmeeAudio(Future<void> Function() finishTasmee) async =>
      held++;
  @override
  void endTasmeeAudio() => held--;
}

void main() {
  late TasmeeQuran quran;
  setUpAll(
    () => quran = TasmeeQuran(
      File('assets/data/quran-uthmani.txt').readAsBytesSync(),
      File('assets/data/tasmee-word-index.json').readAsStringSync(),
    ),
  );
  setUp(() {
    TasmeeEngine.reset();
    SharedPreferences.setMockInitialValues({});
  });

  late _Player player;
  WeakAyah? closedWith;
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    List<String> history = const [],
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    player = _Player();
    addTearDown(player.dispose);
    closedWith = null;
    await tester.pumpWidget(
      ChangeNotifierProvider<PlayerProvider>.value(
        value: player,
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Builder(
              builder: (context) => TextButton(
                onPressed: () async =>
                    closedWith = await Navigator.of(context).push(
                      MaterialPageRoute<WeakAyah>(
                        builder: (_) => Directionality(
                          textDirection: TextDirection.rtl,
                          child: TasmeeQuizScreen(
                            quran: quran,
                            history: history,
                            weak: const [],
                            maker: QuizMaker(quran, Random(3)),
                          ),
                        ),
                      ),
                    ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// The ayah on the screen, read from the line that names its place.
  int shownAyah(WidgetTester tester) => int.parse(
    RegExp(r'الآية (\d+)$').firstMatch(
      tester.widget<Text>(find.textContaining('سورة الملك · ')).data!,
    )![1]!,
  );

  /// The text as shown: a stop sign is joined to its word.
  String onScreen(int ayah) =>
      ayahText(quran, 67, ayah).replaceAll(RegExp(' (?=[\u06d6-\u06dc])'), '');

  testWidgets('choosing the next ayah, and what was missed is kept to review', (
    tester,
  ) async {
    // The smallest iPhone with large text.
    await open(tester, size: const Size(320, 568), textScale: 1.3);
    // Nothing was recited yet: there is no «my memorization» to ask about.
    expect(find.text('حفظي'), findsNothing);
    expect(find.text('سورة الملك'), findsOneWidget);
    await tap(tester, find.text('ما الآية التالية؟'));
    // Ten unless another number is chosen, and never more than there is to ask.
    expect(find.text('5'), findsNothing);
    await tap(tester, find.text('مخصص'));
    final count = find.byKey(const ValueKey('quiz_count_field'));
    await tester.ensureVisible(count);
    await tester.enterText(count, '٩٩٩');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(int.parse(tester.widget<TextField>(count).controller!.text), lessThan(30));
    await tester.enterText(count, '4');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('أكثر'));
    await tap(tester, find.text('ابدأ الاختبار'));
    int? missed;
    for (var i = 0; i < 5; i++) {
      expect(find.text('السؤال ${i + 1} من 5'), findsOneWidget);
      final next = shownAyah(tester) + 1;
      if (i == 2) {
        missed = next;
        // Any answer but the right one.
        final right = onScreen(next);
        final wrong = tester
            .widgetList<Text>(
              find.descendant(
                of: find.byType(InkWell),
                matching: find.byWidgetPredicate(
                  (w) => w is Text && w.maxLines == 2 && w.data != right,
                ),
                skipOffstage: false,
              ),
            )
            .first;
        await tap(tester, find.text(wrong.data!, skipOffstage: false));
        expect(find.text('راجع هذا الموضع'), findsOneWidget);
      } else {
        await tap(tester, find.text(onScreen(next)));
        expect(find.text('أحسنت'), findsOneWidget);
      }
      await tap(tester, find.text(i == 4 ? 'اعرض النتيجة' : 'السؤال التالي'));
    }
    expect(find.text('4/5'), findsOneWidget);
    expect(find.text('بقي موضع واحد يحتاج مراجعة.'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(weakKey), ['67:$missed']);
    await tester.tap(find.text('راجع موضع الخطأ'));
    await tester.pumpAndSettle();
    expect(closedWith, (surah: 67, ayah: missed));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('which surah is asked of a juz, and leaving asks first', (
    tester,
  ) async {
    final session = jsonEncode({
      'date': '2026-12-16T10:00:00',
      'surah': 78,
      'clean': [for (var a = 1; a <= 20; a++) a],
    });
    await open(tester, history: [session]);
    expect(find.text('من 20 آية سمّعتها من قبل.'), findsOneWidget);
    await tap(tester, find.text('سورة'));
    expect(find.text('سورة النبإ'), findsOneWidget);
    await tap(tester, find.text('من أي سورة؟'));
    // The surah itself would be the answer.
    expect(find.text('سورة'), findsNothing);
    await tap(tester, find.text('الجزء 30'));
    // Several ajza can be asked about together.
    await tap(tester, find.text('الجزء 29'));
    await tap(tester, find.text('تم · جزآن'));
    expect(find.text('الجزآن 29، 30'), findsOneWidget);
    await tap(tester, find.text('الجزآن 29، 30'));
    await tap(tester, find.text('تحديد الكل'));
    await tap(tester, find.text('إلغاء الكل'));
    expect(tester.widget<FilledButton>(find.ancestor(of: find.text('اختر جزءًا'),
        matching: find.byType(FilledButton))).onPressed, isNull);
    await tap(tester, find.text('الجزء 29'));
    await tap(tester, find.text('تم · جزء واحد'));
    expect(find.text('الجزء 29'), findsOneWidget);
    await tap(tester, find.text('ابدأ الاختبار'));
    expect(find.text('من أي سورة هذه الآية؟'), findsOneWidget);
    // The place would give the answer away.
    expect(find.textContaining(' · الآية '), findsNothing);
    expect(find.textContaining('سورة '), findsNWidgets(5));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('إنهاء الاختبار؟'), findsOneWidget);
    await tester.tap(find.text('أكمل الاختبار'));
    await tester.pumpAndSettle();
    expect(find.text('السؤال 1 من 10'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنهاء'));
    await tester.pumpAndSettle();
    expect(find.text('ابدأ الاختبار'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reciting what follows is judged, and the microphone let go', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    const methods = MethodChannel('dev.tilawa/methods');
    const events = EventChannel('dev.tilawa/events');
    const audio = MethodChannel('com.ryanheise.audio_session');
    messenger.setMockMethodCallHandler(audio, (_) async => null);
    messenger.setMockStreamHandler(
      events,
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
    final passages = <Map<Object?, Object?>>[];
    messenger.setMockMethodCallHandler(methods, (call) async {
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
          passages.add((call.arguments as Map)['passage'] as Map);
          return {'id': 'q${passages.length}', 'mode': 'memorization'};
        case 'stop':
          return <String>[];
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(methods, null);
      messenger.setMockStreamHandler(events, null);
      messenger.setMockMethodCallHandler(audio, null);
    });
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> send(Map<String, Object?> event) async {
      await messenger.handlePlatformMessage(
        events.name,
        const StandardMethodCodec().encodeSuccessEnvelope({
          'session': 'q${passages.length}',
          'event': jsonEncode(event),
        }),
        (_) {},
      );
      await tester.pump();
    }

    Future<void> reciteAll() {
      final from = passages.last['fromAyah'], to = passages.last['toAyah'];
      final last = {
        'surah': 67,
        'ayah': to,
        'word': quran.wordCount(67, to! as int),
      };
      return send({
        'type': 'position',
        'timeMs': 20,
        'state': 'locked',
        'referenceVersion': 'ref-v3',
        'observed': [
          {
            'word': last,
            'span': {
              'start': {'surah': 67, 'ayah': from, 'word': 1},
              'end': last,
            },
            'confidence': .95,
            'cost': 0,
            'per': 0,
          },
        ],
      });
    }

    await open(tester);
    await tap(tester, find.text('ابدأ الاختبار'));
    final mic = find.byIcon(Icons.mic_rounded);
    Future<void> listen() async {
      await tester.ensureVisible(mic);
      await tester.pump();
      await tester.tap(mic);
      await settle();
      expect(find.textContaining('أسمعك، أكمل'), findsOneWidget);
      expect(player.held, 1);
    }

    // Nothing heard is no mistake: the question stays.
    await listen();
    expect(passages.last['fromAyah'], shownAyah(tester) + 1);
    await tester.tap(find.text('انتهيت'));
    await settle();
    expect(find.text('لم أسمع التلاوة بوضوح. حاول مرة أخرى.'), findsOneWidget);
    expect(player.held, 0);

    // Recited to the end, it stops by itself after a silence, of which the
    // engine tells the sounds too.
    await listen();
    await reciteAll();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      await send({
        'type': 'sounds',
        'start': i * 12,
        'n': 0,
        'frames': '',
      });
    }
    await settle();
    expect(find.text('أحسنت'), findsOneWidget);
    expect(player.held, 0);
    await tap(tester, find.text('السؤال التالي'));

    // Gone on into another surah, it stops at once.
    await listen();
    await reciteAll();
    await send({
      'type': 'place',
      'surah': 68,
      'ayah': 1,
      'word': 1,
      'to': 52,
      'fromMs': 9000,
      'timeMs': 12000,
    });
    await settle();
    expect(find.text('أحسنت'), findsOneWidget);
    expect(player.held, 0);
    await tap(tester, find.text('السؤال التالي'));

    // A certain mistake is to be reviewed, unless the reader says otherwise.
    await listen();
    await reciteAll();
    await send({
      'type': 'checker',
      'id': 'm',
      'timeMs': 30,
      'state': 'confirmed',
      'confidence': .95,
      'errorClass': 'wrong_word',
      'location': {'surah': 67, 'ayah': passages.last['fromAyah'], 'word': 2},
    });
    await tester.tap(find.text('انتهيت'));
    await settle();
    expect(find.text('راجع هذا الموضع'), findsOneWidget);
    await tester.tap(find.text('ما أخطأت'));
    await tester.pump();
    expect(find.text('أحسنت'), findsOneWidget);
    await tap(tester, find.text('السؤال التالي'));

    // A mistake taken out does not make an unfinished answer a right one.
    await listen();
    final cutShort = passages.last['fromAyah']! as int;
    await send({
      'type': 'checker',
      'id': 'early',
      'timeMs': 30,
      'state': 'confirmed',
      'confidence': .95,
      'errorClass': 'wrong_word',
      'location': {'surah': 67, 'ayah': cutShort, 'word': 2},
    });
    await tester.tap(find.text('انتهيت'));
    await settle();
    await tester.tap(find.text('ما أخطأت'));
    await tester.pump();
    expect(find.text('أحسنت'), findsNothing);
    expect(find.text('لم تكتمل، راجعها'), findsOneWidget);
    await tap(tester, find.text('السؤال التالي'));

    // Giving up while the microphone listens lets it go, and shows the ayah.
    await listen();
    final asked = passages.last['fromAyah']! as int;
    await tester.tap(find.textContaining('لا أتذكر'));
    await settle();
    expect(player.held, 0);
    expect(find.text('راجع هذا الموضع'), findsOneWidget);
    await tap(tester, find.text('السؤال التالي'));
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getStringList(weakKey),
      unorderedEquals(['67:$cutShort', '67:$asked']),
    );

    // Leaving the screen while listening lets the microphone go too.
    await listen();
    await tester.pumpWidget(const SizedBox());
    await settle();
    expect(player.held, 0);
  });
}
