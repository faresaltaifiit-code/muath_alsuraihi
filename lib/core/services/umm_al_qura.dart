import 'dart:math' as math;

// Prayer times and Hijri dates of the Umm al-Qura calendar, worked out on the
// device. The sun follows Jean Meeus, "Astronomical Algorithms". The moment of
// the day each prayer is sampled at, and the rounding, were calibrated against
// the official tables by sultan-algarbi/umm-alqura-prayer-times (MIT License,
// Copyright (c) 2026 Ihsan).

typedef UmmAlQuraTimes = ({
  DateTime fajr,
  DateTime sunrise,
  DateTime dhuhr,
  DateTime asr,
  DateTime maghrib,
  DateTime isha,
});

/// The times of the civil day [date] at a place, as exact instants.
UmmAlQuraTimes ummAlQuraTimes(DateTime date, double latitude, double longitude) {
  final midnight = DateTime.utc(date.year, date.month, date.day);
  final day = midnight.millisecondsSinceEpoch / 86400000 + 2440587.5 - longitude / 360;
  // Beyond this the sun may not rise or set at all, so the nearest place where
  // it does is followed.
  final lat = latitude.clamp(-65.0, 65.0);
  // Minutes after midnight UTC.
  final noon = (12 - _sun(day + .5).equationOfTime - longitude / 15) * 60;

  double side(double declination, double angle) => _hourAngle(angle, lat, declination) * 60;
  double horizon(double part, int sign) {
    final sun = _sun(day + part);
    return (12 - sun.equationOfTime - longitude / 15) * 60 + sign * side(sun.declination, .833);
  }

  final sunrise = horizon(.25, -1);
  final maghrib = horizon(.75, 1);
  final end = _sun(day + 1).declination;
  // In the short nights of the far north the sun never goes this deep, or only
  // just. Fajr then keeps its share of the night, as is usual there.
  final earliest = sunrise - (1440 - (maghrib - sunrise)) * _fajrAngle / 60;
  final deep = noon - side(end, _fajrAngle);
  final fajr = deep.isNaN ? earliest : math.max(deep, earliest);
  final shadow = math.tan(_radians((lat - end).abs()));
  final asr = noon + side(end, -_degrees(math.atan(1 / (1 + shadow))));

  // As the official tables: an adhan is never early, and sunrise never late.
  DateTime at(int minutes) => midnight.add(Duration(minutes: minutes)).toLocal();
  final sunset = maghrib.ceil();
  return (
    fajr: at(fajr.ceil()),
    sunrise: at(sunrise.floor()),
    dhuhr: at(noon.ceil()),
    asr: at(asr.ceil()),
    maghrib: at(sunset),
    isha: at(sunset + (hijriDateOf(date)?.month == 9 ? 120 : 90)),
  );
}

const _fajrAngle = 18.5;

double _radians(double degrees) => degrees * math.pi / 180;
double _degrees(double radians) => radians * 180 / math.pi;

/// Hours between noon and the sun standing [angle] degrees below the horizon.
double _hourAngle(double angle, double latitude, double declination) {
  final lat = _radians(latitude), dec = _radians(declination);
  final cos = (-math.sin(_radians(angle)) - math.sin(dec) * math.sin(lat)) /
      (math.cos(dec) * math.cos(lat));
  return cos < -1 || cos > 1 ? double.nan : _degrees(math.acos(cos)) / 15;
}

/// Declination in degrees and equation of time in hours at a Julian day.
({double declination, double equationOfTime}) _sun(double julianDay) {
  final t = (julianDay - 2451545) / 36525;
  double sin(double degrees) => math.sin(_radians(degrees));
  double cos(double degrees) => math.cos(_radians(degrees));
  final mean = (280.4664567 + 36000.76983 * t + .0003032 * t * t) % 360;
  final moon = (218.3165 + 481267.8813 * t) % 360;
  final node = (125.04452 - 1934.136261 * t + .0020708 * t * t + t * t * t / 450000) % 360;
  final anomaly = (357.52911 + 35999.05029 * t - .0001537 * t * t) % 360;
  final centre = (1.914602 - .004817 * t - .000014 * t * t) * sin(anomaly) +
      (.019993 - .000101 * t) * sin(2 * anomaly) +
      .000289 * sin(3 * anomaly);
  final omega = 125.04 - 1934.136 * t;
  final longitude = mean + centre - .00569 - .00478 * sin(omega);
  final obliquity = 23.439291 - .013004167 * t - .0000001639 * t * t +
      .0000005036 * t * t * t + .00256 * cos(omega);
  final ascension = _degrees(math.atan2(cos(obliquity) * sin(longitude), cos(longitude)));
  final nutation = (-17.2 * sin(node) - 1.32 * sin(2 * mean) -
          .23 * sin(2 * moon) + .21 * sin(2 * node)) / 3600;
  var equation = mean - .0057183 - ascension + nutation * cos(obliquity);
  equation -= 360 * (equation / 360).round();
  return (
    declination: _degrees(math.asin(sin(obliquity) * sin(longitude))),
    equationOfTime: equation / 15,
  );
}

typedef HijriDate = ({int year, int month, int day});

const _hijriMonths = [
  'مُحَرَّم', 'صَفَر', 'رَبيع الأوّل', 'رَبيع الثاني', 'جُمادى الأولى', 'جُمادى الآخرة',
  'رَجَب', 'شَعْبان', 'رَمَضان', 'شَوّال', 'ذوالقعدة', 'ذوالحجة',
];

/// 1 Muharram 1445. One number for each year from there, to the end of 1500:
/// the bit of a month is set when that month has thirty days.
final _hijriStart = DateTime.utc(2023, 7, 19);
const _hijriYears = [
  0x92E, 0x26E, 0x55D, 0xADA, 0x6D4, 0x6A5, 0xB27, 0xA4D, 0x4AD,
  0x56D, 0xB5A, 0x754, 0xF49, 0xE92, 0xD26, 0xA56, 0x356, 0x6B5,
  0xBAA, 0xB92, 0xB25, 0x68B, 0xA9B, 0x55A, 0xADA, 0x5B4, 0xDA9,
  0xB52, 0xA9A, 0x536, 0x276, 0x575, 0xAF2, 0x6D4, 0x6A9, 0x555,
  0x2AD, 0x4BD, 0x9BA, 0x574, 0xB69, 0xB52, 0xA95, 0x52D, 0xA5D,
  0x4DA, 0xAD9, 0x6B2, 0xE95, 0xE2A, 0xC96, 0x92E, 0xAAD, 0x56A,
  0xD65, 0xD4A,
];

/// The Umm al-Qura date of a civil day, or null outside the years known.
HijriDate? hijriDateOf(DateTime date) {
  var days = DateTime.utc(date.year, date.month, date.day).difference(_hijriStart).inDays;
  if (days < 0) return null;
  for (final (index, months) in _hijriYears.indexed) {
    for (var month = 0; month < 12; month++) {
      final length = 29 + (months >> month & 1);
      if (days < length) return (year: 1445 + index, month: month + 1, day: days + 1);
      days -= length;
    }
  }
  return null;
}

String? hijriLabelOf(DateTime date) {
  final hijri = hijriDateOf(date);
  return hijri == null
      ? null
      : '${hijri.day} ${_hijriMonths[hijri.month - 1]} ${hijri.year} هـ';
}
