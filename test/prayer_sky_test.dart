import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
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

  test('the night comes little by little, and is whole when the twilight sets', () {
    final times = [at(5, 38), at(6, 58), at(12, 24), at(15, 28), at(17, 49), at(19, 19)];
    double night(DateTime now, [DateTime? end]) => PrayerSky.nightAt(now, times, end);
    expect(night(at(17, 48), at(18, 59)), 0);
    expect(night(at(17, 49), at(18, 59)), 0);
    expect(night(at(18, 24), at(18, 59)), closeTo(.5, .01));
    expect(night(at(18, 59), at(18, 59)), 1);
    expect(night(at(19, 4), at(18, 59)), 1);
    expect(night(at(23), at(18, 59)), 1);
    expect(night(at(3), at(18, 59)), 1);
    expect(night(at(5, 38), at(18, 59)), 0);
    // Without a twilight, isha ends the evening.
    expect(night(at(18, 34)), closeTo(.5, .01));
    expect(PrayerSky.nightAt(at(18), List.filled(6, null), null), 0);
  });

  test('the day comes little by little from the sunrise to dhuhr', () {
    final times = [at(5, 38), at(6, 58), at(12, 24), at(15, 28), at(17, 49), at(19, 19)];
    double day(DateTime now) => PrayerSky.dayAt(now, times);
    expect(day(at(6, 57)), 0);
    expect(day(at(6, 58)), 0);
    expect(day(at(9, 41)), closeTo(.5, .01));
    final seen = [for (var m = 0; m <= 326; m++) day(at(6, 58).add(Duration(minutes: m)))];
    for (var i = 1; i < seen.length; i++) {
      expect(seen[i] - seen[i - 1], inInclusiveRange(0, .01), reason: 'no jump at minute $i');
    }
    expect(seen.last, 1);
    expect(day(at(14)), 1);
    expect(day(at(21)), 0);
    // Where the sun does not rise, and before any time is known.
    expect(PrayerSky.dayAt(at(8), [...times]..[1] = null), 0);
    expect(PrayerSky.dayAt(at(8), List.filled(6, null)), 1);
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
      expect(find.text('بقي على الظهر'), findsOneWidget);
      for (final prayer in PrayerName.values) {
        expect(find.text(prayer.arabicName), findsOneWidget);
      }
      expect(find.text('الشروق'), findsOneWidget);
      expect(find.text('جدة'), findsOneWidget);
      // The leaf of the calendar says the date.
      expect(find.textContaining('2026'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('after the iqama of fajr the card waits for the sunrise', (tester) async {
    var now = at(5, 45);
    await show(tester, () => now, 354, 1);
    final prayers = tester.element(find.byType(PrayerTimesHomeStrip)).read<PrayerTimesProvider>();
    final sunrise = prayers.today!.sunrise!;
    expect(find.text('بقي على إقامة الفجر'), findsOneWidget);
    expect(prayers.awaitedSunrise, isNull);
    now = at(6, 9);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('بقي على الشروق'), findsOneWidget);
    expect(find.textContaining('ينتهي وقت الفجر'), findsOneWidget);
    expect(find.textContaining('الإقامة'), findsNothing);
    expect(find.textContaining('00:4'), findsOneWidget);
    expect(prayers.awaitedSunrise, sunrise);
    now = sunrise.subtract(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('00:00:01'), findsOneWidget);
    // At its very moment dhuhr is next.
    now = sunrise;
    await tester.pump(const Duration(seconds: 1));
    expect(prayers.awaitedSunrise, isNull);
    expect(find.text('بقي على الظهر'), findsOneWidget);
    expect(find.textContaining('ينتهي وقت الفجر'), findsNothing);
    for (final other in [at(4), at(12, 30), at(16), at(18), at(22)]) {
      now = other;
      expect(prayers.awaitedSunrise, isNull, reason: '$other');
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the night does not fall at once at isha', (tester) async {
    var now = at(17, 50);
    await show(tester, () => now, 354, 1);
    double night() => tester.widget<PrayerSkyView>(find.byType(PrayerSkyView)).night;
    final seen = [night()];
    for (final time in [at(18, 10), at(18, 30), at(18, 50), at(19, 4), at(19, 20)]) {
      now = time;
      await tester.pump(const Duration(seconds: 1));
      seen.add(night());
    }
    expect(seen, orderedEquals([...seen]..sort()));
    expect(seen.first, lessThan(.05));
    expect(seen[4], 1);
    expect(seen[5], 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the sky changes by itself when the time comes', (tester) async {
    var now = at(17, 48);
    await show(tester, () => now, 354, 1);
    PrayerSky sky() => tester.widget<PrayerSkyView>(find.byType(PrayerSkyView)).sky;
    expect(sky(), PrayerSky.asr);
    now = at(17, 50);
    await tester.pump(const Duration(seconds: 1));
    expect(sky(), PrayerSky.maghrib);
    expect(find.text('بقي على إقامة المغرب'), findsOneWidget);
    now = at(21);
    await tester.pump(const Duration(seconds: 1));
    expect(sky(), PrayerSky.isha);
    expect(find.text('بقي على الفجر'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  Future<void> showSky(WidgetTester tester, PrayerSky sky, {bool still = false, bool seen = true}) =>
      tester.pumpWidget(MediaQuery(
        data: MediaQueryData(disableAnimations: still),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: IndexedStack(index: seen ? 0 : 1, children: [
            Center(child: SizedBox(width: 354, height: 180, child: PrayerSkyView(sky: sky, ground: 125))),
            const SizedBox(),
          ]),
        ),
      ));

  testWidgets('the sky lives only where it is seen', (tester) async {
    int moving() => SchedulerBinding.instance.transientCallbackCount;
    for (final sky in PrayerSky.values) {
      await showSky(tester, sky);
      await tester.pump(const Duration(seconds: 2));
      expect(moving(), greaterThan(0), reason: sky.name);
    }
    await showSky(tester, PrayerSky.isha, seen: false);
    await tester.pump(const Duration(seconds: 2));
    expect(moving(), 0);
    await tester.pumpWidget(const SizedBox());
    await showSky(tester, PrayerSky.isha, still: true);
    await tester.pump(const Duration(seconds: 2));
    expect(moving(), 0);
  });

  testWidgets('a round of the sky ends where it began', (tester) async {
    Future<List<int>> picture() async {
      final box = tester.renderObject<RenderRepaintBoundary>(find.ancestor(
          of: find.byKey(const ValueKey('sky-life')), matching: find.byType(RepaintBoundary)).first);
      return (await tester.runAsync(() async {
        final image = await box.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        return bytes!.buffer.asUint8List().toList();
      }))!;
    }
    for (final sky in PrayerSky.values) {
      await tester.pumpWidget(const SizedBox());
      await showSky(tester, sky);
      await tester.pump();
      final first = await picture();
      await tester.pump(const Duration(seconds: 3));
      final later = await picture();
      expect(later, isNot(equals(first)), reason: sky.name);
      // A hair before the end of the round.
      await tester.pump(const Duration(milliseconds: 20999));
      final last = await picture();
      // A line that lies straight has a sharper edge than the same line a hair
      // off, so a few points may differ. A jump would change whole shapes.
      final apart = [for (var i = 0; i < first.length; i++) if ((first[i] - last[i]).abs() > 12) i ~/ 4];
      printOnFailure('${sky.name}: ${apart.toSet().map((p) => (p % 354, p ~/ 354)).toList()}');
      expect(apart.toSet().length, lessThan(60), reason: '${sky.name}: nothing may jump');
    }
    await tester.pumpWidget(const SizedBox());
  });
}
