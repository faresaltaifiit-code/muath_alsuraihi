import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/features/prayer_times/data/nafila_times.dart';

void main() {
  PrayerDay day(int d, {DateTime? sunrise}) => PrayerDay(date: DateTime(2026, 12, d), sunrise: sunrise, times: {
    PrayerName.fajr: DateTime(2026, 12, d, 5),
    PrayerName.dhuhr: DateTime(2026, 12, d, 12),
    PrayerName.asr: DateTime(2026, 12, d, 15),
    PrayerName.maghrib: DateTime(2026, 12, d, 18),
    PrayerName.isha: DateTime(2026, 12, d, 20),
  });
  test('duha and final third are based on sunrise and next dawn', () {
    final times = NafilaTimes.fromDays(day(1, sunrise: DateTime(2026, 12, 1, 6)), day(2));
    expect(times.duhaStart, DateTime(2026, 12, 1, 6, 15));
    expect(times.duhaEnd, DateTime(2026, 12, 1, 11, 45));
    expect(times.lastThird, DateTime(2026, 12, 2, 1, 20));
  });
  test('missing data does not invent prayer times', () {
    final times = NafilaTimes.fromDays(day(1), null);
    expect(times.duhaStart, isNull);
    expect(times.lastThird, isNull);
  });
  test('last third can begin before midnight', () {
    final today = PrayerDay(date: DateTime(2026, 12, 1), times: {
      ...day(1).times,
      PrayerName.maghrib: DateTime(2026, 12, 1, 15),
    });
    final tomorrow = PrayerDay(date: DateTime(2026, 12, 2), times: {
      ...day(2).times,
      PrayerName.fajr: DateTime(2026, 12, 2, 3),
    });
    expect(NafilaTimes.fromDays(today, tomorrow).lastThird,
        DateTime(2026, 12, 1, 23));
  });
}
