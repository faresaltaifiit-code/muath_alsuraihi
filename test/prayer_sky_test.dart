import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/prayer_sky.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/prayer_times_screen.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);
  // The clock of Jeddah, wherever the test is run.
  DateTime at(int hour, [int minute = 0]) =>
      DateTime.utc(2026, 12, 26, hour - 3, minute).toLocal();

  test('each stretch of the day has its sky, from its very moment', () {
    final times = [at(5, 38), at(6, 58), at(12, 24), at(15, 28), at(17, 49), at(19, 19)];
    expect(PrayerSky.at(at(0), times), PrayerSky.isha);
    expect(PrayerSky.at(at(5, 37), times), PrayerSky.isha);
    for (final (index, time) in times.indexed) {
      expect(PrayerSky.at(time, times), PrayerSky.values[index]);
    }
    expect(PrayerSky.at(at(23, 59), times), PrayerSky.isha);
    // Where the sun does not rise, and before any time is known.
    expect(PrayerSky.at(at(8), [...times]..[1] = null), PrayerSky.fajr);
    expect(PrayerSky.at(at(8), List.filled(6, null)), PrayerSky.dhuhr);
  });

  Future<void> show(WidgetTester tester, DateTime Function() clock, double width, double scale) async {
    SharedPreferences.setMockInitialValues({
      'prayer_latitude': 21.4858, 'prayer_longitude': 39.1925, 'prayer_location_label': 'جدة',
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 900);
    addTearDown(tester.view.reset);
    final prayers = PrayerTimesProvider(clock: clock);
    await prayers.load();
    addTearDown(prayers.dispose);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: prayers,
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery.withClampedTextScaling(
            minScaleFactor: scale, maxScaleFactor: scale,
            child: Directionality(textDirection: TextDirection.rtl, child: child!)),
        home: const Scaffold(body: SingleChildScrollView(child: PrayerTimesHomeStrip())),
      ),
    ));
    await tester.pump();
  }

  for (final (width, scale) in [(284.0, 1.0), (354.0, 1.0), (394.0, 1.3), (339.0, 2.0)]) {
    testWidgets('the card holds the day at $width and text $scale', (tester) async {
      await show(tester, () => at(8, 44), width, scale);
      final sky = tester.widget<PrayerSkyView>(find.byType(PrayerSkyView));
      expect(sky.sky, PrayerSky.morning);
      expect(find.text('باقي على الظهر'), findsOneWidget);
      for (final prayer in PrayerName.values) {
        expect(find.text(prayer.arabicName), findsOneWidget);
      }
      expect(find.text('الشروق'), findsOneWidget);
      expect(find.textContaining('جدة'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('the sky changes by itself when the time comes', (tester) async {
    var now = at(17, 48);
    await show(tester, () => now, 354, 1);
    PrayerSky sky() => tester.widget<PrayerSkyView>(find.byType(PrayerSkyView)).sky;
    expect(sky(), PrayerSky.asr);
    now = at(17, 50);
    await tester.pump(const Duration(seconds: 1));
    expect(sky(), PrayerSky.maghrib);
    expect(find.text('باقي على إقامة المغرب'), findsOneWidget);
    now = at(21);
    await tester.pump(const Duration(seconds: 1));
    expect(sky(), PrayerSky.isha);
    expect(find.text('باقي على الفجر'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
