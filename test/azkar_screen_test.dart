import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/core/utils/western_digits.dart';
import 'package:muath_alsuraihi/features/azkar/azkar_screen.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';

void main() {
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
      expect(find.textContaining('آية الكرسي'), findsOneWidget);
      final read = find.byKey(const ValueKey('azkar_read'));
      Finder current(int number) => find.text('الذكر $number من 23');
      Future<void> finish(int number) async {
        expect(current(number), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
        while (current(number).evaluate().isNotEmpty) {
          await tester.tap(read);
          await tester.pumpAndSettle(const Duration(milliseconds: 700));
        }
        expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels, 0);
        expect(find.text('$number من 23'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      // Ayat al-Kursi is said once, so one tap records it and opens the next
      // from its beginning. The three surahs follow it, then the kingdom.
      await finish(1);
      expect(find.textContaining('سورة الإخلاص'), findsOneWidget);
      // Said three times: it moves on only once the count is complete, and a
      // tap too many does not count for the next dhikr.
      for (var i = 0; i < 4; i++) {
        await tester.tap(read);
        await tester.pump();
      }
      expect(current(2), findsOneWidget);
      expect(find.text('3 / 3'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(milliseconds: 700));
      expect(current(3), findsOneWidget);
      expect(find.text('0 / 3'), findsOneWidget);
      expect(find.text('2 من 23'), findsOneWidget);
      // Skipping a count records nothing.
      await tester.tap(find.byTooltip('التالي دون إكمال العد'));
      await tester.pumpAndSettle();
      expect(current(4), findsOneWidget);
      expect(find.text('2 من 23'), findsOneWidget);
      await tester.tap(find.text('السابق'));
      await tester.pumpAndSettle();
      for (var i = 3; i < 8; i++) {
        await finish(i);
      }
      // The fifth to the seventh, in the order the owner chose.
      expect(dailyDhikrOrder['الصباح']!.sublist(4, 7), ['morning_kingdom', 'morning_alive', 'morning_master_forgiveness']);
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
    expect(daily.length, 8);
    final kursi = lines.firstWhere((line) => line.startsWith('2|255|')).split('|')[2];
    expect(daily.where((item) => item.id.endsWith(':2:255')).map((item) => item.text), [kursi, kursi]);
    // Only the drawing of the stop signs changes: not one letter or space.
    final shown = dhikrDisplaySpan(daily.first, 27).toPlainText();
    expect(shown.replaceAll('\u00A0', ' '), kursi);
    expect('\u00A0'.allMatches(shown).length, 8);
    expect(westernDigits('صحيح مسلم ٢٧٢٣'), 'صحيح مسلم 2723');
    expect(daily.where((item) => !item.id.endsWith(':2:255')).every((item) => item.repetitions == 3 && item.source.contains('٥٠٨٢')), isTrue);
    expect(daily.map((item) => item.id).toSet().length, 8);
    for (final period in dailyDhikrOrder.keys) {
      final set = [...dhikrItems, ...daily, ...sectionQuranAdhkar(lines.join('\n'))].where((item) => item.categories.contains(period)).toList();
      // Every dhikr has a place in the order, and every place has its dhikr.
      expect(orderDailyAdhkar(set, period).map((item) => item.id), dailyDhikrOrder[period]);
    }
    final sections = sectionQuranAdhkar(lines.join('\n'));
    expect(sections.length, 9);
    expect(sections.map((item) => item.id).toSet().length, 9);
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
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const Directionality(textDirection: TextDirection.rtl, child: AzkarScreen())));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    for (final (section, first) in [
      ('أذكار الصباح', 'الذكر 1 من 23'), ('أذكار المساء', 'الذكر 1 من 23'),
      ('أذكار النوم', 'الذكر 1 من 11'), ('أذكار الاستيقاظ', 'الذكر 1 من 3'),
      ('أذكار بعد الصلاة', 'الذكر 1 من 11'), ('أدعية القرآن', 'الدعاء 1 من 20'),
      ('أدعية السنة', 'الدعاء 1 من 11'),
    ]) {
      await tester.scrollUntilVisible(find.widgetWithText(Card, section), 150, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.widgetWithText(Card, section));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Card, section));
      await tester.pumpAndSettle();
      if (section == 'أذكار بعد الصلاة') {
        await tester.tap(find.text('الفجر'));
        await tester.pumpAndSettle();
      }
      expect(find.text(first), findsOneWidget, reason: section);
      expect(find.byKey(const ValueKey('azkar_read')), findsOneWidget);
      for (final label in ['السابق', 'إعادة', 'المفضلة', 'نسخ', 'مشاركة']) {
        expect(find.text(label), findsOneWidget, reason: section);
      }
      expect(find.textContaining(RegExp('[٠-٩]')), findsNothing, reason: section);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('رجوع'));
      await tester.pumpAndSettle();
    }
  });
  test('Arabic search ignores vowel marks and normalizes hamza', () {
    expect(normalizeDhikrSearch('أَذْكَارُ الإِسْتِيقَاظِ'), 'اذكار الاستيقاظ');
    expect(quranPrayerReferences.length, 20);
    expect(dhikrItems.where((item) => item.categories.contains('الصباح')).length, 19);
    expect(dhikrItems.where((item) => item.categories.contains('المساء')).length, 19);
    expect(dhikrItems.where((item) => item.categories.contains('النوم')).length, 6);
    expect(dhikrItems.where((item) => item.categories.contains('الاستيقاظ')).length, 3);
    expect(dhikrItems.where((item) => item.categories.contains('بعد الصلاة')).length, 7);
    expect(dhikrItems.where((item) => item.categories.contains('أدعية السنة')).length, 11);
    expect(dhikrItems.every((item) => item.source.isNotEmpty && (item.repetitions == null || item.repetitions! > 0)), isTrue);
    expect(dhikrItems.map((item) => item.id).toSet().length, dhikrItems.length);
  });
  testWidgets('saves favorites and counts and searches offline', (tester) async {
    SharedPreferences.setMockInitialValues({'azkar_info_seen_v255': true});
    Future<void> open() async {
      await tester.pumpWidget(const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: AzkarScreen())));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pumpAndSettle();
    }
    await open();
    await tester.tap(find.text('أذكار الصباح').last);
    await tester.pumpAndSettle();
    // Al-Ikhlas follows Ayat al-Kursi and is read three times.
    await tester.tap(find.text('قرأت · التالي'));
    await tester.pumpAndSettle();
    expect(find.textContaining('سورة الإخلاص'), findsOneWidget);
    await tester.tap(find.text('0 / 3').first);
    await tester.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
    await tester.ensureVisible(find.text('المفضلة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المفضلة'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await open();
    await tester.tap(find.text('أذكار الصباح').last);
    await tester.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
    expect(find.byIcon(Icons.favorite), findsOneWidget);
    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'الهدى');
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((widget) => widget is Text && normalizeDhikrSearch(widget.data ?? '').contains('الهدي والتقي')), findsOneWidget);
    expect(find.textContaining('بسم الله الذي'), findsNothing);
  });
}
