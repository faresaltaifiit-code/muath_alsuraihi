import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audio_service/audio_service.dart';
import 'package:provider/provider.dart';
import 'package:muath_alsuraihi/core/constants/adhkar_audio.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/core/utils/western_digits.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/prayer_sky.dart';
import 'package:muath_alsuraihi/features/azkar/adhkar_listen_card.dart';
import 'package:muath_alsuraihi/features/azkar/azkar_screen.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';

import 'app_fonts.dart';

DateTime _morning() => DateTime(2026, 12, 24, 11, 59);
DateTime _evening() => DateTime(2026, 12, 24, 12);

void main() {
  setUpAll(loadAppFonts);
  // The sky of the overview never rests, so it stands still here.
  setUp(() => TestWidgetsFlutterBinding.instance.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true));
  tearDown(() => TestWidgetsFlutterBinding.instance.platformDispatcher.clearAccessibilityFeaturesTestValue());
  _countsWhatIsHeard();
  for (final brightness in Brightness.values) {
    testWidgets('overview and reader adapt to $brightness', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(theme: brightness == Brightness.light ? AppTheme.light : AppTheme.dark, home: const Directionality(textDirection: TextDirection.rtl, child: AzkarScreen())));
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
      await tester.pumpAndSettle();
      expect(find.text('رفيقك في ذكر الله'), findsOneWidget);
      await tester.tap(find.text('حسنًا'));
      await tester.pumpAndSettle();
      expect(find.text('الأذكار اليومية'), findsOneWidget);
      await tester.tap(find.text('أذكار الصباح').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('اللَّهُمَّ بِكَ أَصْبَحْنَا'), findsOneWidget);
      // The first dhikr opened says once how it is read, also one said once.
      expect(find.text('المس أي مكان للعد'), findsOneWidget);
      await tester.tap(find.text('فهمت'));
      await tester.pumpAndSettle();
      expect((await SharedPreferences.getInstance()).getBool('azkar_touch_hint_seen'), isTrue);
      Finder current(int number) => _card('$number من 17');
      // Said once, so going on from it records it; no button is needed.
      expect(find.descendant(of: _circle, matching: find.text('مرة')), findsOneWidget);
      expect(find.descendant(of: _circle, matching: find.text('واحدة')), findsOneWidget);
      for (var i = 1; i < 8; i++) {
        expect(current(i), findsOneWidget);
        await _swipe(tester);
        expect(_done('$i من 17'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      expect(find.text('المس أي مكان للعد'), findsNothing);
      expect(find.textContaining('بِسْمِ اللَّهِ الَّذِي'), findsOneWidget);
      // Going back and forth changes nothing.
      await _swipe(tester, back: true);
      expect(current(7), findsOneWidget);
      expect(find.descendant(of: _circle, matching: find.text('تم')), findsOneWidget);
      await _swipe(tester);
      expect(_done('7 من 17'), findsOneWidget);
      // Said three times: it moves on only once the count is complete, and a
      // tap too many does not count for the next dhikr.
      // A touch counts on the words, beside them and on the number alike.
      final words = tester.getCenter(find.textContaining('بِسْمِ اللَّهِ الَّذِي'));
      for (final at in [words, Offset(4, words.dy), tester.getCenter(_circle), words]) {
        await tester.tapAt(at);
        await tester.pump();
      }
      expect(current(8), findsOneWidget);
      expect(find.descendant(of: _circle, matching: find.text('3')), findsOneWidget);
      await tester.pumpAndSettle(const Duration(milliseconds: 700));
      expect(current(9), findsOneWidget);
      expect(find.descendant(of: _circle, matching: find.text('0')), findsOneWidget);
      expect(_done('8 من 17'), findsOneWidget);
      // Going on is enough, whatever the number of the dhikr.
      await _swipe(tester);
      expect(current(10), findsOneWidget);
      expect(_done('9 من 17'), findsOneWidget);
      // Reaching the last one completes the section, without a touch.
      for (var i = 10; i < 17; i++) {
        await _swipe(tester);
      }
      expect(current(17), findsOneWidget);
      expect(_done('17 من 17'), findsOneWidget);
      // It may still be counted by whoever wants to.
      expect(find.descendant(of: _circle, matching: find.text('0')), findsOneWidget);
      await tester.tap(_circle);
      await tester.pumpAndSettle();
      expect(find.descendant(of: _circle, matching: find.text('1')), findsOneWidget);
      expect(_done('17 من 17'), findsOneWidget);
      final today = (await SharedPreferences.getInstance()).getStringList('azkar_completed_v1');
      expect(today!.single, endsWith('|الصباح'));
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('every dhikr is written in the size of the page title', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_touch_hint_seen': true});
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    // Two lines, the whole card, and more than the card holds.
    for (final id in ['evening_salawat', 'evening_wellbeing', 'evening_kingdom']) {
      await tester.pumpWidget(MaterialApp(key: ValueKey(id), theme: AppTheme.light, home: Directionality(
        textDirection: TextDirection.rtl, child: AzkarScreen(initialCategory: 'المساء', initialDhikr: id))));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
      await tester.pumpAndSettle();
      final words = dhikrItems.firstWhere((item) => item.id == id).text;
      final text = tester.widget<Text>(find.byWidgetPredicate((widget) =>
        widget is Text && widget.textSpan?.toPlainText().replaceAll('\u00A0', ' ') == words));
      expect(text.style!.fontSize, AppText.page, reason: id);
      expect(tester.takeException(), isNull);
    }
  });
  test('all Quran references exist once in the unmodified licensed asset', () async {
    final lines = await File('assets/data/quran-uthmani.txt').readAsLines();
    final occurrences = <String, int>{};
    for (final line in lines) {
      final parts = line.split('|');
      if (parts.length != 3) continue;
      final key = '${parts[0]}|${parts[1]}';
      if (quranPrayerReferences.containsKey(key)) occurrences[key] = (occurrences[key] ?? 0) + 1;
    }
    expect(occurrences.keys.toSet(), quranPrayerReferences.keys.toSet());
    expect(occurrences.values.every((count) => count == 1), isTrue);
    expect(lines.any((line) => line.contains('License: Creative Commons Attribution 3.0')), isTrue);
    final daily = dailyQuranAdhkar(lines.join('\n'));
    expect(daily.length, 4);
    final kursi = lines.firstWhere((line) => line.startsWith('2|255|')).split('|')[2];
    expect(daily.where((item) => item.id.endsWith(':2:255')).map((item) => item.text), [kursi]);
    // Only the drawing of the stop signs changes: not one letter or space.
    final shown = dhikrDisplaySpan(daily.first, 27).toPlainText();
    expect(shown.replaceAll('\u00A0', ' '), kursi);
    expect('\u00A0'.allMatches(shown).length, 8);
    expect(westernDigits('صحيح مسلم ٢٧٢٣'), 'صحيح مسلم 2723');
    expect(daily.where((item) => !item.id.endsWith(':2:255')).every((item) => item.repetitions == 3 && item.source.contains('٥٠٨٢')), isTrue);
    expect(daily.map((item) => item.id).toSet().length, 4);
    for (final period in dailyDhikrOrder.keys) {
      final set = [...dhikrItems, ...daily, ...sectionQuranAdhkar(lines.join('\n')), ...ruqyahQuranAdhkar(lines.join('\n'))].where((item) => item.categories.contains(period)).toList();
      // Every dhikr has a place in the order, and every place has its dhikr.
      expect(orderDailyAdhkar(set, period).map((item) => item.id), dailyDhikrOrder[period]);
    }
    // The ruqyah holds the verses as they are in the Mushaf file, complete.
    final ruqyah = ruqyahQuranAdhkar(lines.join('\n'));
    expect(ruqyah.length, 10);
    expect(ruqyah.map((item) => item.text.split('\n').length), [1, 6, 4, 6, 6, 4, 5, 6, 7, 2]);
    expect(ruqyah.expand((item) => item.text.split('\n')).every((text) => lines.any((line) => line.split('|').last == text)), isTrue);
    expect(ruqyahQuranAdhkar(lines.where((line) => !line.startsWith('20|67|')).join('\n')).length, 9);
    final sections = sectionQuranAdhkar(lines.join('\n'));
    expect(sections.length, 10);
    expect(sections.map((item) => item.id).toSet().length, 10);
    expect(sections.where((item) => item.id.endsWith('2:255')).every((item) => item.text == kursi), isTrue);
    expect(sections.last.text, lines.where((line) => line.startsWith('2|285|') || line.startsWith('2|286|')).map((line) => line.split('|')[2]).join('\n'));
    // The basmala gets its own line; the letters stay as they are.
    for (final item in sections.where((item) => item.id.contains(':11'))) {
      final drawn = dhikrDisplaySpan(item, 27).toPlainText();
      expect(drawn.split('\n').first.split(' ').length, 4);
      expect(drawn.replaceAll('\n', ' ').replaceAll('\u00A0', ' '), item.text.replaceAll('\n', ' '));
    }
    for (final surah in [112, 113, 114]) {
      final expected = lines.where((line) => line.startsWith('$surah|')).map((line) => line.split('|')[2]).join('\n');
      expect(daily.where((item) => item.id.endsWith(':$surah')).every((item) => item.text == expected), isTrue);
    }
  });
  testWidgets('every section opens in the same page', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true, 'azkar_touch_hint_seen': true});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const Directionality(textDirection: TextDirection.rtl, child: AzkarScreen())));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    // Every section is in sight at once, on the smallest phone sold too.
    final page = find.descendant(of: find.byType(SingleChildScrollView), matching: find.byType(Scrollable)).first;
    addTearDown(tester.view.reset);
    for (final (size, top, bottom) in [
      (const Size(320, 568), 20.0, 0.0), (const Size(375, 667), 20.0, 0.0), (const Size(360, 640), 24.0, 0.0),
      (const Size(360, 780), 24.0, 48.0), (const Size(390, 844), 47.0, 34.0),
    ]) {
      await tester.binding.setSurfaceSize(size);
      final ratio = tester.view.devicePixelRatio;
      tester.view.padding = FakeViewPadding(top: top * ratio, bottom: bottom * ratio);
      tester.view.viewPadding = FakeViewPadding(top: top * ratio, bottom: bottom * ratio);
      await tester.pumpAndSettle();
      expect(tester.state<ScrollableState>(page).position.maxScrollExtent, 0, reason: '$size');
      expect(find.text('آيات السكينة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    tester.view.reset();
    await tester.pumpAndSettle();
    for (final (section, first) in [
      ('أذكار الصباح', '1 من 17'), ('أذكار المساء', '1 من 22'),
      ('أذكار النوم', '1 من 15'), ('أذكار الاستيقاظ', '1 من 3'),
      ('أذكار بعد الصلاة', '1 من 14'), ('أدعية القرآن', '1 من 20'),
      ('أدعية السنة', '1 من 11'),
      ('رقية من القرآن', '1 من 10'), ('رقية من السنة', '1 من 15'),
    ]) {
      await tester.ensureVisible(find.widgetWithText(Card, section));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Card, section));
      await tester.pumpAndSettle();
      expect(_card(first), findsOneWidget, reason: section);
      // The same foot in every section, with a count only where there is one.
      expect(_circle, findsOneWidget, reason: section);
      expect(find.text('من 1'), findsNothing, reason: section);
      expect(find.textContaining('إعادة'), findsOneWidget, reason: section);
      expect(find.text('مشاركة'), findsOneWidget, reason: section);
      expect(find.byTooltip('المفضلة'), findsOneWidget, reason: section);
      expect(find.textContaining(RegExp('[٠-٩]')), findsNothing, reason: section);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('رجوع'));
      await tester.pumpAndSettle();
    }
  });
  test('the prayer is known by the hour', () async {
    DateTime at(int hour, [int minute = 0]) => DateTime(2026, 12, 26, hour, minute);
    final day = PrayerDay(date: at(0), hijriDate: '', times: {
      PrayerName.fajr: at(5, 38), PrayerName.dhuhr: at(12, 24), PrayerName.asr: at(15, 28),
      PrayerName.maghrib: at(17, 49), PrayerName.isha: at(19, 19),
    });
    for (final (now, prayer) in [
      (at(2), PrayerName.isha), (at(5, 37), PrayerName.isha), (at(5, 38), PrayerName.fajr),
      (at(11), PrayerName.fajr), (at(12, 24), PrayerName.dhuhr), (at(16), PrayerName.asr),
      (at(17, 49), PrayerName.maghrib), (at(19, 18), PrayerName.maghrib), (at(23), PrayerName.isha),
    ]) {
      expect(lastPrayerAt(now, day), prayer, reason: '$now');
    }
    // No city yet, or the times of another day.
    for (final other in [null, PrayerDay(date: DateTime(2026, 12, 20), hijriDate: '', times: day.times)]) {
      expect(lastPrayerAt(at(6), other), PrayerName.fajr);
      expect(lastPrayerAt(at(13), other), PrayerName.dhuhr);
      expect(lastPrayerAt(at(18, 30), other), PrayerName.maghrib);
      expect(lastPrayerAt(at(22), other), PrayerName.isha);
    }
  });
  testWidgets('the three surahs are counted three times after fajr and maghrib', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final (hour, times, words, audio) in [
      (6, 3, 'ثلاث مرات بعد الفجر والمغرب', kPrayerThriceAdhkarAudio),
      (13, 1, 'مرة واحدة، وثلاث بعد الفجر والمغرب', kPrayerAdhkarAudio),
      (18, 3, 'ثلاث مرات بعد الفجر والمغرب', kPrayerThriceAdhkarAudio),
      (21, 1, 'مرة واحدة، وثلاث بعد الفجر والمغرب', kPrayerAdhkarAudio),
    ]) {
      SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true, 'azkar_touch_hint_seen': true});
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), theme: AppTheme.light, home: Directionality(textDirection: TextDirection.rtl,
        child: AzkarScreen(initialCategory: 'بعد الصلاة', initialDhikr: 'quran:prayer:112', clock: () => DateTime(2026, 12, 26, hour)))));
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
      await tester.pumpAndSettle();
      // It opens at once, and the page has one name after every prayer.
      expect(find.text('أذكار بعد الصلاة'), findsOneWidget);
      expect(_card('11 من 14'), findsOneWidget);
      expect(find.text(words), findsOneWidget, reason: '$hour');
      expect(tester.widget<DhikrBar>(find.byType(DhikrBar)).audio, audio);
      for (var read = 1; read <= times; read++) {
        await tester.tap(find.text(words));
        await tester.pump(const Duration(milliseconds: 100));
        if (read < times) expect(_card('11 من 14'), findsOneWidget);
      }
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(_card('12 من 14'), findsOneWidget, reason: '$hour');
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('the card shows the morning until noon, then the evening', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final (clock, count) in const [(_morning, 17), (_evening, 22)]) {
      SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true, 'azkar_touch_hint_seen': true});
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), theme: AppTheme.light, home: Directionality(textDirection: TextDirection.rtl, child: AzkarScreen(clock: clock))));
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
      await tester.pumpAndSettle();
      expect(find.textContaining(' 0 من $count'), findsOneWidget);
    }
  });
  testWidgets('the overview fits one page under its sky, on every phone', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true, 'azkar_touch_hint_seen': true});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in const [Size(320, 568), Size(360, 640), Size(375, 667), Size(390, 844), Size(430, 932)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), theme: AppTheme.light, home: const Directionality(textDirection: TextDirection.rtl, child: AzkarScreen(clock: _morning))));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await tester.pumpAndSettle();
      expect(find.byType(PrayerSkyView), findsOneWidget);
      expect(find.text('زادك اليومي'), findsOneWidget);
      expect(find.text('أكملت 0 من 17'), findsOneWidget);
      expect(find.text('آيات وأدعية'), findsOneWidget);
      expect(tester.getBottomLeft(find.text('رقية من السنة')).dy, lessThan(size.height), reason: '$size');
      expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.maxScrollExtent, 0, reason: '$size');
      expect(tester.takeException(), isNull, reason: '$size');
    }
    await tester.tap(find.text('ابدأ'));
    await tester.pumpAndSettle();
    expect(find.byType(PrayerSkyView), findsNothing);
    expect(_card('1 من 17'), findsOneWidget);
  });
  testWidgets('at noon the head goes over to the evening by itself', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true, 'azkar_touch_hint_seen': true});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var now = _morning();
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: Directionality(textDirection: TextDirection.rtl, child: AzkarScreen(clock: () => now))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
    await tester.pumpAndSettle();
    expect(find.text('أكملت 0 من 17'), findsOneWidget);
    now = _evening();
    await tester.pump(const Duration(seconds: 15));
    expect(find.text('أكملت 0 من 22'), findsOneWidget);
    // The search opens over the sky and gives it back.
    await tester.tap(find.byTooltip('بحث'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(PrayerSkyView), findsNothing);
    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    expect(find.byType(PrayerSkyView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('the last dhikr closes the page', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true, 'azkar_touch_hint_seen': true});
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const Directionality(textDirection: TextDirection.rtl, child: AzkarScreen(initialCategory: 'المساء', initialDhikr: 'quran:evening:2:285', clock: _evening))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    expect(_card('22 من 22'), findsOneWidget);
    // Opened at the end, the pages before it are not read.
    await _swipe(tester);
    expect(_done('0 من 22'), findsOneWidget);
    expect(find.text('تم'), findsNothing);
    await tester.tap(_circle);
    await tester.pumpAndSettle(const Duration(milliseconds: 700));
    expect(find.text('الأذكار اليومية'), findsOneWidget);
    expect(find.textContaining(' 1 من 22'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('the ruqyah turns between the Quran and the Sunnah', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true, 'azkar_touch_hint_seen': true});
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final size in const [Size(320, 568), Size(390, 844), Size(800, 1100)]) {
      await tester.binding.setSurfaceSize(size);
      final player = PlayerProvider.forTesting(handler: _Handler(), surah: kRuqyahQuranAudio, position: Duration.zero);
      await tester.pumpWidget(ChangeNotifierProvider<PlayerProvider>.value(key: UniqueKey(), value: player,
        child: MaterialApp(theme: AppTheme.light,
          builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.8)), child: child!),
          home: const Directionality(textDirection: TextDirection.rtl, child: AzkarScreen(initialCategory: 'الرقية من القرآن')))));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
      await tester.pumpAndSettle();
      expect(find.text('الرقية الشرعية'), findsOneWidget);
      expect(_card('1 من 10'), findsOneWidget);
      expect(find.text('إعادة الرقية'), findsOneWidget);
      await tester.tap(find.text('من السنة'));
      await tester.pumpAndSettle();
      expect(_card('1 من 15'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$size');
      await tester.pumpWidget(const SizedBox());
      player.dispose();
    }
  });
  testWidgets('two quick swipes are not turned back by the reciter', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true, 'azkar_touch_hint_seen': true});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final handler = _SlowHandler();
    final player = PlayerProvider.forTesting(handler: handler, surah: kMorningAdhkarAudio, position: Duration.zero, listen: true);
    addTearDown(player.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<PlayerProvider>.value(value: player,
      child: MaterialApp(theme: AppTheme.light, home: const Directionality(textDirection: TextDirection.rtl, child: AzkarScreen(initialCategory: 'الصباح')))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    handler.playbackState.add(PlaybackState(playing: true, updatePosition: const Duration(seconds: 2), processingState: AudioProcessingState.ready));
    await tester.pumpAndSettle();
    await _swipe(tester);
    await _swipe(tester);
    expect(handler.waiting.length, 2);
    handler.waiting[0].complete();
    await tester.pumpAndSettle();
    expect(_card('3 من 17'), findsOneWidget);
    handler.waiting[1].complete();
    await tester.pumpAndSettle();
    expect(_card('3 من 17'), findsOneWidget);
    expect(find.text('يُقرأ الآن'), findsOneWidget);
    handler.playbackState.add(PlaybackState(playing: false, updatePosition: const Duration(seconds: 53), processingState: AudioProcessingState.ready));
    await tester.pumpAndSettle();
  });
  testWidgets('taking the last favourite out leaves a page in place', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true, 'azkar_touch_hint_seen': true, 'azkar_favorites_v1': ['protection', 'protection_evening']});
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const Directionality(textDirection: TextDirection.rtl, child: AzkarScreen(initialCategory: 'المفضلة'))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    await _swipe(tester);
    expect(_card('2 من 2'), findsOneWidget);
    await tester.tap(find.byTooltip('المفضلة'));
    await tester.pumpAndSettle();
    expect(_card('1 من 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test('Arabic search ignores vowel marks and normalizes hamza', () {
    expect(normalizeDhikrSearch('أَذْكَارُ الإِسْتِيقَاظِ'), 'اذكار الاستيقاظ');
    expect(quranPrayerReferences.length, 20);
    expect(dhikrItems.where((item) => item.categories.contains('الصباح')).length, 17);
    expect(dhikrItems.where((item) => item.categories.contains('المساء')).length, 17);
    expect(dhikrItems.where((item) => item.categories.contains('النوم')).length, 10);
    expect(dhikrItems.where((item) => item.categories.contains('الاستيقاظ')).length, 3);
    expect(dhikrItems.where((item) => item.categories.contains('بعد الصلاة')).length, 10);
    expect(dhikrItems.where((item) => item.categories.contains('أدعية السنة')).length, 11);
    expect(dhikrItems.every((item) => item.source.isNotEmpty && (item.repetitions == null || item.repetitions! > 0)), isTrue);
    expect(dhikrItems.map((item) => item.id).toSet().length, dhikrItems.length);
    // The book is named under a dhikr, without a number.
    final shown = dhikrItems.map(dhikrSourceName).toSet();
    expect(shown.where((name) => name.contains(RegExp(r'[0-9٠-٩/–:]')) || name.trim() != name || name.contains('  ') || name.isEmpty), isEmpty);
    expect(shown, containsAll(['سنن أبي داود', 'سنن أبي داود · سنن الترمذي', 'الطبراني · صحيح الترغيب والترهيب', 'صحيح البخاري']));
    expect(dhikrSourceName(const Dhikr('', '', 'البقرة: ٢٠١', [])), 'البقرة');
    expect(dhikrSourceName(const Dhikr('', '', 'الأعراف ١١٧–١٢٢', [])), 'الأعراف');
    expect(dhikrSourceName(const Dhikr('', '', 'آخر آيتين من سورة البقرة ٢٨٥ و٢٨٦ · صحيح البخاري ٥٠٠٩', [])), 'آخر آيتين من سورة البقرة · صحيح البخاري');
  });
  testWidgets('saves favorites and counts and searches offline', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true, 'azkar_touch_hint_seen': true});
    Future<void> open() async {
      await tester.pumpWidget(const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: AzkarScreen())));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pumpAndSettle();
    }
    await open();
    await tester.tap(find.text('أذكار الصباح').last);
    await tester.pumpAndSettle();
    // The eighth is the first that is read three times.
    for (var i = 0; i < 7; i++) {
      await _swipe(tester);
    }
    await tester.tap(_circle);
    await tester.pumpAndSettle();
    final one = find.descendant(of: _circle, matching: find.text('1'));
    expect(one, findsOneWidget);
    await tester.tap(find.byTooltip('المفضلة'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await open();
    await tester.tap(find.text('أذكار الصباح').last);
    await tester.pumpAndSettle();
    expect(one, findsOneWidget);
    expect(find.byIcon(Icons.favorite), findsOneWidget);
    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    // A short screen keeps its search behind an icon.
    await tester.tap(find.byTooltip('بحث'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'الهدى');
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((widget) => widget is Text && normalizeDhikrSearch(widget.data ?? '').contains('الهدي والتقي')), findsOneWidget);
    expect(find.textContaining('بسم الله الذي'), findsNothing);
  });
  test('each recording begins every dhikr after the one before it', () {
    for (final audio in kAdhkarAudio) {
      final times = kAdhkarStarts[audio.id]!.values.toList();
      expect(times.first, 0);
      for (var i = 1; i < times.length; i++) {
        expect(times[i], greaterThan(times[i - 1] + 2800));
      }
      expect(times.last, lessThan(audio.durationSeconds * 1000 - 4000));
    }
    expect(dhikrHeardAt('adhkar_morning', Duration.zero), 'morning_alive');
    expect(dhikrHeardAt('adhkar_morning', const Duration(seconds: 60)), 'morning_kingdom');
    expect(dhikrHeardAt('adhkar_evening', const Duration(hours: 1)), 'quran:evening:2:285');
    expect(dhikrHeardAt('adhkar_sleep', Duration(milliseconds: kAdhkarStarts['adhkar_sleep']!['sleep_punishment']! + 2000)), 'sleep_punishment');
    expect(dailyDhikrOrder['النوم'], kAdhkarStarts['adhkar_sleep']!.keys);
    expect(dailyDhikrOrder['النوم']!.length, 15);
    expect(dhikrHeardAt('adhkar_prayer', const Duration(seconds: 45)), 'prayer_favor');
    expect(dhikrHeardAt('ruqyah_quran', const Duration(seconds: 410)), 'quran:ruqyah:1');
    expect(dhikrHeardAt('ruqyah_sunnah', const Duration(seconds: 130)), 'ruqyah_throne');
    // The recording after the prayer keeps the order of the page.
    final prayer = dailyDhikrOrder['بعد الصلاة']!;
    expect(prayer, kAdhkarStarts['adhkar_prayer']!.keys);
    expect(prayer, kAdhkarStarts['adhkar_prayer_thrice']!.keys);
    expect(prayer.length, 14);
    expect(dhikrHeardAt('sakinah', Duration.zero), isNull);
  });
  testWidgets('the text follows the recording, and a swipe moves it', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true, 'azkar_touch_hint_seen': true});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final handler = _Handler();
    final player = PlayerProvider.forTesting(handler: handler, surah: kMorningAdhkarAudio, position: Duration.zero, listen: true);
    addTearDown(player.dispose);
    Future<void> hear(int seconds, {bool playing = true}) async {
      handler.playbackState.add(PlaybackState(playing: playing, updatePosition: Duration(seconds: seconds), processingState: AudioProcessingState.ready));
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(ChangeNotifierProvider<PlayerProvider>.value(value: player,
      child: MaterialApp(theme: AppTheme.light, home: const Directionality(textDirection: TextDirection.rtl, child: AzkarScreen(initialCategory: 'الصباح')))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    final now = find.text('يُقرأ الآن');
    expect(now, findsNothing);
    await hear(20);
    expect(_card('2 من 17'), findsOneWidget);
    expect(now, findsOneWidget);
    await hear(60);
    expect(_card('3 من 17'), findsOneWidget);
    // Turning the page by itself never moves the recording.
    expect(handler.sought, isEmpty);
    // A swipe takes the reciter along with the reader.
    final starts = kAdhkarStarts['adhkar_morning']!.values.toList();
    await _swipe(tester, back: true);
    expect(handler.sought.single.inMilliseconds, starts[1]);
    expect(_card('2 من 17'), findsOneWidget);
    expect(now, findsOneWidget);
    await hear(100);
    expect(_card('4 من 17'), findsOneWidget);
    expect(now, findsOneWidget);
    await tester.tap(find.byTooltip('تقديم 10 ثوانٍ'));
    expect(handler.sought.last, const Duration(seconds: 110));
    await tester.tap(find.byTooltip('رجوع 10 ثوانٍ'));
    await tester.pumpAndSettle();
    // The bar keeps its size, playing or not.
    final bar = tester.getRect(find.byType(DhikrBar));
    await hear(100, playing: false);
    expect(now, findsNothing);
    expect(tester.getRect(find.byType(DhikrBar)), bar);
    // Read on in silence, and he goes on from the dhikr on the screen.
    await _swipe(tester);
    final silent = handler.sought.length;
    await _swipe(tester);
    expect(handler.sought.length, silent);
    expect(_card('6 من 17'), findsOneWidget);
    await tester.tap(find.byTooltip('استمع إلى أذكار الصباح بصوت د. راشد الحليبة'));
    await tester.pumpAndSettle();
    expect(handler.sought.last.inMilliseconds, starts[5]);
    // Stopping saves the place, so no timer is left behind.
    await hear(110);
    await hear(110, playing: false);
    expect(find.textContaining('قد يختلف'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

/// The card in its place, «1 من 17», and how many are read above it.
Finder _card(String text) => find.byKey(ValueKey('azkar_card_${text.replaceFirst(' من ', '_')}'));
Finder _done(String text) => find.byWidgetPredicate((widget) => widget is Text && widget.key == const ValueKey('azkar_done') && widget.data == text);

final _circle = find.byWidgetPredicate((widget) => '${widget.key}'.contains('azkar_read_'));

/// The next dhikr comes from the left, as a page does in Arabic.
Future<void> _swipe(WidgetTester tester, {bool back = false}) async {
  await tester.fling(find.byType(PageView), Offset(back ? -250 : 250, 0), 900);
  await tester.pumpAndSettle();
}

/// What the reciter reads is counted, each time he reads it.
void _countsWhatIsHeard() {
  testWidgets('one page holds everything while Sakinah plays', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true});
    addTearDown(tester.view.reset);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final player = PlayerProvider.forTesting(handler: _Handler(), surah: kSakinahAudio, position: const Duration(seconds: 20));
    addTearDown(player.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<PlayerProvider>.value(value: player,
      child: MaterialApp(theme: AppTheme.light, home: const Directionality(textDirection: TextDirection.rtl, child: AzkarScreen()))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    final page = find.descendant(of: find.byType(SingleChildScrollView), matching: find.byType(Scrollable)).first;
    for (final (size, top, bottom) in const [
      (Size(320, 568), 20.0, 0.0), (Size(375, 667), 20.0, 0.0), (Size(360, 640), 24.0, 0.0), (Size(360, 640), 24.0, 24.0),
      (Size(360, 720), 24.0, 24.0), (Size(360, 740), 24.0, 24.0), (Size(360, 780), 24.0, 48.0),
      (Size(375, 812), 47.0, 34.0), (Size(390, 844), 47.0, 34.0), (Size(393, 852), 59.0, 34.0),
    ]) {
      await tester.binding.setSurfaceSize(size);
      final ratio = tester.view.devicePixelRatio;
      tester.view.padding = tester.view.viewPadding = FakeViewPadding(top: top * ratio, bottom: bottom * ratio);
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsOneWidget);
      expect(tester.state<ScrollableState>(page).position.maxScrollExtent, 0, reason: '$size $bottom');
      expect(tester.takeException(), isNull);
    }
  });
  test('every reading ends inside its own dhikr', () {
    for (final audio in kAdhkarAudio) {
      final readings = adhkarReadings(audio);
      for (var i = 1; i < readings.length; i++) {
        expect(readings[i].end, greaterThan(readings[i - 1].end), reason: '$i');
      }
      for (final (:id, nth: _, :end) in readings) {
        expect(dhikrHeardAt(audio.id, Duration(milliseconds: end)), id);
      }
      expect(readings.map((reading) => reading.id).toSet(), kAdhkarStarts[audio.id]!.keys.toSet());
      for (final (:id, :nth, end: _) in readings) {
        final item = dhikrItems.where((item) => item.id == id).firstOrNull;
        if (item != null) expect(nth, lessThanOrEqualTo(item.repetitions ?? 1), reason: id);
      }
    }
  });
  testWidgets('a repeated dhikr is counted with the reciter', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true, 'azkar_touch_hint_seen': true});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final handler = _Handler();
    final player = PlayerProvider.forTesting(handler: handler, surah: kMorningAdhkarAudio, position: Duration.zero, listen: true);
    addTearDown(player.dispose);
    Future<void> hear(int ms) async {
      handler.playbackState.add(PlaybackState(playing: true, updatePosition: Duration(milliseconds: ms), processingState: AudioProcessingState.ready));
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(ChangeNotifierProvider<PlayerProvider>.value(value: player,
      child: MaterialApp(theme: AppTheme.light, home: const Directionality(textDirection: TextDirection.rtl, child: AzkarScreen(initialCategory: 'الصباح')))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    Finder count(int number) => find.descendant(of: _circle, matching: find.text('$number'));
    await hear(197000);
    expect(count(0), findsOneWidget);
    await hear(198000);
    expect(count(1), findsOneWidget);
    // Touching along with the reciter does not count his reading twice.
    await tester.tap(_circle);
    await tester.pumpAndSettle();
    await hear(208500);
    await hear(209500);
    expect(count(2), findsOneWidget);
    // Moving along the recording counts nothing.
    await hear(221000);
    expect(count(2), findsOneWidget);
    await hear(220000);
    await hear(221000);
    expect(count(3), findsOneWidget);
    expect(_done('1 من 17'), findsOneWidget);
    // Starting it again takes the reciter back to the start of this dhikr.
    final id = '${tester.widget(_circle).key}'.split('azkar_read_').last.split("'").first;
    await tester.ensureVisible(find.text('إعادة الذكر'));
    await tester.tap(find.text('إعادة الذكر'));
    await tester.pumpAndSettle();
    expect(count(0), findsOneWidget);
    expect(handler.sought.last.inMilliseconds, kAdhkarStarts['adhkar_morning']![id]);
    // Stopping saves the place, so no timer is left behind.
    handler.playbackState.add(PlaybackState(playing: false, updatePosition: const Duration(milliseconds: 221000), processingState: AudioProcessingState.ready));
    await tester.pumpAndSettle();
    // With him silent it only clears the count.
    final moves = handler.sought.length;
    await tester.tap(find.text('إعادة الذكر'));
    await tester.pumpAndSettle();
    expect(handler.sought.length, moves);
    expect(tester.takeException(), isNull);
  });
  test('the reciter says every dhikr as often as its number', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final all = await loadAllAdhkar();
    for (final audio in kAdhkarAudio) {
      final readings = adhkarReadings(audio);
      for (final item in all.where((item) => kAdhkarStarts[audio.id]!.containsKey(item.id))) {
        final times = audio.id == 'adhkar_prayer_thrice' && item.id.startsWith('quran:prayer:11') ? 3 : item.repetitions ?? 1;
        expect(readings.where((reading) => reading.id == item.id).length, times, reason: item.id);
      }
      expect(readings.last.end, lessThan(audio.durationSeconds * 1000));
      expect(File(audio.audioPath).lengthSync(), audio.fileSizeBytes);
    }
  });
  testWidgets('the reciter says what is counted to its number, and goes on', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true, 'azkar_touch_hint_seen': true});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final handler = _Handler();
    final player = PlayerProvider.forTesting(handler: handler, surah: kSleepAdhkarAudio, position: Duration.zero, listen: true);
    addTearDown(player.dispose);
    Future<void> hear(int ms, {bool playing = true}) async {
      handler.playbackState.add(PlaybackState(playing: playing, updatePosition: Duration(milliseconds: ms), processingState: AudioProcessingState.ready));
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(ChangeNotifierProvider<PlayerProvider>.value(value: player,
      child: MaterialApp(theme: AppTheme.light, home: const Directionality(textDirection: TextDirection.rtl, child: AzkarScreen(initialCategory: 'النوم')))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    final starts = kAdhkarStarts['adhkar_sleep']!;
    List<int> ends(String id) => [for (final reading in adhkarReadings(kSleepAdhkarAudio)) if (reading.id == id) reading.end];
    Finder count(int number) => find.descendant(of: _circle, matching: find.text('$number'));
    // Thirty-three times, each one counted, and he never stops.
    for (final (i, end) in ends('sleep_tasbih').indexed) {
      await hear(end - 100);
      expect(_card('7 من 15'), findsOneWidget);
      await hear(end + 100);
      expect(count(i + 1), findsOneWidget);
    }
    await hear(starts['sleep_hamd']!);
    expect(_card('8 من 15'), findsOneWidget);
    expect(_done('1 من 15'), findsOneWidget);
    // Joined on the way, he still ends it.
    final hamd = ends('sleep_hamd');
    await hear(hamd[30] - 100);
    await hear(hamd[30] + 100);
    await hear(hamd.last - 100);
    await hear(hamd.last + 100);
    expect(_done('2 من 15'), findsOneWidget);
    // Whoever counts faster than he does takes him along to the next one.
    await hear(starts['sleep_takbir']!);
    expect(_card('9 من 15'), findsOneWidget);
    final moves = handler.sought.length;
    for (var said = 1; said <= 34; said++) {
      await tester.tap(_circle);
      await tester.pumpAndSettle(const Duration(milliseconds: 700));
    }
    expect(_card('10 من 15'), findsOneWidget);
    expect(handler.sought.length, moves + 1);
    expect(handler.sought.last.inMilliseconds, starts['sleep']);
    expect(handler.pauses, 0);
    await hear(starts['sleep']!, playing: false);
    expect(tester.takeException(), isNull);
  });
}

class _Handler extends BaseAudioHandler {
  final sought = <Duration>[];
  int plays = 0, pauses = 0;
  @override
  Future<void> play() async => plays++;
  @override
  Future<void> pause() async => pauses++;
  @override
  Future<void> seek(Duration position) async => sought.add(position);
}

/// Reaches a place only when the test says so.
class _SlowHandler extends BaseAudioHandler {
  final waiting = <Completer<void>>[];
  @override
  Future<void> seek(Duration position) => (waiting..add(Completer())).last.future;
}
