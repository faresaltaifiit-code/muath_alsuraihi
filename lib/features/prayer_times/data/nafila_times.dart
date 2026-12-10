import '../../../core/services/prayer_times_service.dart';

/// Approximate safety margins around sunrise and solar noon, in minutes.
const duhaSafetyMargin = Duration(minutes: 15);

class NafilaTimes {
  const NafilaTimes({this.duhaStart, this.duhaEnd, this.lastThird, this.fajr});
  final DateTime? duhaStart, duhaEnd, lastThird, fajr;

  factory NafilaTimes.fromDays(PrayerDay today, PrayerDay? tomorrow) {
    final sunrise = today.sunrise;
    final start = sunrise?.add(duhaSafetyMargin);
    final end = today.timeFor(PrayerName.dhuhr).subtract(duhaSafetyMargin);
    final validDuha = start != null && start.isBefore(end);
    final maghrib = today.timeFor(PrayerName.maghrib);
    final fajr = tomorrow?.timeFor(PrayerName.fajr);
    final validNight = fajr != null && fajr.isAfter(maghrib);
    return NafilaTimes(
      duhaStart: validDuha ? start : null,
      duhaEnd: validDuha ? end : null,
      lastThird: validNight ? maghrib.add(Duration(microseconds: fajr.difference(maghrib).inMicroseconds * 2 ~/ 3)) : null,
      fajr: validNight ? fajr : null,
    );
  }
}
