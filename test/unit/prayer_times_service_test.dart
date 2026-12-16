import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';

Map<String, Object?> _day({String isha = '2027-02-22T20:25:00+03:00'}) => {
      'timings': {
        'Fajr': '2027-02-22T05:32:00+03:00',
        'Sunrise': '2027-02-22T06:49:00+03:00',
        'Dhuhr': '2027-02-22T12:36:00+03:00',
        'Asr': '2027-02-22T15:54:00+03:00',
        'Maghrib': '2027-02-22T18:25:00+03:00',
        'Isha': isha,
      },
      'date': {
        'gregorian': {'date': '22-02-2027'},
        'hijri': {'day': '15', 'month': {'ar': 'رمضان'}, 'year': '1448'},
      },
    };

void main() {
  Future<List<PrayerDay>> fetch(Object? data, {void Function(Uri)? onRequest, int status = 200}) =>
      PrayerTimesService(client: MockClient((request) async {
        onRequest?.call(request.url);
        return http.Response.bytes(utf8.encode(jsonEncode({'data': data})), status);
      })).fetchMonth(year: 2027, month: 2, latitude: 21.48581234, longitude: 39.19254321);

  test('lets the service use the method of the country and sends only an approximate location', () async {
    late Uri uri;
    await fetch([_day()], onRequest: (value) => uri = value);
    expect(uri.path, '/v1/calendar/2027/2');
    expect(uri.queryParameters, {
      'latitude': '21.49', 'longitude': '39.19', 'school': '0',
      'calendarMethod': 'UAQ', 'iso8601': 'true',
    });
  });

  test('reads exact instants and the Umm al-Qura Hijri date', () async {
    final day = (await fetch([_day()])).single;
    expect(day.date, DateTime(2027, 2, 22));
    expect(day.hijriDate, '15 رمضان 1448 هـ');
    // Independent of the time zone of the machine running the test.
    expect(day.timeFor(PrayerName.fajr).toUtc(), DateTime.utc(2027, 2, 22, 2, 32));
    expect(day.timeFor(PrayerName.isha).toUtc(), DateTime.utc(2027, 2, 22, 17, 25));
    expect(day.sunrise!.toUtc(), DateTime.utc(2027, 2, 22, 3, 49));
    expect(PrayerName.maghrib.iqamaDelay, const Duration(minutes: 10));
  });

  test('an isha after midnight belongs to the following day', () async {
    final day = (await fetch([_day(isha: '2027-02-22T00:10:00+03:00')])).single;
    expect(day.timeFor(PrayerName.isha).isAfter(day.timeFor(PrayerName.maghrib)), isTrue);
  });

  test('a saved day is restored unchanged', () async {
    final day = (await fetch([_day()])).single;
    final restored = PrayerDay.fromJson(jsonDecode(jsonEncode(day.toJson())) as Map<String, dynamic>);
    expect(restored.date, day.date);
    expect(restored.hijriDate, day.hijriDate);
    expect(restored.sunrise, day.sunrise);
    expect(restored.times, day.times);
  });

  test('incomplete answers are rejected', () async {
    await expectLater(fetch(null), throwsA(anything));
    await expectLater(fetch(const []), throwsA(anything));
    await expectLater(fetch([_day()], status: 500), throwsA(anything));
    await expectLater(fetch([_day(isha: 'x')]), throwsA(anything));
  });
}
