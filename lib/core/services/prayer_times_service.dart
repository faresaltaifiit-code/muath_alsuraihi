import 'dart:convert';

import 'package:http/http.dart' as http;

enum PrayerName { fajr, dhuhr, asr, maghrib, isha }

extension PrayerNameText on PrayerName {
  String get arabicName => switch (this) {
        PrayerName.fajr => 'الفجر',
        PrayerName.dhuhr => 'الظهر',
        PrayerName.asr => 'العصر',
        PrayerName.maghrib => 'المغرب',
        PrayerName.isha => 'العشاء',
      };

  /// The approximate defaults shown until the listener chooses the timings
  /// used by their own mosque.
  Duration get defaultIqamaDelay => switch (this) {
        PrayerName.fajr => const Duration(minutes: 25),
        PrayerName.dhuhr ||
        PrayerName.asr ||
        PrayerName.isha =>
          const Duration(minutes: 20),
        PrayerName.maghrib => const Duration(minutes: 10),
      };

  /// Kept for callers that need the app-wide approximate defaults.
  Duration get iqamaDelay => defaultIqamaDelay;
}

class PrayerDay {
  const PrayerDay({
    required this.date,
    required this.times,
    this.hijriDate,
    this.sunrise,
  });

  final DateTime date;
  final String? hijriDate;
  final DateTime? sunrise;
  final Map<PrayerName, DateTime> times;

  DateTime timeFor(PrayerName prayer) => times[prayer]!;

  Map<String, Object?> toJson() => {
        'date': [date.year, date.month, date.day],
        'hijri': hijriDate,
        'sunrise': sunrise?.millisecondsSinceEpoch,
        for (final entry in times.entries)
          entry.key.name: entry.value.millisecondsSinceEpoch,
      };

  factory PrayerDay.fromJson(Map<String, dynamic> json) {
    DateTime at(Object? value) => DateTime.fromMillisecondsSinceEpoch(value as int);
    final date = (json['date'] as List).cast<int>();
    return PrayerDay(
      date: DateTime(date[0], date[1], date[2]),
      hijriDate: json['hijri'] as String?,
      sunrise: json['sunrise'] == null ? null : at(json['sunrise']),
      times: {for (final prayer in PrayerName.values) prayer: at(json[prayer.name])},
    );
  }
}

class PrayerTimesService {
  PrayerTimesService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Fetches a whole month in one request so it can be used without internet.
  ///
  /// Two decimals (about one kilometre) are enough for prayer times, so the
  /// exact location never leaves the device.
  ///
  /// No method is named, so the service uses the authority of the country:
  /// Umm al-Qura in Saudi Arabia, and the local one elsewhere.
  Future<List<PrayerDay>> fetchMonth({
    required int year,
    required int month,
    required double latitude,
    required double longitude,
  }) async {
    final uri = Uri.https('api.aladhan.com', '/v1/calendar/$year/$month', {
      'latitude': latitude.toStringAsFixed(2),
      'longitude': longitude.toStringAsFixed(2),
      'school': '0',
      'calendarMethod': 'UAQ',
      'iso8601': 'true',
    });
    final response =
        await _client.get(uri).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw StateError('تعذر جلب مواقيت الصلاة الآن.');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final data = body is Map ? body['data'] : null;
    if (data is! List || data.isEmpty) {
      throw StateError('بيانات المواقيت غير مكتملة.');
    }
    return [for (final day in data) _parseDay(day as Map<String, dynamic>)];
  }

  PrayerDay _parseDay(Map<String, dynamic> data) {
    final timings = data['timings'] as Map<String, dynamic>;
    final dateInfo = data['date'] as Map<String, dynamic>;
    final gregorian = RegExp(r'^(\d{2})-(\d{2})-(\d{4})$')
        .firstMatch('${(dateInfo['gregorian'] as Map)['date']}');
    if (gregorian == null) throw StateError('تعذر قراءة تاريخ المواقيت.');

    // Each value carries the city's own UTC offset. Keeping the exact instant
    // stays correct when the phone changes its time zone.
    DateTime parse(String key) => DateTime.parse('${timings[key]}').toLocal();

    final hijri = dateInfo['hijri'];
    String? hijriDate;
    if (hijri is Map) {
      final month = hijri['month'];
      final day = int.tryParse('${hijri['day']}');
      final year = int.tryParse('${hijri['year']}');
      final name = month is Map ? month['ar'] : null;

      if (day != null && day >= 1 && day <= 30 &&
          year != null && year > 0 &&
          name is String && name.trim().isNotEmpty) {
        hijriDate = '$day $name $year هـ';
      }
    }

    final maghrib = parse('Maghrib');
    var isha = parse('Isha');
    if (isha.isBefore(maghrib)) isha = isha.add(const Duration(days: 1));
    return PrayerDay(
      date: DateTime(int.parse(gregorian.group(3)!), int.parse(gregorian.group(2)!), int.parse(gregorian.group(1)!)),
      hijriDate: hijriDate,
      sunrise: timings['Sunrise'] == null ? null : parse('Sunrise'),
      times: {
        PrayerName.fajr: parse('Fajr'),
        PrayerName.dhuhr: parse('Dhuhr'),
        PrayerName.asr: parse('Asr'),
        PrayerName.maghrib: maghrib,
        PrayerName.isha: isha,
      },
    );
  }
}
