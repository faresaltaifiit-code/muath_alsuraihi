import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_engine.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_page_view.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_pages.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_screen.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_strip.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_appearance.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/recitations_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tasmee_reader.dart';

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
    _surah(1, 'الفاتحة'),
    _surah(2, 'البقرة'),
    _surah(74, 'المدثر'),
    _surah(75, 'القيامة'),
    _surah(96, 'العلق'),
    _surah(97, 'القدر'),
    _surah(98, 'البينة'),
    _surah(114, 'الناس'),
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
/// The button that ends a session, of either look.
final ending = find.byWidgetPredicate(
  (widget) =>
      widget is Text && widget.data == 'إنهاء' ||
      widget is Tooltip && widget.message == 'إنهاء',
);

void main() {
  setUp(TasmeeEngine.reset);
  setUp(rootBundle.clear);
  setUp(() async {
    TasmeePages.instance.clear();
    for (final page in [1, 2, 577, 597, 598, 599, 604]) {
      expect(await TasmeePages.instance.load(page), isNotNull);
    }
  });

  // The passage of each session of the engine; none where it finds the place.
  late List<Map<Object?, Object?>> passages;
  late List<String> log;
  // What the engine has left to tell once the microphone is closed.
  late List<Map<String, Object?>> lastWords;
  late _Player player;
  late WidgetTester tester;
  const events = EventChannel('dev.tilawa/events');

  Future<void> settle() async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// Without a [surah] it begins with «سمّع من أي آية».
  Future<void> open(
    WidgetTester t, {
    int? surah = 97,
    int first = 1,
    int last = 5,
    RecitalInMushaf? recital,
    Size size = const Size(375, 812),
    bool bell = false,
  }) async {
    tester = t;
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'tasmee_bell': bell,
      'tasmee_last_page': 598,
    });
    passages = [];
    lastWords = [];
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
          passages.add((call.arguments as Map)['passage'] as Map? ?? const {});
          return {
            'id': 's${passages.length}',
            'mode': passages.last.isEmpty ? 'free' : 'memorization',
          };
        case 'stop':
          return [for (final event in lastWords) jsonEncode(event)];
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
          home: recital != null
              ? const Text('المصحف')
              : TasmeeScreen(
                  passage: surah == null
                      ? null
                      : (surah: surah, first: first, last: last),
                ),
        ),
      ),
    );
    await settle();
    if (recital != null) {
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(
              MaterialPageRoute<void>(
                builder: (_) => TasmeeScreen(recital: recital),
              ),
            ),
      );
      await settle();
      return settle();
    }
    await tester.tap(find.text(surah == null ? 'سمّع من أي آية' : 'ابدأ التسميع'));
    await settle();
    // The open Mushaf shows its ayahs until the reader hides them.
    if (surah == null) {
      await tester.tap(find.text('أخفِ الآيات'));
      await settle();
    }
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

  Map<String, Object?> recited(int surah, int ayah, int words) => {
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
  };

  Future<void> recite(int surah, int ayah, int words) =>
      send(recited(surah, ayah, words));

  /// The engine has found the reader at an ayah, and follows them to the end
  /// of its surah.
  Map<String, Object?> place(int surah, int ayah, int to) => {
    'type': 'place',
    'surah': surah,
    'ayah': ayah,
    'word': 1,
    'to': to,
    'fromMs': 1000,
    'timeMs': 3000,
  };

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

  /// The engine tells silence too, but only every eight seconds of it.
  Future<void> silence(int seconds) async {
    for (var i = 1; i <= seconds; i++) {
      await tester.pump(const Duration(seconds: 1));
      if (i >= 10 && i % 8 == 2) await sounds(false);
    }
  }

  Future<List<int>> saved() async {
    final prefs = await SharedPreferences.getInstance();
    return [
      for (final entry in prefs.getStringList('tasmee_sessions_v1') ?? const [])
        (jsonDecode(entry) as Map)['surah'] as int,
    ];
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

  TasmeePageView view([int page = 598]) => tester
      .widgetList<TasmeePageView>(find.byType(TasmeePageView))
      .firstWhere((view) => view.number == page);

  /// Whether a word shows, on the page it is printed on.
  bool shows(int page, int surah, int ayah, int word) => view(page)
      .look(
        TasmeePages.instance
            .ready(page)!
            .rows
            .whereType<TasmeeLineRow>()
            .expand((row) => row.words)
            .firstWhere(
              (w) => w.surah == surah && w.ayah == ayah && w.word == word,
            ),
      )
      .visible;

  Offset number(int surah, int ayah) {
    final page = TasmeePages.instance.ready(598)!;
    final box = tester.getRect(find.byWidget(view()));
    final layout = TasmeePageLayout.of(page, box.size);
    return box.topLeft + layout.markerOf(surah, ayah)!.center;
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
    await tester.tap(ending);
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
    await tester.tap(ending);
    await settle();
    // Nothing recited: again goes back to where the session began.
    await tester.tap(find.text('إعادة التسميع'));
    await settle();
    expect(at(passages.last), (96, 15, 19));
    await tester.tap(ending);
    await settle();
  });

  testWidgets('reading on goes into the next surah by itself', (tester) async {
    await open(tester);
    await qadr();
    // It is there to go on to at once, its words hidden.
    expect(find.text('أكمل سورة البينة'), findsOneWidget);
    expect(view().inRange(98, 1), isTrue);
    expect(shows(598, 98, 1, 1), isFalse);
    // The first words are heard before the surah is known: the session waits.
    for (var i = 0; i < 6; i++) {
      await sounds(true);
      await tester.pump(const Duration(seconds: 4));
    }
    expect(ending, findsOneWidget);
    await send(place(98, 1, 8));
    // Nothing of what comes next blinks away meanwhile.
    expect(find.text('لا أخطاء'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    await recite(98, 1, 5);
    expect(find.text('لا أخطاء'), findsOneWidget);
    expect(shows(598, 98, 1, 5), isTrue);
    expect(shows(598, 97, 5, 5), isTrue);
    await miss('b', 98, 1, 7);
    expect(find.textContaining('خطأ واحد'), findsOneWidget);
    // The microphone was open all the while.
    expect(passages, hasLength(1));
    expect(log.where((m) => m == 'listen'), hasLength(1));
    expect(player.audio, ['begin']);
    // The one before is kept already.
    expect(await saved(), [97]);
    await tester.tap(ending);
    await settle();
    expect(find.text('القدر · البينة'), findsOneWidget);
    expect(await saved(), [98, 97]);
    await tester.tap(find.text('من جديد'));
    await settle();
    expect(at(passages.last), (97, 1, 5));
    await tester.tap(ending);
    await settle();
  });

  // Whether the surah was chosen, or found from the ayah recited.
  for (final found in [false, true]) {
    testWidgets('a surah ${found ? 'found' : 'chosen'} goes on into the next, '
        'however long the reader rests between them', (tester) async {
      await open(tester, surah: found ? null : 74, first: 50, last: 56);
      if (found) await send(place(74, 50, 56));
      await settle();
      for (final (ayah, words) in [
        (50, 3), (51, 3), (52, 9), (53, 5), (54, 3), (55, 3), (56, 11), //
      ]) {
        await recite(74, ayah, words);
      }
      await silence(60);
      expect(find.text('أكمل سورة القيامة'), findsOneWidget);
      expect(ending, findsOneWidget);
      expect(find.text('لا أسمعك'), findsNothing);
      await send(place(75, 1, 40));
      await recite(75, 1, 4);
      await settle();
      // Both stand on the same page of the Mushaf.
      expect(
        find.text(found ? 'سورة القيامة · صفحة ٥٧٧' : 'القيامة ٥٧٧'),
        findsOneWidget,
      );
      expect(shows(577, 74, 56, 11), isTrue);
      expect(shows(577, 75, 1, 4), isTrue);
      expect(shows(577, 75, 2, 1), isFalse);
      expect(passages, hasLength(1));
      await tester.tap(ending);
      await settle();
      expect(find.text('المدثر · القيامة'), findsOneWidget);
      expect(await saved(), [75, 74]);
    });
  }

  testWidgets('a reader who goes on no further ends the session', (
    tester,
  ) async {
    await open(tester);
    await qadr();
    await silence(20);
    await tester.tap(ending);
    await settle();
    expect(find.text('ما شاء الله'), findsOneWidget);
    expect(find.text('القدر'), findsOneWidget);
    expect(view().inRange(98, 1), isFalse);
    expect(await saved(), [97]);
    await tester.tap(find.text('إعادة التسميع'));
    await settle();
    expect(at(passages.last), (97, 1, 5));
    await tester.tap(ending);
    await settle();
  });

  testWidgets('begun from any ayah, only the reader ends the session', (
    tester,
  ) async {
    await open(tester, surah: null);
    await send(place(97, 1, 5));
    await qadr();
    await settle();
    // However long they pause after a surah.
    await silence(90);
    expect(ending, findsOneWidget);
    expect(find.text('أكمل سورة البينة'), findsOneWidget);
    expect(find.text('لا أسمعك'), findsNothing);
    await send(place(98, 1, 8));
    for (final (ayah, words) in [(1, 11), (2, 6), (3, 3), (8, 18)]) {
      await recite(98, ayah, words);
    }
    await settle();
    await silence(30);
    expect(ending, findsOneWidget);
    // Back to one before it, whose page stands before theirs.
    await send(place(96, 1, 19));
    await recite(96, 1, 5);
    await settle();
    expect(find.text('سورة العلق · الآية ١'), findsOneWidget);
    expect(shows(597, 96, 1, 5), isTrue);
    // The pages recited stand in the order of the Mushaf.
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1200);
    await settle();
    expect(shows(598, 97, 5, 5), isTrue);
    await tester.tap(ending);
    await settle();
    expect(find.text('العلق · القدر · البينة'), findsOneWidget);
    expect(await saved(), [96, 98, 97]);
    expect(passages, [isEmpty]);
    // From here on it is the same kind of session.
    await tester.tap(find.text('من جديد'));
    await settle();
    expect(at(passages.last), (97, 1, 5));
    await qadr();
    await silence(30);
    expect(ending, findsOneWidget);
    // One who left it open does not find it so the next day.
    await tester.pump(const Duration(minutes: 10));
    await settle();
    expect(ending, findsNothing);
    expect(await saved(), [97, 96, 98, 97]);
  });

  for (final size in const [Size(375, 812), Size(320, 568), Size(700, 330)]) {
    testWidgets('from the Mushaf it follows on its page, shown or hidden, and '
        'turns to any surah: ${size.width}', (tester) async {
      final recital = RecitalInMushaf(598, MushafAppearance.emerald);
      await open(tester, recital: recital, size: size);
      // It listens at once, on the page the reader was at, with its words.
      expect(passages.single, isEmpty);
      expect(find.byType(AppBar), findsNothing);
      expect(find.text('اقرأ من أي آية'), findsOneWidget);
      expect(shows(598, 97, 5, 5), isTrue);
      await send(place(97, 1, 5));
      await settle();
      await recite(97, 1, 5);
      await settle();
      expect(find.text('سورة القدر · الآية ١'), findsOneWidget);
      expect(find.text('يتابع قراءتك'), findsOneWidget);
      await miss('a', 97, 1, 2);
      expect(find.textContaining('خطأ واحد'), findsOneWidget);
      await tester.tap(find.text('أخفِ الآيات'));
      await settle();
      expect(find.text('تظهر كلما قرأت'), findsOneWidget);
      expect(shows(598, 97, 1, 5), isTrue);
      expect(shows(598, 97, 5, 5), isFalse);
      expect(shows(598, 98, 1, 1), isFalse);
      // Another surah, far from this one.
      await send(place(1, 1, 7));
      await recite(1, 2, 3);
      await settle();
      expect(find.text('سورة الفاتحة · الآية ١'), findsOneWidget);
      expect(shows(1, 1, 2, 3), isTrue);
      expect(shows(1, 1, 7, 1), isFalse);
      expect(recital.page, 1);
      expect(tester.takeException(), isNull, reason: '$size');
      await tester.pump(const Duration(seconds: 5));
      await tester.tap(ending);
      await settle();
      expect(tester.takeException(), isNull);
      expect(find.text('الفاتحة · القدر'), findsOneWidget);
      expect(await saved(), [1, 97]);
    });
  }

  for (final size in const [Size(375, 812), Size(320, 568)]) {
    for (final inMushaf in [false, true]) {
      testWidgets('one who goes to another ayah is told so, and the page waits: '
          '${size.width} ${inMushaf ? 'in the Mushaf' : 'in the session'}', (tester) async {
        final alerts = <String>[];
        const screen = MethodChannel('com.faresaltaifi.muath_alsuraihi/screen');
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(screen, (call) async {
          alerts.add(call.method);
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(screen, null));
        await open(
          tester,
          bell: true,
          size: size,
          recital: inMushaf
              ? RecitalInMushaf(598, MushafAppearance.emerald)
              : null,
        );
        if (inMushaf) {
          await send(place(97, 1, 5));
          await settle();
          await tester.tap(find.text('أخفِ الآيات'));
          await settle();
        }
        // Letters of our own: the engine names what each word sounds like.
        const letters = 'بتجحدرسصطعفقكلمنهوي';
        final words = <(int, int, String)>[];
        for (final (ayah, count) in [(1, 5), (2, 5), (3, 6), (4, 9), (5, 5)]) {
          for (var word = 1; word <= count; word++) {
            final n = words.length;
            words.add((
              ayah,
              word,
              '${letters[n % 19]}a${letters[(n * 7 + 3) % 19]}u${letters[(n * 11 + 5) % 19]}i',
            ));
          }
        }
        final reader = TasmeeReader(words);
        Future<void> say(int ayah) async {
          final said = [for (final w in words) if (w.$1 == ayah) w.$3];
          await send(jsonDecode(reader.say(said)) as Map<String, Object?>);
          await recite(97, ayah, said.length);
          for (var i = 0; i < 4; i++) {
            await send(jsonDecode(reader.silence()) as Map<String, Object?>);
          }
        }

        const note = 'ذهبت إلى آية أخرى، ارجع إلى الآية ٢';
        await say(1);
        expect(find.text(note), findsNothing);
        expect(alerts, isNot(contains('bell')));
        await say(4);
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(note), findsOneWidget);
        expect(alerts.where((m) => m == 'bell'), hasLength(2));
        expect(shows(598, 97, 4, 1), isFalse);
        expect(shows(598, 97, 1, 5), isTrue);
        expect(tester.takeException(), isNull);
        await say(2);
        expect(find.text(note), findsNothing);
        expect(shows(598, 97, 2, 5), isTrue);
        expect(shows(598, 97, 4, 1), isFalse);
        await say(3);
        await say(4);
        expect(shows(598, 97, 4, 9), isTrue);
        expect(alerts.where((m) => m == 'bell'), hasLength(2));
        await tester.pump(const Duration(seconds: 5));
        await tester.tap(ending);
        await settle();
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('ended before a place is found, the reader is in the Mushaf', (
    tester,
  ) async {
    final recital = RecitalInMushaf(598, MushafAppearance.daytime);
    await open(tester, recital: recital);
    expect(find.text('اقرأ من أي آية'), findsOneWidget);
    await tester.tap(ending);
    await settle();
    expect(find.text('المصحف'), findsOneWidget);
    expect(find.byType(TasmeeScreen), findsNothing);
    expect(recital.message, isNull);
    expect(await saved(), isEmpty);
  });

  testWidgets('from the list of surahs one step leads back to the Mushaf', (tester) async {
    await open(tester, recital: RecitalInMushaf(598, MushafAppearance.daytime));
    await send(place(97, 1, 5));
    await settle();
    await recite(97, 1, 5);
    await settle();
    await tester.tap(ending);
    await settle();
    final list = find.text('اختيار سورة');
    if (list.evaluate().isEmpty) {
      await tester.tap(find.byIcon(Icons.expand_more));
      await settle();
    }
    await tester.ensureVisible(list);
    await settle();
    await tester.tap(list);
    await settle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle();
    expect(find.text('المصحف'), findsOneWidget);
    expect(find.byType(TasmeeScreen), findsNothing);
  });

  for (final heard in [false, true]) {
    for (final byList in [true, false]) {
      testWidgets('after a session ${heard ? 'heard' : 'unheard'} back leads to the Mushaf '
          '${byList ? 'by the list' : 'at once'}', (tester) async {
        await open(tester, surah: null);
        Future<void> toList() async {
          final list = find.text('اختيار سورة');
          if (list.evaluate().isEmpty) {
            await tester.tap(find.byIcon(Icons.expand_more));
            await settle();
          }
          await tester.ensureVisible(list);
          await settle();
          await tester.tap(list);
          await settle();
          expect(find.byType(TextField), findsOneWidget);
        }

        Future<void> rests() async {
          expect(tester.takeException(), isNull);
          expect(find.text('سمّع من أي آية'), findsOneWidget);
          expect(find.text('جلساتك'), findsOneWidget);
          expect(find.byType(TasmeePageView), findsWidgets);
        }

        // Of the open Mushaf, and then of a surah chosen in the list.
        if (heard) {
          await send(place(97, 1, 5));
          await settle();
          await recite(97, 1, 5);
          await settle();
        }
        await tester.tap(ending);
        await settle();
        if (heard && byList) await toList();
        if (heard) await tester.binding.handlePopRoute();
        await settle();
        if (find.byType(TextField).evaluate().isNotEmpty) {
          await tester.binding.handlePopRoute();
          await settle();
        }
        await rests();

        await tester.tap(find.text('اختر سورة'));
        await settle();
        await tester.tap(find.text('سورة البقرة'));
        await settle();
        await tester.tap(find.text('ابدأ التسميع'));
        await settle();
        if (heard) {
          await recite(2, 1, 1);
          await settle();
        }
        await tester.tap(ending);
        await settle();
        if (byList) await toList();
        await tester.binding.handlePopRoute();
        await settle();
        if (find.byType(TextField).evaluate().isNotEmpty) {
          await tester.binding.handlePopRoute();
          await settle();
        }
        await rests();
        // It begins again from there.
        await tester.tap(find.text('سمّع من أي آية'));
        await settle();
        expect(find.text('اقرأ من أي آية'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('any surah may follow, however far', (tester) async {
    await open(tester, surah: 1, last: 7);
    for (final (ayah, words) in [(2, 4), (3, 2), (4, 3), (5, 4), (6, 3), (7, 9)]) {
      await recite(1, ayah, words);
    }
    expect(find.text('أكمل سورة البقرة'), findsOneWidget);
    await tester.tap(find.byTooltip('الصفحة التالية'));
    await settle();
    expect(find.text('البقرة ٢'), findsOneWidget);
    await send(place(114, 1, 6));
    await recite(114, 1, 4);
    await settle();
    expect(find.text('الناس ٦٠٤'), findsOneWidget);
    expect(shows(604, 114, 1, 4), isTrue);
    // Al-Fatihah stands beside it, not six hundred pages before it.
    await tester.tap(find.byTooltip('الصفحة السابقة'));
    await settle();
    await tester.tap(find.byTooltip('الصفحة السابقة'));
    await settle();
    expect(find.text('الفاتحة ١'), findsOneWidget);
    expect(find.text('ارجع لموضعك'), findsOneWidget);
    await tester.tap(find.text('ارجع لموضعك'));
    await settle();
    expect(find.text('الناس ٦٠٤'), findsOneWidget);
    // Al-Fatihah again: the newer one counts, and nothing is after An-Nas.
    await send(place(1, 1, 7));
    await recite(1, 2, 4);
    await settle();
    expect(find.text('الفاتحة ١'), findsOneWidget);
    await tester.tap(ending);
    await settle();
    expect(find.text('الفاتحة · الناس'), findsOneWidget);
    expect(await saved(), [1, 114, 1]);
  });

  testWidgets('words told while the microphone closes may be of the next', (
    tester,
  ) async {
    await open(tester);
    await qadr();
    lastWords = [place(98, 1, 8), recited(98, 1, 5)];
    await tester.tap(ending);
    await settle();
    expect(find.text('القدر · البينة'), findsOneWidget);
    expect(await saved(), [98, 97]);
  });

  // What is said before a recitation, or between two, can be in the Quran too.
  for (final found in [false, true]) {
    testWidgets('a place left after a few words is forgotten, where the surah '
        'was ${found ? 'found' : 'chosen'}', (tester) async {
      await open(tester, surah: found ? null : 97);
      if (!found) await qadr();
      await send(place(96, 9, 19));
      await recite(96, 9, 2);
      await settle();
      expect(
        find.text(found ? 'سورة العلق · الآية ٩' : 'وجدنا موضعك: الآية 9'),
        findsOneWidget,
      );
      await send({...place(98, 1, 8), 'instead': true});
      await recite(98, 1, 5);
      await settle();
      expect(
        find.text(found ? 'سورة البينة · الآية ١' : 'وجدنا موضعك: الآية 1'),
        findsOneWidget,
      );
      expect(shows(598, 98, 1, 5), isTrue);
      await tester.tap(ending);
      await settle();
      expect(find.text(found ? 'البينة' : 'القدر · البينة'), findsOneWidget);
      expect(await saved(), [98, if (!found) 97]);
      await tester.tap(find.text('من جديد'));
      await settle();
      expect(at(passages.last), found ? (98, 1, 8) : (97, 1, 5));
      await tester.tap(ending);
      await settle();
    });
  }

  // He may forget the last ayah of a surah on his way to the next one.
  for (final found in [false, true]) {
    testWidgets('an ayah forgotten at the end of a surah '
        '${found ? 'found' : 'chosen'} is told, until he goes back to it', (
      tester,
    ) async {
      await open(tester, surah: found ? null : 97);
      if (found) {
        await send(place(97, 1, 5));
        await settle();
        await tester.pump(const Duration(seconds: 5));
      }
      final words = [
        for (final (ayah, count) in [(1, 5), (2, 5), (3, 6), (4, 9), (5, 5)])
          for (var word = 1; word <= count; word++)
            (
              ayah,
              word,
              '${'بتجحخ'[ayah - 1]}a${'سشصطعفقكل'[word - 1]}i${'مندرزمندر'[word - 1]}',
            ),
      ];
      List<String> of(int ayah) => [
        for (final (at, _, text) in words)
          if (at == ayah) text,
      ];
      Future<void> hear(TasmeeReader reader, List<String> words) async =>
          send(jsonDecode(reader.say(words)) as Map<String, Object?>);

      final reader = TasmeeReader(words);
      for (final (ayah, count) in [(1, 5), (2, 5), (3, 6), (4, 9)]) {
        await recite(97, ayah, count);
        await hear(reader, of(ayah));
      }
      final left = reader.at * 40;
      await hear(reader, ['غuضuظ', 'ثuذuض']);
      expect(find.textContaining('خطأ واحد'), findsNothing);
      await send({...place(98, 1, 8), 'leftMs': left});
      await recite(98, 1, 5);
      await tester.pump(const Duration(seconds: 6));
      await settle();
      expect(find.textContaining('خطأ واحد'), findsOneWidget);
      expect(ending, findsOneWidget);
      expect(await saved(), [97]);

      // He says it after all, and begins the next one anew.
      await send(place(97, 5, 5));
      expect(shows(598, 97, 4, 9), isTrue);
      await hear(TasmeeReader(words.sublist(25)), of(5));
      await recite(97, 5, 5);
      await send(place(98, 1, 8));
      await recite(98, 1, 7);
      await tester.pump(const Duration(seconds: 6));
      await settle();
      expect(find.textContaining('خطأ واحد'), findsNothing);
      await tester.tap(ending);
      await settle();
      expect(find.text('القدر · البينة'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.expand_more));
      await settle();
      expect(find.text('صححتها أثناء التسميع: 1'), findsOneWidget);
      // Al-Qadr is one result, whole.
      final prefs = await SharedPreferences.getInstance();
      final qadr = prefs
          .getStringList('tasmee_sessions_v1')!
          .map((entry) => jsonDecode(entry) as Map)
          .where((session) => session['surah'] == 97)
          .single;
      expect((qadr['first'], qadr['revealed']), (1, 30));
      expect(qadr['errors'], isEmpty);
      expect(qadr['corrected'], hasLength(1));
    });
  }

  // The place is told once, when it is found, and not in the session after.
  for (final found in [false, true]) {
    testWidgets('a place ${found ? 'found' : 'gone on to'} by the last words is '
        'not told in the next session', (tester) async {
      await open(tester, surah: found ? null : 97);
      if (!found) await qadr();
      lastWords = [place(96, 1, 19), recited(96, 1, 5)];
      await tester.tap(ending);
      await settle();
      expect(await saved(), [96, if (!found) 97]);
      lastWords = [];
      await tester.tap(find.text('من جديد'));
      await settle();
      expect(ending, findsOneWidget);
      expect(find.byIcon(Icons.auto_awesome), findsNothing);
      await miss('a', found ? 96 : 97, 1, 2);
      expect(find.textContaining('خطأ واحد'), findsOneWidget);
      await tester.tap(ending);
      await settle();
    });

    testWidgets('leaving keeps the words of a surah just '
        '${found ? 'found' : 'gone on to'}', (tester) async {
      await open(tester, surah: found ? null : 97);
      if (!found) await qadr();
      lastWords = [place(98, 1, 8), recited(98, 1, 5)];
      await tester.pumpWidget(const SizedBox());
      await settle();
      expect(await saved(), [98, if (!found) 97]);
    });
  }

  testWidgets('the word after the last is the first of the next surah', (
    tester,
  ) async {
    await open(tester);
    await qadr();
    await tester.tap(find.text('الكلمة التالية'));
    await settle();
    expect(shows(598, 98, 1, 1), isTrue);
    expect(shows(598, 98, 1, 2), isFalse);
    // Shown, it does not blink before it is heard.
    await send(place(98, 1, 8));
    expect(shows(598, 98, 1, 1), isTrue);
    await recite(98, 1, 5);
    await tester.tap(ending);
    await settle();
    await tester.tap(find.byIcon(Icons.expand_more));
    await settle();
    expect(find.textContaining('الكلمة التالية في الآية 1 من البينة'), findsOneWidget);
  });

  testWidgets('a surah recited again is not taken for its end', (tester) async {
    await open(tester, surah: null);
    await send(place(97, 1, 5));
    await settle();
    await tester.pump(const Duration(seconds: 5));
    await qadr();
    await miss('a', 97, 5, 2);
    expect(find.text('أكمل سورة البينة'), findsOneWidget);
    // Back to its beginning: the next surah waits, and shows nothing.
    await recite(97, 1, 5);
    await settle();
    expect(find.textContaining('أكمل سورة'), findsNothing);
    expect(find.textContaining('خطأ واحد'), findsOneWidget);
    expect(shows(598, 98, 1, 1), isFalse);
    await qadr();
    expect(find.text('أكمل سورة البينة'), findsOneWidget);
    await tester.tap(ending);
    await settle();
  });

  testWidgets('a session left open does not listen for ever', (tester) async {
    await open(tester);
    await recite(97, 2, 4);
    for (var i = 0; i < 9; i++) {
      await sounds(false);
      await tester.pump(const Duration(minutes: 1));
    }
    expect(ending, findsOneWidget);
    // Each word followed begins the time anew.
    await recite(97, 3, 6);
    await tester.pump(const Duration(minutes: 9));
    expect(ending, findsOneWidget);
    await tester.pump(const Duration(minutes: 2));
    await settle();
    expect(ending, findsNothing);
    expect(await saved(), [97]);
  });

  testWidgets('who seeks refuge in Allah first is heard, and no word shows', (
    tester,
  ) async {
    await open(tester);
    await tester.pump(const Duration(seconds: 10));
    await send({'type': 'opening'});
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('لا أسمعك'), findsNothing);
    expect(shows(598, 97, 1, 1), isFalse);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('لا أسمعك'), findsOneWidget);
    await recite(97, 1, 1);
    expect(find.text('لا أسمعك'), findsNothing);
    expect(shows(598, 97, 1, 1), isTrue);
    await tester.tap(ending);
    await settle();
    expect(await saved(), [97]);
  });

  testWidgets('a microphone lost after the last word opens at the next surah', (
    tester,
  ) async {
    await open(tester, surah: null);
    await send(place(97, 1, 5));
    await qadr();
    // Not even silence is told.
    await tester.pump(const Duration(seconds: 13));
    expect(find.text('لا أسمعك'), findsOneWidget);
    await tester.tap(find.text('أعد الاتصال'));
    await settle();
    expect(at(passages.last), (98, 1, 8));
    expect(find.text('اقرأ من الآية ١'), findsOneWidget);
    await recite(98, 1, 5);
    await tester.tap(ending);
    await settle();
    expect(await saved(), [98, 97]);
  });

  testWidgets('places to review end where they do, though the reader goes on', (
    tester,
  ) async {
    await open(tester);
    await qadr();
    await miss('a', 97, 5, 2);
    await send(place(98, 1, 8));
    await recite(98, 1, 5);
    await miss('b', 98, 1, 7);
    await tester.tap(ending);
    await settle();
    await tester.tap(find.byIcon(Icons.expand_more));
    await settle();
    await tester.scrollUntilVisible(find.text('مواضع الخطأ فقط'), 200);
    await tester.tap(find.text('مواضع الخطأ فقط'));
    await settle();
    expect(at(passages.last), (97, 5, 5));
    await recite(97, 5, 5);
    expect(find.textContaining('أكمل سورة'), findsNothing);
    await send(place(98, 1, 8));
    await recite(98, 1, 3);
    await settle();
    expect(find.text('القدر'), findsOneWidget);
    expect(find.textContaining('الموضع التالي: الآية 1'), findsOneWidget);
    expect(await saved(), [97, 98, 97]);
  });

  testWidgets('the last place to review ends by itself in every surah', (
    tester,
  ) async {
    await open(tester);
    await qadr();
    await miss('a', 97, 5, 2);
    await tester.tap(ending);
    await settle();
    await tester.tap(find.byIcon(Icons.expand_more));
    await settle();
    await tester.scrollUntilVisible(find.text('مواضع الخطأ فقط'), 200);
    await tester.tap(find.text('مواضع الخطأ فقط'));
    await settle();
    expect(at(passages.last), (97, 5, 5));
    await recite(97, 5, 5);
    expect(find.textContaining('أكمل سورة'), findsNothing);
    await silence(5);
    await settle();
    expect(ending, findsNothing);
    expect(await saved(), [97, 97]);
    // From the beginning, the surah is recited as before.
    await tester.tap(find.text('إعادة التسميع'));
    await settle();
    expect(at(passages.last), (97, 1, 5));
    await qadr();
    await silence(20);
    expect(ending, findsOneWidget);
    await tester.tap(ending);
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
    expect(ending, findsNothing);
  });
}
