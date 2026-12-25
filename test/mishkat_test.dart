import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/umm_al_qura.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/home/presentation/mishkat_card.dart';
import 'package:muath_alsuraihi/features/ramadan/presentation/mishkat_screen.dart';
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
        home: Scaffold(body: IndexedStack(index: tab, children: const [
          Center(child: SizedBox(height: 90, child: MishkatCard())), SizedBox(),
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
      expect(find.text('قريبًا'), findsOneWidget);
      await tester.tap(find.text('مِشكاة رمضان'));
      await tester.pumpAndSettle();
      expect(find.byType(MishkatScreen), findsOneWidget);
      expect(find.text('باقي على رمضان'), findsOneWidget);
      expect(find.text('45 يومًا'), findsOneWidget);
      for (final title in ['ختمة رمضان', 'القنوت والأدعية', 'صفة العمرة', 'نوازل الصيام',
        'زكاة الفطر', 'تنبيهات رمضان']) {
        await tester.scrollUntilVisible(find.text(title), 80);
        expect(find.text(title), findsOneWidget);
      }
      expect(find.text('قريبًا', skipOffstage: false), findsAtLeastNWidgets(2));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
