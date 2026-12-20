import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/saudi_cities.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/core/services/umm_al_qura.dart';

/// Days on which the published table repeats the row of the day before.
const _repeated = {
  '2026-01-23', '2026-02-21', '2026-03-23', '2026-04-21', '2026-05-20', '2026-06-19',
  '2026-07-18', '2026-08-17', '2026-09-15', '2026-10-15', '2026-11-13', '2026-12-12',
};

void main() {
  const service = PrayerTimesService();
  const calendar = HijriCalendar();
  PrayerCity city(String name) => saudiCities.firstWhere((city) => city.name == name);
  int minute(DateTime time) {
    final riyadh = time.toUtc().add(const Duration(hours: 3));
    expect(riyadh.second, 0);
    return riyadh.hour * 60 + riyadh.minute;
  }

  test('every day of 2026 follows the official Umm al-Qura tables', () {
    late PrayerCity place;
    var days = 0, same = 0, total = 0;
    for (final line in File('test/fixtures/umm_al_qura_2026.txt').readAsLinesSync()) {
      if (line.startsWith('# ')) {
        place = city(line.substring(2));
        continue;
      }
      days++;
      final parts = line.split('|');
      final date = DateTime.parse(parts[0]);
      // The published table can still be catching up on the day that follows.
      final afterRepeated = _repeated.contains(
          DateTime(date.year, date.month, date.day - 1).toString().substring(0, 10));
      final hijri = calendar.dateOf(date)!;
      expect('${hijri.year}-${hijri.month}-${hijri.day}', parts[1]);
      final day = service.dayFor(date, latitude: place.latitude, longitude: place.longitude);
      final ours = [
        day.timeFor(PrayerName.fajr), day.sunrise!, day.timeFor(PrayerName.dhuhr),
        day.timeFor(PrayerName.asr), day.timeFor(PrayerName.maghrib), day.timeFor(PrayerName.isha),
      ];
      for (var i = 0; i < ours.length; i++) {
        final [hour, minutes] = parts[i + 2].split(':').map(int.parse).toList();
        final apart = (minute(ours[i]) - hour * 60 - minutes).abs();
        final repeated = _repeated.contains(parts[0]);
        expect(apart, lessThanOrEqualTo(repeated || afterRepeated ? 2 : 1), reason: '${place.name} $line');
        if (repeated) continue;
        total++;
        if (apart == 0) same++;
      }
    }
    expect(days, 9 * 365);
    // ignore: avoid_print
    print('Umm al-Qura: $same of $total times identical to the minute');
    expect(same / total, greaterThan(.975));
  });

  test('a listener anywhere in a city gets the table of that city', () {
    final date = DateTime(2026, 12, 17);
    final centre = city('الرياض');
    final official = service.dayFor(date, latitude: centre.latitude, longitude: centre.longitude);
    final north = service.dayFor(date, latitude: 24.83, longitude: 46.62, city: 'الرياض');
    expect(north.times, official.times);
    // Far from any city the place itself is used.
    expect(service.dayFor(date, latitude: 22.0, longitude: 51.0).times, isNot(official.times));
  });

  test('the city on the page gives the times, also far from its centre', () {
    final date = DateTime(2026, 12, 20);
    List<DateTime> at(double latitude, double longitude, [String? name]) {
      final day = service.dayFor(date, latitude: latitude, longitude: longitude, city: name);
      return [...day.times.values, day.sunrise!, day.twilightEnd!, day.midnight!];
    }
    final jeddah = at(21.5, 39.17);
    // 44 km south of the centre, where the sun sets a minute later.
    for (final name in ['جدة', 'جدّة', 'محافظة جدة', 'مدينة جده']) {
      expect(at(21.11, 39.25, name), jeddah, reason: name);
    }
    expect(at(21.11, 39.25), isNot(jeddah));
    expect(at(21.2, 39.8, 'مكة'), at(21.426666, 39.831666));
    // A place of the same name far away keeps times of its own.
    expect(at(30.05, 31.23, 'جدة'), at(30.05, 31.23));
    // A village without a table follows the nearest city.
    expect(at(21.3, 39.2, 'قرية'), jeddah);
    for (final city in saudiCities) {
      expect(saudiCityNamed(city.name), city);
    }
    expect(saudiCityNamed('منطقة مكة المكرمة'), isNull);
  });

  test('the red twilight ends with the sun 17 degrees down, never after isha', () {
    String end(String name, DateTime date) {
      final place = city(name);
      final day = service.dayFor(date, latitude: place.latitude, longitude: place.longitude);
      expect(day.twilightEnd!.isAfter(day.timeFor(PrayerName.maghrib)), isTrue);
      expect(day.twilightEnd!.isAfter(day.timeFor(PrayerName.isha)), isFalse);
      final at = minute(day.twilightEnd!);
      return '${at ~/ 60}:${'${at % 60}'.padLeft(2, '0')}';
    }
    expect(end('جدة', DateTime(2026, 12, 20)), '19:01');
    expect(end('الرياض', DateTime(2026, 12, 20)), '18:26');
    expect(end('عرعر', DateTime(2026, 12, 20)), '18:40');
    // Past the adhan of isha the adhan is shown.
    expect(end('عرعر', DateTime(2027, 6, 21)), '20:53');
    for (final place in saudiCities) {
      for (var week = 0; week < 52; week++) {
        end(place.name, DateTime(2027, 1, 1 + week * 7));
      }
    }
  });

  test('isha waits two hours after maghrib in Ramadan only', () {
    Duration wait(DateTime date) {
      final day = service.dayFor(date, latitude: 21.5, longitude: 39.17);
      return day.timeFor(PrayerName.isha).difference(day.timeFor(PrayerName.maghrib));
    }
    expect(calendar.labelOf(DateTime(2027, 2, 8)), '1 رَمَضان 1448 هـ');
    expect(wait(DateTime(2027, 2, 7)), const Duration(minutes: 90));
    expect(wait(DateTime(2027, 2, 8)), const Duration(minutes: 120));
    expect(wait(DateTime(2027, 3, 8)), const Duration(minutes: 120));
    expect(wait(DateTime(2027, 3, 9)), const Duration(minutes: 90));
  });

  test('the times stay in order on every day and in every part of the world', () {
    for (final (latitude, longitude) in [
      (21.43, 39.83), (51.5, -.13), (64.1, -21.9), (78.2, 15.6), (-54.8, -68.3), (1.35, 103.8), (-36.8, 174.8),
    ]) {
      for (var offset = 0; offset < 366; offset++) {
        final date = DateTime(2027, 1, 1 + offset);
        final day = service.dayFor(date, latitude: latitude, longitude: longitude);
        final times = [
          day.timeFor(PrayerName.fajr), day.sunrise!, day.timeFor(PrayerName.dhuhr),
          day.timeFor(PrayerName.asr), day.timeFor(PrayerName.maghrib), day.timeFor(PrayerName.isha),
        ];
        for (var i = 1; i < times.length; i++) {
          expect(times[i].isAfter(times[i - 1]), isTrue, reason: '$latitude $date $times');
        }
      }
    }
  });

  test('Hijri dates are known for decades and never invented', () {
    expect(calendar.labelOf(DateTime(2026, 12, 17)), '8 رَجَب 1448 هـ');
    expect(calendar.dateOf(DateTime(2077, 11, 16)), (year: 1500, month: 12, day: 30));
    expect(calendar.dateOf(DateTime(2077, 11, 17)), isNull);
    expect(calendar.dateOf(DateTime(2023, 7, 18)), isNull);
  });
}
