import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/umm_al_qura.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/home/presentation/mishkat_card.dart';
import 'package:muath_alsuraihi/features/ramadan/data/ramadan_count.dart';
import 'package:muath_alsuraihi/features/ramadan/presentation/duas_screen.dart';
import 'package:muath_alsuraihi/features/ramadan/presentation/fasting_screen.dart';
import 'package:muath_alsuraihi/features/ramadan/presentation/khatma_journey_screen.dart';
import 'package:muath_alsuraihi/features/ramadan/presentation/mishkat_screen.dart';
import 'package:muath_alsuraihi/features/ramadan/presentation/ramadan_alerts_screen.dart';
import 'package:muath_alsuraihi/features/ramadan/presentation/umrah_screen.dart';
import 'package:muath_alsuraihi/features/ramadan/presentation/zakat_screen.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  test('the days to Ramadan follow the announcement', () {
    const printed = HijriCalendar();
    final first = HijriCalendar.printedStart(1448, 9)!;
    DateTime before(int days) => DateTime(first.year, first.month, first.day - days);
    expect(daysToRamadan(before(45), printed), 45);
    expect(daysToRamadan(before(1), printed), 1);
    // On the first day itself, the next one is a year away.
    expect(daysToRamadan(first, printed), greaterThan(350));
    final month = HijriCalendar.monthKey(1448, 9);
    expect(daysToRamadan(before(10), HijriCalendar({month: -1})),
        anyOf(9, 10));
  });

  test('the count is said as Arabic says it, and gives way to the day in Ramadan', () {
    const printed = HijriCalendar();
    final first = HijriCalendar.printedStart(1448, 9)!;
    String said(int days) {
      final (:over, :number, :noun) = ramadanCountAt(
          DateTime(first.year, first.month, first.day - days), printed)!;
      return '$over $number $noun';
    }
    expect(said(45), 'بقي على رمضان 45 يومًا');
    expect(said(10), 'بقي على رمضان 10 أيام');
    expect(said(2), 'بقي على رمضان  يومان');
    expect(said(1), 'بقي على رمضان  يوم واحد');
    expect(said(0), 'اليوم 1 رمضان');
    expect(said(-10), 'اليوم 11 رمضان');
  });

  Future<void> show(WidgetTester tester, {Size size = const Size(390, 844), bool still = false,
      int tab = 0, double scale = 1}) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final prayers = PrayerTimesProvider(clock: () => DateTime(2026, 12, 25, 10));
    addTearDown(prayers.dispose);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: prayers,
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              disableAnimations: still, textScaler: TextScaler.linear(scale)),
          child: Directionality(textDirection: TextDirection.rtl, child: child!),
        ),
        home: Scaffold(body: IndexedStack(index: tab, children: [
          Center(child: SizedBox(height: 156, child: MishkatCard(
              count: ramadanCountAt(prayers.now, prayers.hijriCalendar)))), const SizedBox(),
        ])),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    // What the change of the page itself had set going is over.
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('the lantern sways only where it is seen', (tester) async {
    await show(tester);
    expect(SchedulerBinding.instance.transientCallbackCount, greaterThan(0));
    await show(tester, tab: 1);
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
    await show(tester);
    expect(SchedulerBinding.instance.transientCallbackCount, greaterThan(0));
    await show(tester, still: true);
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox());
  });

  for (final (size, scale) in const [(Size(390, 844), 1.0), (Size(320, 568), 1.0), (Size(375, 812), 2.0)]) {
    testWidgets('the card opens the section at $size and text $scale', (tester) async {
      await show(tester, size: size, still: true, scale: scale);
      expect(find.text('قريبًا'), findsNothing);
      expect(find.text('بقي على رمضان'), findsOneWidget);
      expect(find.text('45 يومًا', findRichText: true), findsOneWidget);
      // In the middle of a card taller than the words.
      final card = tester.getRect(find.byType(MishkatCard));
      final words = tester.getRect(find.text('مِشكاة رمضان'));
      expect((words.center.dy - card.center.dy).abs(), lessThan(3));
      await tester.tap(find.text('مِشكاة رمضان'));
      await tester.pumpAndSettle();
      expect(find.byType(MishkatScreen), findsOneWidget);
      expect(find.text('بقي على رمضان'), findsNothing);
      for (final title in ['رحلة الختمة', 'مناجاة', 'خُطى المعتمر', 'صومك على بيّنة',
        'طُهرة الصائم', 'ذكّرني']) {
        // The whole page is seen at once.
        expect(find.text(title), findsOneWidget);
        final name = tester.getRect(find.text(title));
        expect(name.left >= 0 && name.right <= size.width && name.bottom + 14 < size.height, isTrue,
            reason: '$title $name');
      }
      expect(find.text('قريبًا', skipOffstage: false), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  Future<void> open(WidgetTester tester, {ThemeData? theme, bool still = false}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: theme ?? AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: const MishkatScreen(),
    ));
  }

  testWidgets('it is night in the section in either look of the app', (tester) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await open(tester, theme: theme, still: true);
      await tester.pumpAndSettle();
      expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          const Color(0xFF08150F));
      expect(tester.widget<Text>(find.text('رحلة الختمة')).style!.color!.computeLuminance(),
          greaterThan(.8));
    }
  });

  testWidgets('the names come after the lanterns, and at once with less motion', (tester) async {
    double seen(String title) => tester.widget<FadeTransition>(find.ancestor(
        of: find.text(title), matching: find.byType(FadeTransition)).first).opacity.value;
    await open(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(seen('ذكّرني'), 0);
    await tester.pump(const Duration(seconds: 3));
    expect(seen('ذكّرني'), 1);
    await tester.pumpWidget(const SizedBox());
    await open(tester, still: true);
    await tester.pump();
    expect(seen('ذكّرني'), 1);
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
  });

  testWidgets('every lantern opens its page', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await open(tester, still: true);
    await tester.pump();
    for (final (title, page) in const [
      (fastingTitle, FastingScreen), (khatmaJourneyTitle, KhatmaJourneyScreen), (duasTitle, DuasScreen),
      (umrahTitle, UmrahScreen), (zakatTitle, ZakatScreen), (ramadanAlertsTitle, RamadanAlertsScreen),
    ]) {
      // On the lantern itself, above its name.
      await tester.tapAt(tester.getCenter(find.text(title)) - const Offset(0, 45));
      await tester.pumpAndSettle();
      expect(find.byType(page), findsOneWidget, reason: title);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });
}
