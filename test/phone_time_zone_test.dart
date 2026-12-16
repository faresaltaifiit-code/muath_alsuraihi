import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/phone_time_zone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  tz_data.initializeTimeZones();
  final now = DateTime.utc(2026, 12, 16);
  tz.Location zoneOf(Duration Function(DateTime) offsetAt) =>
      phoneTimeZone(offsetAt: offsetAt, now: now);

  test('a phone in Saudi Arabia stays on Riyadh time', () {
    expect(zoneOf((_) => const Duration(hours: 3)).name, 'Asia/Riyadh');
  });

  test('a traveller gets a zone that agrees in winter and in summer', () {
    for (final name in ['Africa/Cairo', 'Europe/London', 'America/New_York', 'Asia/Kolkata']) {
      final there = tz.getLocation(name);
      Duration offset(DateTime instant) =>
          tz.TZDateTime.from(instant, there).timeZoneOffset;
      final zone = zoneOf(offset);
      for (final day in [DateTime.utc(2027, 1, 10), DateTime.utc(2027, 7, 10)]) {
        expect(tz.TZDateTime.from(day, zone).timeZoneOffset, offset(day), reason: name);
      }
    }
  });

  test('a clock that no zone keeps falls back to Riyadh', () {
    expect(zoneOf((_) => const Duration(hours: 3, minutes: 7)).name, 'Asia/Riyadh');
  });
}
