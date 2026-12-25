import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/umm_al_qura.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/features/home/data/day_cards.dart';
import 'package:muath_alsuraihi/features/home/presentation/day_card.dart';
import 'package:muath_alsuraihi/features/home/presentation/home_screen.dart';
import 'package:muath_alsuraihi/features/khatma/data/khatma_store.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_books.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_fonts.dart';

class _ListenedPlayer extends PlayerProvider {
  @override
  SurahModel? get lastSurah => SurahModel.fromJson(
      const {'number': 16, 'name': 'النحل', 'duration_seconds': 1980});
  @override
  Duration get lastPosition => const Duration(seconds: 631);
}

const _calendar = HijriCalendar();
DayCardChoice _on(DateTime day, {bool kahf = false}) =>
    dayCardAt(day, kahfTime: kahf, calendar: _calendar);

void main() {
  setUpAll(loadAppFonts);

  test('the verses are the licensed text, and nothing comes twice', () {
    final quran = {
      for (final line in File('assets/data/quran-uthmani.txt').readAsLinesSync())
        if (line.split('|') case [final surah, final ayah, final text]) '$surah|$ayah': text,
    };
    final all = [for (final cards in dayCards.values) ...cards];
    expect(dayCards.keys, [1, 2, 3, 4, 5, 6, 7]);
    expect(all.map((card) => card.text).toSet(), hasLength(84));
    final phrases = [for (final card in all) if (card.phrase.isNotEmpty) card.phrase];
    expect(phrases.toSet(), hasLength(phrases.length));
    for (final cards in dayCards.values) {
      expect(cards, hasLength(12));
    }
    for (final card in all.where((card) => card.isVerse)) {
      // Whole words of the ayah that is named.
      expect(' ${quran['${card.surah}|${card.ayah}']} ', contains(' ${card.text} '));
      expect(card.source, endsWith(' · ${card.ayah}'));
    }
    final books = MushafBooks.decode([
      for (final name in ['tafsir', 'word-meanings'])
        File('assets/data/$name.json.gz').readAsBytesSync(),
    ]);
    for (final card in all.where((card) => card.isVerse)) {
      expect(books.tafsir(card.surah!, card.ayah!), isNotEmpty);
    }
  });

  test('every day has its own text for twelve weeks', () {
    final seen = [
      for (var day = 0; day < 84; day++)
        _on(DateTime(2027, 1, 23 + day), kahf: DateTime(2027, 1, 23 + day).weekday == DateTime.friday).card,
    ];
    expect(seen.toSet(), hasLength(84));
    expect(seen.first, dayCards[DateTime.saturday]!.first);
    expect(_on(DateTime(2027, 1, 22), kahf: true).card, dayCards[DateTime.friday]!.last);
  });

  test('Friday comes with its night and leaves with it', () {
    bool of(DayCardChoice choice, int weekday) => dayCards[weekday]!.contains(choice.card);
    expect(of(_on(DateTime(2027, 1, 28, 17)), DateTime.thursday), isTrue);
    final night = _on(DateTime(2027, 1, 28, 19), kahf: true);
    expect(of(night, DateTime.friday), isTrue);
    expect(_on(DateTime(2027, 1, 29, 12), kahf: true), night);
    final after = _on(DateTime(2027, 1, 29, 19));
    expect(of(after, DateTime.saturday), isTrue);
    // The evening keeps its text, and midnight brings Saturday's own.
    expect(_on(DateTime(2027, 1, 29, 23, 59)), after);
    expect(_on(DateTime(2027, 1, 30)).card, dayCards[DateTime.saturday]![1]);
  });

  test('the card changes at every midnight but that of Friday, and at both maghribs', () {
    DayCardText at(DateTime day, int hour, [int minute = 0]) {
      final moment = DateTime(day.year, day.month, day.day, hour, minute);
      return _on(moment, kahf: moment.weekday == DateTime.thursday && hour >= 18 ||
          moment.weekday == DateTime.friday && hour < 18).card;
    }
    for (var i = 0; i < 400; i++) {
      final day = DateTime(2026, 12, 20 + i), next = DateTime(2026, 12, 21 + i);
      final midnight = at(day, 23, 59) != at(next, 0);
      final maghrib = at(day, 17, 59) != at(day, 18);
      expect(midnight, day.weekday != DateTime.thursday, reason: '$day at midnight');
      expect(maghrib, day.weekday == DateTime.thursday || day.weekday == DateTime.friday,
          reason: '$day at maghrib');
      if (day.weekday == DateTime.friday) {
        expect(at(day, 20).isVerse, isNot(at(next, 9).isVerse), reason: '$day');
      }
    }
  });

  test('no one is called to fast in Ramadan or on the days of Eid', () {
    for (var day = DateTime(2027, 1, 23); day.isBefore(DateTime(2028, 12, 1)); day = DateTime(day.year, day.month, day.day + 1)) {
      final (:year, :month, day: at) = _calendar.dateOf(day)!;
      final choice = _on(day, kahf: day.weekday == DateTime.friday);
      final forbidden = month == 9 || month == 10 && at == 1 || month == 12 && at >= 10 && at <= 13;
      expect(choice.phrase, choice.card.callsToFast && forbidden ? '' : choice.card.phrase,
          reason: '$year/$month/$at');
    }
  });

  Future<void> show(WidgetTester tester, DateTime now, Size size,
      {double bars = 80, bool used = true, double scale = 1, VoidCallback? kahf, ThemeData? theme}) async {
    SharedPreferences.setMockInitialValues({
      'prayer_latitude': 24.7136, 'prayer_longitude': 46.6753, 'prayer_location_label': 'الرياض',
      if (used) 'qcf4_last_page': 558,
    });
    if (used) {
      final plan = await KhatmaStore.load();
      await plan.start(26);
      plan.dispose();
    }
    final prayers = PrayerTimesProvider(clock: () => now);
    await prayers.load();
    final player = used ? _ListenedPlayer() : PlayerProvider();
    addTearDown(prayers.dispose);
    addTearDown(player.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      key: UniqueKey(),
      providers: [
        ChangeNotifierProvider<PlayerProvider>.value(value: player),
        ChangeNotifierProvider.value(value: prayers),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: Directionality(textDirection: TextDirection.rtl, child: child!),
        ),
        home: Scaffold(
          body: HomeScreen(onOpenKahf: kahf ?? () {}),
          bottomNavigationBar: SizedBox(height: bars),
        ),
      ),
    ));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  // The height left between the status bar and the bar of the tabs.
  for (final (width, height, scrolls) in [
    (430.0, 759.0, false), (390.0, 683.0, false), (412.0, 763.0, false),
    (360.0, 672.0, false), (375.0, 567.0, false), (320.0, 468.0, false),
  ]) {
    testWidgets('the day fits a page of $width by $height', (tester) async {
      var whole = 0, words = 0;
      for (var day = 0; day < 84; day++) {
        final now = DateTime(2027, 1, 23 + day, 10);
        await show(tester, now, Size(width, height), bars: 0);
        expect(tester.takeException(), isNull, reason: '$now');
        final choice = _on(now, kahf: now.weekday == DateTime.friday);
        final card = find.byKey(const ValueKey('day-card'));
        final text = find.descendant(of: card, matching:
            find.textContaining(choice.card.text, findRichText: true));
        final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
        if (!scrolls) {
          expect(position.maxScrollExtent, 0, reason: '$now');
          expect(tester.getBottomLeft(card).dy, greaterThan(height - 40), reason: '$now');
        }
        if (text.evaluate().isNotEmpty) { words++; } else { debugPrint('hidden $width $now ${choice.card.text.length} room ${tester.getSize(card).height}'); }
        if (choice.phrase.isEmpty || find.text(choice.phrase, findRichText: true).evaluate().isNotEmpty) whole++;
      }
      debugPrint('page $width $height text $words phrase $whole');
      expect(words, 84);
      await tester.pumpWidget(const SizedBox());
    });
  }

  for (final (scale, theme) in [(1.3, AppTheme.light), (2.0, AppTheme.dark)]) {
    testWidgets('large text $scale shows the whole day', (tester) async {
      for (var day = 0; day < 84; day += 5) {
        final now = DateTime(2027, 1, 23 + day, 10);
        await show(tester, now, const Size(320, 568), scale: scale, theme: theme, used: day.isEven);
        expect(tester.takeException(), isNull, reason: '$now');
        final choice = _on(now, kahf: now.weekday == DateTime.friday);
        expect(find.textContaining(choice.card.text, findRichText: true), findsOneWidget, reason: '$now');
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('a tap opens the explanation of the verse, and Friday opens al-Kahf', (tester) async {
    final books = await tester.runAsync(MushafBooks.load);
    // The first verse of the week of launch, then a Friday.
    final now = [for (var day = 0; day < 7; day++) DateTime(2027, 1, 23 + day, 10)]
        .firstWhere((day) => _on(day).card.isVerse && day.weekday != DateTime.friday);
    final card = _on(now).card;
    await show(tester, now, const Size(390, 844));
    await tester.tap(find.textContaining(card.text, findRichText: true));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(books!.tafsir(card.surah!, card.ayah!)!), findsOneWidget);
    expect(find.text('مشاركة'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    var opened = 0;
    await show(tester, DateTime(2027, 1, 29, 10), const Size(390, 844), kahf: () => opened++);
    await tester.tap(find.textContaining('سورة الكهف'));
    expect(opened, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the card changes at midnight by itself', (tester) async {
    var now = DateTime(2027, 1, 23, 23, 59, 30);
    SharedPreferences.setMockInitialValues({});
    final prayers = PrayerTimesProvider(clock: () => now);
    final player = PlayerProvider();
    addTearDown(prayers.dispose);
    addTearDown(player.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<PlayerProvider>.value(value: player),
        ChangeNotifierProvider.value(value: prayers),
      ],
      child: const MaterialApp(home: Scaffold(body: HomeScreen())),
    ));
    final first = _on(now).card, next = _on(DateTime(2027, 1, 24)).card;
    expect(find.text(first.title), findsOneWidget);
    expect(find.textContaining(first.text, findRichText: true), findsOneWidget);
    now = DateTime(2027, 1, 24, 0, 0, 30);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text(next.title), findsOneWidget);
    expect(find.textContaining(next.text, findRichText: true), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a light runs round the card of the day, and rests with less motion', (tester) async {
    Future<void> show({required bool still}) => tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: Scaffold(body: Center(child: SizedBox(
                width: 340, height: 150, child: DayCard(choice: _on(DateTime(2026, 12, 26)))))),
          ),
        ));
    await show(still: false);
    final light = find.byKey(const ValueKey('day-card-light'));
    expect(tester.getSize(light), tester.getSize(find.byKey(const ValueKey('day-card'))));
    expect(tester.hasRunningAnimations, isTrue);
    // It never comes between the finger and the card.
    expect(tester.widget<IgnorePointer>(
        find.ancestor(of: light, matching: find.byType(IgnorePointer)).first).ignoring, isTrue);
    await tester.pumpWidget(const SizedBox());
    await show(still: true);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
