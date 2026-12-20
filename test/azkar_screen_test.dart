import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audio_service/audio_service.dart';
import 'package:provider/provider.dart';
import 'package:muath_alsuraihi/core/constants/adhkar_audio.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/core/utils/western_digits.dart';
import 'package:muath_alsuraihi/features/azkar/azkar_screen.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';

import 'app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);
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
      Finder current(int number) => find.text('الذكر $number من 17');
      // Said once, so going on from it records it; no button is needed.
      expect(_circle, findsNothing);
      for (var i = 1; i < 8; i++) {
        expect(current(i), findsOneWidget);
        await _swipe(tester);
        expect(find.text('$i من 17'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      expect(find.text('المس أي مكان للعد'), findsNothing);
      expect(find.textContaining('بِسْمِ اللَّهِ الَّذِي'), findsOneWidget);
      // Going back and forth changes nothing.
      await _swipe(tester, back: true);
      expect(current(7), findsOneWidget);
      await _swipe(tester);
      expect(find.text('7 من 17'), findsOneWidget);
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
      expect(find.text('8 من 17'), findsOneWidget);
      // Swiping past a count records nothing.
      await _swipe(tester);
      expect(current(10), findsOneWidget);
      expect(find.text('8 من 17'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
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
      final set = [...dhikrItems, ...daily, ...sectionQuranAdhkar(lines.join('\n'))].where((item) => item.categories.contains(period)).toList();
      // Every dhikr has a place in the order, and every place has its dhikr.
      expect(orderDailyAdhkar(set, period).map((item) => item.id), dailyDhikrOrder[period]);
    }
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
      (const Size(375, 667), 20.0, 0.0), (const Size(360, 640), 24.0, 0.0),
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
      ('أذكار الصباح', 'الذكر 1 من 17'), ('أذكار المساء', 'الذكر 1 من 22'),
      ('أذكار النوم', 'الذكر 1 من 11'), ('أذكار الاستيقاظ', 'الذكر 1 من 3'),
      ('أذكار بعد الصلاة', 'الذكر 1 من 11'), ('أدعية القرآن', 'الدعاء 1 من 20'),
      ('أدعية السنة', 'الدعاء 1 من 11'),
    ]) {
      await tester.ensureVisible(find.widgetWithText(Card, section));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Card, section));
      await tester.pumpAndSettle();
      if (section == 'أذكار بعد الصلاة') {
        await tester.tap(find.text('الفجر'));
        await tester.pumpAndSettle();
      }
      expect(find.text(first), findsOneWidget, reason: section);
      // Only what is counted can be started again.
      final once = tester.widgetList(_circle).isEmpty;
      expect(find.text('إعادة الذكر'), once ? findsNothing : findsOneWidget, reason: section);
      for (final label in ['المفضلة', 'مشاركة']) {
        expect(find.text(label), findsOneWidget, reason: section);
      }
      expect(find.textContaining(RegExp('[٠-٩]')), findsNothing, reason: section);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('رجوع'));
      await tester.pumpAndSettle();
    }
  });
  testWidgets('the last dhikr is closed by its circle', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true, 'azkar_touch_hint_seen': true});
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const Directionality(textDirection: TextDirection.rtl, child: AzkarScreen(initialCategory: 'المساء', initialDhikr: 'quran:evening:2:285'))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    expect(find.text('الذكر 22 من 22'), findsOneWidget);
    // Neither swiping on nor the pages passed over count.
    await _swipe(tester);
    expect(find.text('0 من 22'), findsOneWidget);
    await tester.tap(find.text('تم'));
    await tester.pumpAndSettle(const Duration(milliseconds: 700));
    expect(find.text('الأذكار اليومية'), findsOneWidget);
    expect(find.text('1 من 22'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('taking the last favourite out leaves a page in place', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true, 'azkar_touch_hint_seen': true, 'azkar_favorites_v1': ['protection', 'protection_evening']});
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const Directionality(textDirection: TextDirection.rtl, child: AzkarScreen(initialCategory: 'المفضلة'))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    await _swipe(tester);
    expect(find.text('الذكر 2 من 2'), findsOneWidget);
    await tester.ensureVisible(find.text('المفضلة').first);
    await tester.tap(find.text('المفضلة').first);
    await tester.pumpAndSettle();
    expect(find.text('الذكر 1 من 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test('Arabic search ignores vowel marks and normalizes hamza', () {
    expect(normalizeDhikrSearch('أَذْكَارُ الإِسْتِيقَاظِ'), 'اذكار الاستيقاظ');
    expect(quranPrayerReferences.length, 20);
    expect(dhikrItems.where((item) => item.categories.contains('الصباح')).length, 17);
    expect(dhikrItems.where((item) => item.categories.contains('المساء')).length, 17);
    expect(dhikrItems.where((item) => item.categories.contains('النوم')).length, 6);
    expect(dhikrItems.where((item) => item.categories.contains('الاستيقاظ')).length, 3);
    expect(dhikrItems.where((item) => item.categories.contains('بعد الصلاة')).length, 7);
    expect(dhikrItems.where((item) => item.categories.contains('أدعية السنة')).length, 11);
    expect(dhikrItems.every((item) => item.source.isNotEmpty && (item.repetitions == null || item.repetitions! > 0)), isTrue);
    expect(dhikrItems.map((item) => item.id).toSet().length, dhikrItems.length);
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
    await tester.ensureVisible(find.text('المفضلة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المفضلة'));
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
        expect(times[i], greaterThan(times[i - 1] + 4000));
      }
      expect(times.last, lessThan(audio.durationSeconds * 1000 - 4000));
    }
    expect(dhikrHeardAt('adhkar_morning', Duration.zero), 'morning_alive');
    expect(dhikrHeardAt('adhkar_morning', const Duration(seconds: 60)), 'morning_kingdom');
    expect(dhikrHeardAt('adhkar_evening', const Duration(hours: 1)), 'quran:evening:2:285');
    expect(dhikrHeardAt('sakinah', Duration.zero), isNull);
  });
  testWidgets('the text follows the recording, and the arrows move it', (tester) async {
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
    expect(find.text('الذكر 2 من 17'), findsOneWidget);
    expect(now, findsOneWidget);
    await hear(60);
    expect(find.text('الذكر 3 من 17'), findsOneWidget);
    // The reader may look at another until the reciter begins the next.
    await _swipe(tester, back: true);
    await hear(70);
    expect(find.text('الذكر 2 من 17'), findsOneWidget);
    expect(now, findsNothing);
    await hear(100);
    expect(find.text('الذكر 4 من 17'), findsOneWidget);
    expect(now, findsOneWidget);
    await tester.tap(find.byTooltip('الذكر التالي'));
    await tester.tap(find.byTooltip('الذكر السابق'));
    final starts = kAdhkarStarts['adhkar_morning']!.values.toList();
    expect(handler.sought.map((time) => time.inMilliseconds), contains(starts[4]));
    await hear(100, playing: false);
    expect(now, findsNothing);
    expect(find.textContaining('قد يختلف'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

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
      (Size(375, 667), 20.0, 0.0), (Size(360, 640), 24.0, 0.0), (Size(360, 640), 24.0, 24.0),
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
    expect(find.text('1 من 17'), findsOneWidget);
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
}

class _Handler extends BaseAudioHandler {
  final sought = <Duration>[];
  @override
  Future<void> seek(Duration position) async => sought.add(position);
}
