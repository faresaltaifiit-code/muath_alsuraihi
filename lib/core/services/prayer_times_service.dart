import 'dart:math' as math;

import '../constants/saudi_cities.dart';
import 'umm_al_qura.dart';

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
    this.twilightEnd,
    this.midnight,
  });

  final DateTime date;
  final String? hijriDate;
  final DateTime? sunrise;

  /// When the red twilight is gone, and with it the time of maghrib.
  final DateTime? twilightEnd;

  /// Halfway from this maghrib to the next fajr, not twelve o'clock.
  final DateTime? midnight;
  final Map<PrayerName, DateTime> times;

  DateTime timeFor(PrayerName prayer) => times[prayer]!;
}

/// The Umm al-Qura times of any day and place, worked out on the device. No
/// server and no connection is involved, so nothing can keep them from showing.
class PrayerTimesService {
  const PrayerTimesService();

  /// A mosque follows the table of its city, not of its own street. Within this
  /// distance of a city its times are used, so the app agrees with the adhan.
  static const _cityRangeKilometres = 30.0;

  PrayerDay dayFor(DateTime date, {
    required double latitude,
    required double longitude,
    HijriCalendar calendar = const HijriCalendar(),
  }) {
    final place = _tablePoint(latitude, longitude);
    final times = ummAlQuraTimes(date, place.latitude, place.longitude,
        ramadan: calendar.dateOf(date)?.month == 9);
    final nextFajr = ummAlQuraTimes(DateTime(date.year, date.month, date.day + 1),
        place.latitude, place.longitude, ramadan: false).fajr;
    return PrayerDay(
      date: DateTime(date.year, date.month, date.day),
      hijriDate: calendar.labelOf(date),
      sunrise: times.sunrise,
      twilightEnd: times.maghrib.add(maghribLength),
      midnight: times.maghrib.add(nextFajr.difference(times.maghrib) ~/ 2),
      times: {
        PrayerName.fajr: times.fajr,
        PrayerName.dhuhr: times.dhuhr,
        PrayerName.asr: times.asr,
        PrayerName.maghrib: times.maghrib,
        PrayerName.isha: times.isha,
      },
    );
  }

  static ({double latitude, double longitude}) _tablePoint(double latitude, double longitude) {
    var nearest = (latitude: latitude, longitude: longitude);
    var range = _cityRangeKilometres;
    for (final city in saudiCities) {
      final north = (city.latitude - latitude) * 111.2;
      final east = (city.longitude - longitude) * 111.2 * math.cos(latitude * math.pi / 180);
      final distance = math.sqrt(north * north + east * east);
      if (distance < range) {
        range = distance;
        nearest = (latitude: city.latitude, longitude: city.longitude);
      }
    }
    return nearest;
  }
}
