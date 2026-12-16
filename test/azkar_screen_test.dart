import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
      for (var i = 0; i < 22; i++) {
        await tester.scrollUntilVisible(find.text('التالي'), 200, scrollable: find.byType(Scrollable).first);
        await tester.ensureVisible(find.text('التالي'));
await tester.pumpAndSettle();
await tester.tap(find.text('التالي'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.scrollUntilVisible(find.text('23 من 23'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('23 من 23'), findsOneWidget);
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
    // Only the drawing joins the stop signs; nothing but spaces may differ.
    final shown = dhikrDisplayText(daily.first);
    expect(shown, isNot(kursi));
    expect(shown.replaceAll(' ', ''), kursi.replaceAll(' ', ''));
    expect(daily.where((item) => !item.id.endsWith(':2:255')).every((item) => item.repetitions == 3 && item.source.contains('٥٠٨٢')), isTrue);
    expect(daily.map((item) => item.id).toSet().length, 8);
    for (final period in dailyDhikrOrder.keys) {
      final set = [...dhikrItems, ...daily].where((item) => item.categories.contains(period)).toList();
      // Every dhikr has a place in the order, and every place has its dhikr.
      expect(orderDailyAdhkar(set, period).map((item) => item.id), dailyDhikrOrder[period]);
    }
    for (final surah in [112, 113, 114]) {
      final expected = lines.where((line) => line.startsWith('$surah|')).map((line) => line.split('|')[2]).join('\n');
      expect(daily.where((item) => item.id.endsWith(':$surah')).every((item) => item.text == expected), isTrue);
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
    // Those said once come first; Al-Ikhlas, the twelfth, is read three times.
    for (var i = 0; i < 11; i++) {
      await tester.scrollUntilVisible(find.text('التالي'), 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('التالي'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('التالي'));
      await tester.pumpAndSettle();
    }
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
