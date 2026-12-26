import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/notification_catalog.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/umm_al_qura.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/calendar/data/occasions.dart';
import 'package:muath_alsuraihi/features/calendar/presentation/calendar_leaf.dart';
import 'package:muath_alsuraihi/features/calendar/presentation/calendar_screen.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);
  final now = DateTime(2026, 12, 25, 10);

  test('every month has its days, and follows the announcement', () {
    const printed = HijriCalendar();
    for (var month = 1; month <= 12; month++) {
      final first = printed.startOf(1448, month)!, length = printed.lengthOf(1448, month)!;
      expect(first, HijriCalendar.printedStart(1448, month));
      expect(length, inInclusiveRange(29, 30));
      expect(printed.dateOf(DateTime(first.year, first.month, first.day + length - 1))!.day, length);
      if (month < 12) {
        expect(DateTime(first.year, first.month, first.day + length), printed.startOf(1448, month + 1));
      }
    }
    expect(printed.startOf(1300, 1), isNull);
    expect(printed.lengthOf(1300, 1), isNull);
    expect(printed.daysTo(now, 7, 16), 0);
    expect(printed.daysTo(now, 9, 1), 45);
    // The month before was printed with twenty-nine days and had thirty.
    for (var month = 2; month <= 12; month++) {
      if (printed.lengthOf(1448, month - 1) != 29) continue;
      final late = HijriCalendar({HijriCalendar.monthKey(1448, month): 1});
      final first = printed.startOf(1448, month)!;
      expect(late.startOf(1448, month), DateTime(first.year, first.month, first.day + 1));
      expect(late.lengthOf(1448, month - 1), 30);
      break;
    }
  });

  test('an occasion is told the evening before and on its morning', () {
    final item = Occasion(slot: 3, title: 'زواج أحمد', date: DateTime(2026, 12, 29));
    final both = occasionCandidates([item], const HijriCalendar(), now);
    expect(both.map((c) => (c.id, c.time, c.title)), [
      (46006, DateTime(2026, 12, 28, 21), 'غدًا: زواج أحمد'),
      (46007, DateTime(2026, 12, 29, 9), 'اليوم: زواج أحمد'),
    ]);
    expect(both.first.body, 'الثلاثاء · 20 رجب · 29 ديسمبر');
    for (final candidate in both) {
      expect(notificationScope(candidate.id), 'occasions');
    }
    expect(occasionCandidates([item], const HijriCalendar(), DateTime(2026, 12, 29, 8)), hasLength(1));
    expect(occasionCandidates([item], const HijriCalendar(), DateTime(2026, 12, 29, 10)), isEmpty);
    // A tap on it opens the calendar, on the iPhone too.
    expect(File('tooling/ios/AppDelegate.swift').readAsStringSync(), contains('"open_calendar"'));
    PrayerNotificationEvents.takePendingAction();
    PrayerNotificationEvents.handleNativeEvent({'payload': 'open_calendar', 'eventId': 'calendar-test'});
    expect(PrayerNotificationEvents.takePendingAction(), PrayerNotificationAction.openCalendar);
  });

  test('what was written is read again, and nothing broken stops it', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    expect(readOccasions(prefs), isEmpty);
    await writeOccasions(prefs, [
      Occasion(slot: 1, title: 'ب', date: DateTime(2027, 1, 5)), Occasion(slot: 0, title: 'أ', date: DateTime(2026, 12, 29)),
    ]);
    expect(readOccasions(prefs).map((item) => (item.slot, item.title, item.date)),
        [(0, 'أ', DateTime(2026, 12, 29)), (1, 'ب', DateTime(2027, 1, 5))]);
    expect(freeSlot(readOccasions(prefs)), 2);
    await prefs.setString('occasions_v1', '[{"slot":0},{"slot":2,"title":"ج","date":"2027-02-01"}]');
    expect(readOccasions(prefs).single.title, 'ج');
    await prefs.setString('occasions_v1', 'x');
    expect(readOccasions(prefs), isEmpty);
  });

  Future<void> show(WidgetTester tester, {Size size = const Size(390, 844), double scale = 1,
      Map<String, Object> saved = const {}}) async {
    SharedPreferences.setMockInitialValues(saved);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final prayers = PrayerTimesProvider(clock: () => now);
    addTearDown(prayers.dispose);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: prayers,
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery.withClampedTextScaling(
            minScaleFactor: scale, maxScaleFactor: scale,
            child: Directionality(textDirection: TextDirection.rtl, child: child!)),
        home: Scaffold(body: Center(child: CalendarLeaf(today: const HijriCalendar().dateOf(now), date: now))),
      ),
    ));
    expect(find.text('رجب'), findsOneWidget);
    expect(find.text('16'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('calendar-leaf')));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarScreen), findsOneWidget);
  }

  for (final (size, scale) in const [(Size(390, 844), 1.0), (Size(320, 568), 1.0), (Size(360, 780), 2.0)]) {
    testWidgets('the month fits $size at text $scale, the Hijri day over the civil one', (tester) async {
      await show(tester, size: size, scale: scale);
      expect(find.text('رجب 1448 هـ'), findsOneWidget);
      expect(find.text('ديسمبر 2026 – يناير 2027'), findsOneWidget);
      final day = find.byKey(const ValueKey('day-16'));
      Finder inside(String text) => find.descendant(of: day, matching: find.text(text));
      expect(tester.getCenter(inside('16')).dy, lessThan(tester.getCenter(inside('25')).dy));
      expect(tester.widget<Text>(inside('16')).style!.fontSize,
          greaterThan(tester.widget<Text>(inside('25')).style!.fontSize!));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the leaf turns between the Hijri and the civil date, and waits behind a tab', (tester) async {
    Future<void> leaf({bool still = false, bool seen = true, HijriDate? today}) => tester.pumpWidget(MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: IndexedStack(index: seen ? 0 : 1, children: [
              Center(child: CalendarLeaf(today: today, date: now)),
              const SizedBox(),
            ]),
          ),
        ));
    final today = const HijriCalendar().dateOf(now);
    const turned = Duration(seconds: 1);
    for (final still in [false, true]) {
      await leaf(still: still, today: today);
      for (final (month, year) in [('رجب', '1448 هـ'), ('ديسمبر', '2026 م'), ('رجب', '1448 هـ')]) {
        expect(find.text(month), findsOneWidget);
        expect(find.text(year), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('16 رجب 1448 هـ، 25 ديسمبر 2026 م')), findsOneWidget);
        await tester.pump(CalendarLeaf.rest - turned);
        await tester.pump(turned);
        await tester.pump(turned ~/ 2);
        expect(tester.takeException(), isNull);
        await tester.pump(turned ~/ 2);
        await tester.pump();
      }
      await tester.pumpWidget(const SizedBox());
    }
    await leaf(today: today, seen: false);
    await tester.pump(CalendarLeaf.rest * 3);
    expect(tester.hasRunningAnimations, isFalse);
    // Without a date there is nothing to turn.
    await leaf();
    await tester.pump(CalendarLeaf.rest);
    await tester.pump();
    expect(find.byIcon(Icons.calendar_month_rounded), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the whole page is seen at once on a usual phone', (tester) async {
    await show(tester);
    expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.maxScrollExtent, 0);
    expect(find.text('بقي 45 يومًا'), findsOneWidget);
  });

  testWidgets('the months turn both ways, and today is one touch away', (tester) async {
    await show(tester);
    await tester.tap(find.byTooltip('الشهر التالي'));
    await tester.pumpAndSettle();
    expect(find.text('شعبان 1448 هـ'), findsOneWidget);
    await tester.fling(find.byKey(const ValueKey('day-16')), const Offset(200, 0), 900);
    await tester.pumpAndSettle();
    expect(find.text('رمضان 1448 هـ'), findsOneWidget);
    await tester.tap(find.byTooltip('الشهر السابق'));
    await tester.pumpAndSettle();
    expect(find.text('شعبان 1448 هـ'), findsOneWidget);
    await tester.tap(find.text('العودة إلى اليوم'));
    await tester.pumpAndSettle();
    expect(find.text('رجب 1448 هـ'), findsOneWidget);
    // The years end somewhere, and the button with them.
    for (var i = 0; i < 900; i++) {
      final next = find.ancestor(of: find.byTooltip('الشهر التالي'), matching: find.byType(IconButton));
      if (tester.widget<IconButton>(next).onPressed == null) break;
      await tester.tap(next);
      await tester.pump();
    }
    expect(tester.widget<IconButton>(find.ancestor(
        of: find.byTooltip('الشهر التالي'), matching: find.byType(IconButton))).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an occasion is written, corrected, moved and deleted', (tester) async {
    await show(tester);
    Future<List<Occasion>> saved() async => readOccasions(await SharedPreferences.getInstance());
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }
    await tester.tap(find.byKey(const ValueKey('day-20')));
    await settle();
    expect(find.text('الثلاثاء، 20 رجب 1448 هـ'), findsOneWidget);
    expect(find.text('29 ديسمبر 2026 م'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tester.enterText(find.byType(TextField), ' زواج أحمد ');
    await tester.pump();
    await tester.tap(find.text('احفظ المناسبة'));
    await settle();
    expect((await saved()).single.title, 'زواج أحمد');
    expect((await saved()).single.date, DateTime(2026, 12, 29));
    expect(find.text('زواج أحمد'), findsOneWidget);
    expect(find.text('الثلاثاء · 20 رجب · بقي 4 أيام'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('day-20')));
    await settle();
    await tester.tap(find.text('زواج أحمد').last);
    await settle();
    await tester.enterText(find.byType(TextField), 'زواج محمد');
    await tester.pump();
    await tester.tap(find.text('احفظ التعديل'));
    await settle();
    expect((await saved()).single.title, 'زواج محمد');

    await tester.tap(find.byKey(const ValueKey('day-20')));
    await settle();
    await tester.tap(find.byTooltip('نقل زواج محمد إلى يوم آخر'));
    await settle();
    expect(find.text('اختر اليوم الجديد'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('day-27')));
    await settle();
    expect(find.text('اختر اليوم الجديد'), findsNothing);
    expect((await saved()).single.date, DateTime(2027, 1, 5));
    expect((await saved()).single.slot, 0);

    await tester.tap(find.byKey(const ValueKey('day-27')));
    await settle();
    await tester.tap(find.byTooltip('حذف زواج محمد'));
    await settle();
    expect(await saved(), isEmpty);
    expect(find.text('اضغط على أي يوم'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox());
  });
}
