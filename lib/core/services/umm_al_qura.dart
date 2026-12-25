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
  DateTime twilightEnd,
  DateTime isha,
});

/// The times of the civil day [date] at a place, as exact instants.
/// Isha waits longer in [ramadan].
UmmAlQuraTimes ummAlQuraTimes(DateTime date, double latitude, double longitude,
    {required bool ramadan}) {
  final midnight = DateTime.utc(date.year, date.month, date.day);
  final day = midnight.millisecondsSinceEpoch / 86400000 + 2440587.5 - longitude / 360;
  // Beyond this the sun may not rise or set at all, so the nearest place where
  // it does is followed.
  final lat = latitude.clamp(-65.0, 65.0);
  // Minutes after midnight UTC.
  final noon = (12 - _sun(day + .5).equationOfTime - longitude / 15) * 60;

  double side(double declination, double angle) => _hourAngle(angle, lat, declination) * 60;
  double horizon(double part, int sign, [double angle = .833]) {
    final sun = _sun(day + part);
    return (12 - sun.equationOfTime - longitude / 15) * 60 + sign * side(sun.declination, angle);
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
  // The far north in summer keeps some light all night, and the twilight there
  // and in the north of the Kingdom can outlast the adhan of isha, which ends it.
  final dark = horizon(.8, 1, _twilightAngle);
  final isha = sunset + _ishaWait;
  return (
    fajr: at(fajr.ceil()),
    sunrise: at(sunrise.floor()),
    dhuhr: at(noon.ceil()),
    asr: at(asr.ceil()),
    maghrib: at(sunset),
    twilightEnd: at(dark.isNaN ? isha : math.min(dark.ceil(), isha)),
    isha: at(isha + (ramadan ? 30 : 0)),
  );
}

const _fajrAngle = 18.5;

/// How deep the sun is when the red twilight is gone, and with it the time of
/// maghrib. The Islamic Fiqh Council of the Muslim World League names 17 for
/// the red twilight; at 18 the white one is gone too.
const _twilightAngle = 17.0;

/// Minutes from maghrib to the isha of Umm al-Qura, half an hour more in Ramadan.
const _ishaWait = 90;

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

/// The Umm al-Qura calendar, with the months that were announced on another day.
///
/// The calendar is printed years ahead, while Ramadan and the two Eids follow
/// the sighting of the moon, which at times falls a day apart from it.
class HijriCalendar {
  const HijriCalendar([this.announced = const {}]);

  /// How many days late (1) or early (-1) a month of [monthKey] was announced.
  final Map<int, int> announced;

  static int monthKey(int year, int month) => (year - 1445) * 12 + month - 1;

  /// The printed first day of a month, or null outside the years known.
  static DateTime? printedStart(int year, int month) {
    final key = monthKey(year, month);
    if (key < 0 || key >= _hijriYears.length * 12) return null;
    var days = 0;
    for (var index = 0; index < key; index++) {
      days += _printedLength(index);
    }
    final start = _hijriStart.add(Duration(days: days));
    return DateTime(start.year, start.month, start.day);
  }

  static int _printedLength(int key) => 29 + (_hijriYears[key ~/ 12] >> key % 12 & 1);

  /// The date of a civil day, or null outside the years known.
  HijriDate? dateOf(DateTime date) {
    final day = DateTime.utc(date.year, date.month, date.day).difference(_hijriStart).inDays;
    if (day < 0) return null;
    var printed = 0, start = 0;
    for (var key = 0; key < _hijriYears.length * 12; key++) {
      printed += _printedLength(key);
      // A month has twenty-nine days or thirty, whatever was announced. One
      // that began late may so delay the next one too.
      final next = (printed + (announced[key + 1] ?? 0)).clamp(start + 29, start + 30);
      if (day < next) return (year: 1445 + key ~/ 12, month: key % 12 + 1, day: day - start + 1);
      start = next;
    }
    return null;
  }

  /// The first day of a month as it was announced, or as printed until then.
  /// Null outside the years known.
  DateTime? startOf(int year, int month) {
    final printed = printedStart(year, month);
    if (printed == null) return null;
    for (final shift in const [0, 1, -1, 2, -2]) {
      final day = DateTime(printed.year, printed.month, printed.day + shift);
      if (dateOf(day) == (year: year, month: month, day: 1)) return day;
    }
    return null;
  }

  /// Twenty-nine or thirty.
  int? lengthOf(int year, int month) {
    final first = startOf(year, month);
    if (first == null) return null;
    return dateOf(DateTime(first.year, first.month, first.day + 29))?.month == month ? 30 : 29;
  }

  /// The days left to the next [day] of [month], none on the day itself.
  int? daysTo(DateTime from, int month, int day) {
    for (var days = 0; days <= 385; days++) {
      final date = dateOf(DateTime(from.year, from.month, from.day + days));
      if (date == null) return null;
      if (date.month == month && date.day == day) return days;
    }
    return null;
  }

  /// «رجب», without its vowels.
  static String monthName(int month) => _plainMonth(month);

  static String _plainMonth(int month) =>
      _hijriMonths[month - 1].replaceAll(RegExp('[\u064B-\u0652]'), '');

  /// «24 رجب».
  String? dayMonthOf(DateTime date) {
    final hijri = dateOf(date);
    return hijri == null ? null : '${hijri.day} ${_plainMonth(hijri.month)}';
  }

  /// «رجب 1448 هـ».
  String? monthOf(DateTime date) {
    final hijri = dateOf(date);
    return hijri == null ? null : '${_plainMonth(hijri.month)} ${hijri.year} هـ';
  }

  String? labelOf(DateTime date) {
    final hijri = dateOf(date);
    return hijri == null
        ? null
        : '${hijri.day} ${_hijriMonths[hijri.month - 1]} ${hijri.year} هـ';
  }
}
