import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/prayer_times_screen.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/nafila_card.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _service = PrayerTimesService();
PrayerDay _jeddah(DateTime date) => _service.dayFor(date, latitude: 21.4858, longitude: 39.1925);

class _Jeddah extends PrayerTimesProvider {
  _Jeddah(this.next);
  final PrayerName? next;
  @override bool get isLoaded => true;
  @override bool get hasLocation => true;
  @override String get locationLabel => 'المدينة المنورة';
  @override PrayerDay get yesterday => _jeddah(DateTime(2026, 12, 19));
  @override PrayerDay get today => _jeddah(DateTime(2026, 12, 20));
  @override PrayerDay get tomorrow => _jeddah(DateTime(2026, 12, 21));
  @override PrayerName? get nextPrayer => next;
  @override PrayerName? get currentIqamaPrayer => null;
  @override DateTime? get nextPrayerAt => next == null ? null : today.timeFor(next!);
  @override Duration? get timeUntilNextPrayer => const Duration(hours: 2, minutes: 10);
}

void main() {
  test('maghrib ends with the red twilight, and the night is halved to fajr', () {
    final day = _jeddah(DateTime(2026, 12, 20));
    expect(day.twilightEnd!.toUtc(), DateTime.utc(2026, 12, 20, 16, 16));
    expect(day.midnight!.toUtc(), DateTime.utc(2026, 12, 20, 20, 40, 30));
  });

  test('in Ramadan maghrib still ends before the later adhan of isha', () {
    final day = _jeddah(DateTime(2027, 2, 15));
    final maghrib = day.timeFor(PrayerName.maghrib);
    expect(day.timeFor(PrayerName.isha).difference(maghrib), const Duration(minutes: 120));
    expect(day.twilightEnd!.difference(maghrib), const Duration(minutes: 90));
  });

  test('every place and season has a midnight between isha and fajr', () {
    for (final latitude in [-33.9, 0.0, 21.5, 51.5, 69.6]) {
      for (var month = 1; month <= 12; month++) {
        final date = DateTime(2026, month, 15);
        final day = _service.dayFor(date, latitude: latitude, longitude: 10);
        final next = _service.dayFor(DateTime(2026, month, 16), latitude: latitude, longitude: 10);
        expect(day.midnight!.isAfter(day.timeFor(PrayerName.maghrib)), isTrue);
        expect(day.midnight!.isBefore(next.timeFor(PrayerName.fajr)), isTrue);
      }
    }
  });

  for (final (size, top, bottom) in const [
    (Size(360, 800), 24.0, 24.0),
    (Size(375, 812), 50.0, 34.0),
    (Size(390, 844), 47.0, 34.0),
    (Size(412, 915), 24.0, 24.0),
    (Size(430, 932), 59.0, 34.0),
  ]) {
    for (final scale in [1.0, 1.15, 1.3]) {
      testWidgets('the whole day is on one page at $size, text $scale', (tester) async {
      SharedPreferences.setMockInitialValues({});
      for (final (family, files) in [
        ('Tajawal', ['Tajawal-Regular', 'Tajawal-Medium', 'Tajawal-Bold']),
        ('Amiri', ['Amiri-Regular', 'Amiri-Bold']),
      ]) {
        final loader = FontLoader(family);
        for (final file in files) {
          loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$file.ttf').readAsBytesSync())));
        }
        await loader.load();
      }
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
      addTearDown(tester.view.reset);
      final prayers = _Jeddah(PrayerName.asr);
      addTearDown(prayers.dispose);
      await tester.pumpWidget(ChangeNotifierProvider<PrayerTimesProvider>.value(
        value: prayers,
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery.withClampedTextScaling(
              minScaleFactor: scale, maxScaleFactor: scale, child: child!),
          home: const Directionality(textDirection: TextDirection.rtl, child: PrayerTimesScreen()),
        ),
      ));
      await tester.pump();
      if (scale > 1) {
        // Larger text may scroll, but the city stays whole and readable.
        final city = find.text('المدينة المنورة');
        expect(tester.getRect(city).width, greaterThan(tester.getSize(city).width * .6));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        return;
      }
      final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
      expect(list.position.maxScrollExtent, 0);
      // Lines are a point or so taller on some systems, so a few must be left.
      final spare = size.height - bottom - tester.getRect(find.byType(NafilaCard)).bottom;
      expect(spare, greaterThanOrEqualTo(2));
      expect(find.text('غروب الشفق\nالأحمر'), findsOneWidget);
      expect(find.text('منتصف الليل'), findsOneWidget);
      expect(find.byKey(const ValueKey('adhan-time')), findsOneWidget);
      final city = tester.getRect(find.text('المدينة المنورة'));
      expect(city.width, greaterThan(tester.getSize(find.text('المدينة المنورة')).width * .8));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
    }
  }
}
