import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/prayer_times_screen.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';

class _PrayerFixture extends PrayerTimesProvider {
  final DateTime now = DateTime.now();
  @override bool get isLoaded => true;
  @override bool get hasLocation => true;
  @override PrayerDay? get yesterday => null;
  @override PrayerDay? get tomorrow => null;
  @override PrayerDay get today => PrayerDay(
    date: now,
    times: {
      for (final entry in PrayerName.values.indexed)
        entry.$2: DateTime(now.year, now.month, now.day, 5 + entry.$1 * 3, 12),
    },
    hijriDate: '١ شعبان',
    sunrise: DateTime(now.year, now.month, now.day, 6, 34),
  );
  @override PrayerName? get nextPrayer => PrayerName.maghrib;
  @override PrayerName? get currentIqamaPrayer => null;
  @override DateTime? get nextPrayerAt => today.timeFor(PrayerName.maghrib);
  @override Duration? get timeUntilNextPrayer => const Duration(hours: 1, minutes: 2, seconds: 3);
}

void main() {
  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('prayer layout keeps time and controls visible in $brightness', (tester) async {
      SharedPreferences.setMockInitialValues({
        'prayer_adhan_voice_v255': 'nafis',
        'friday_first_adhan_minutes': 45,
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fixture = _PrayerFixture();
      addTearDown(fixture.dispose);
      await tester.pumpWidget(ChangeNotifierProvider<PrayerTimesProvider>.value(
        value: fixture,
        child: MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: const Directionality(textDirection: TextDirection.rtl, child: PrayerTimesScreen()),
        ),
      ));
      await tester.pump();
      expect(find.text('01:02:03'), findsOneWidget);
      final countdown = tester.widget<Text>(find.text('01:02:03'));
      expect(countdown.textDirection, TextDirection.ltr);
      expect(countdown.style!.fontFeatures, contains(const FontFeature.tabularFigures()));
      expect(find.textContaining('AM'), findsNothing);
      expect(find.textContaining('PM'), findsNothing);
      await tester.scrollUntilVisible(find.text('الفجر'), 200);
      expect(tester.getTopLeft(find.text('5:12').first).dx,
          lessThan(tester.getTopLeft(find.text('الفجر')).dx));
      expect(tester.getTopLeft(find.text('5:37').first).dx,
          lessThan(tester.getTopLeft(find.text('5:12').first).dx));
      expect(tester.getTopLeft(find.byIcon(Icons.nights_stay_outlined).first).dx,
          greaterThan(tester.getTopLeft(find.text('الفجر')).dx));
      final adhan = find.text('5:12').first;
      final adhanRow = find.ancestor(of: adhan, matching: find.byType(Row)).first;
      expect(tester.getTopLeft(find.descendant(of: adhanRow, matching: find.text('ص'))).dx,
          lessThan(tester.getTopLeft(adhan).dx));
      final iqama = find.text('5:37').first;
      final iqamaRow = find.ancestor(of: iqama, matching: find.byType(Row)).first;
      expect(tester.getTopLeft(find.descendant(of: iqamaRow, matching: find.text('ص'))).dx,
          lessThan(tester.getTopLeft(iqama).dx));
      // The sunrise stands between fajr and dhuhr, with what it ends for an iqama.
      final sunrise = find.byKey(const ValueKey('end-row-الشروق'));
      await tester.scrollUntilVisible(sunrise, 100);
      expect(find.descendant(of: sunrise, matching: find.text('الشروق')), findsOneWidget);
      expect(find.descendant(of: sunrise, matching: find.text('6:34')), findsOneWidget);
      expect(find.descendant(of: sunrise, matching: find.text('ص')), findsOneWidget);
      expect(find.descendant(of: sunrise, matching: find.text('ينتهي\nوقت الفجر')), findsOneWidget);
      // These times have no adhan, so the column is not named after it.
      expect(find.text('الوقت'), findsOneWidget);
      final name = tester.widget<Text>(find.text('الفجر'));
      expect(name.style?.fontFamily, AppFonts.text);
      final maghrib = find.text('2:12');
      await tester.scrollUntilVisible(maghrib, 150);
      final maghribRow = find.ancestor(of: maghrib, matching: find.byType(Row)).first;
      expect(tester.getTopLeft(find.descendant(of: maghribRow, matching: find.text('م'))).dx,
          lessThan(tester.getTopLeft(maghrib).dx));
      // The settings are behind the gear, away from the times.
      expect(find.text('صوت الأذان'), findsNothing);
      await tester.tap(find.byTooltip('إعدادات المواقيت'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('إشعارات الصلاة والأذكار'), 100);
      expect(find.text('إشعارات الصلاة والأذكار'), findsWidgets);
      await tester.scrollUntilVisible(find.text('صوت الأذان'), 150);
      // The settings card is lazily mounted by the ListView. Let the
      // asynchronous SharedPreferences load and its scheduled rebuild finish.
      await tester.pumpAndSettle();
      expect(find.text('الفجر: فاروق حضراوي · الباقي: أحمد النفيس'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('الأذان الأول للجمعة'), 150);
      await tester.pumpAndSettle();
      expect(find.textContaining('45 دقيقة'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('أوقات الإقامة'), 150);
      await tester.scrollUntilVisible(find.text('إعدادات إشعارات الجهاز'), 150);
      expect(find.text('معاينة صوت الأذان'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, variant: const TargetPlatformVariant({TargetPlatform.iOS, TargetPlatform.android}));
  }
}
