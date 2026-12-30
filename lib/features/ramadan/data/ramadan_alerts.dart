import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/notification_plan.dart';
import '../../../core/services/prayer_times_service.dart';
import '../../../core/services/umm_al_qura.dart';
import '../../../core/utils/arabic_count.dart';

const ramadan = 9, _shawwal = 10;

/// The three switches of «ذكّرني», and the year whose zakat was given.
class RamadanAlerts {
  const RamadanAlerts({this.day = true, this.nights = true, this.eid = true, this.zakatGiven,
      this.beforeDawn = 45, this.beforeSunset = 10, this.portionAfter = PrayerName.asr});

  /// The meal before dawn, the supplication before sunset and the portion left.
  final bool day;

  /// The last ten nights.
  final bool nights;

  /// The zakat, the days of Eid and what comes after them.
  final bool eid;

  /// The Hijri year whose zakat al-fitr was given.
  final int? zakatGiven;

  /// The minutes chosen before dawn for the meal, and before sunset for the supplication.
  final int beforeDawn, beforeSunset;

  /// The prayer after which the portion left is told of.
  final PrayerName portionAfter;

  static const dawnChoices = [15, 20, 30, 45, 60, 90, 120];
  static const sunsetChoices = [5, 10, 15, 20, 30, 45, 60];
  static const portionChoices = [PrayerName.dhuhr, PrayerName.asr, PrayerName.maghrib, PrayerName.isha];

  static const _day = 'ramadan_alert_day', _nights = 'ramadan_alert_nights',
      _eid = 'ramadan_alert_eid', _zakat = 'zakat_fitr_given',
      _dawn = 'ramadan_before_dawn', _sunset = 'ramadan_before_sunset', _portion = 'ramadan_portion_after';

  static T _known<T>(List<T> choices, T? value, T usual) =>
      value != null && choices.contains(value) ? value : usual;

  static RamadanAlerts read(SharedPreferences prefs) => RamadanAlerts(
        day: prefs.getBool(_day) ?? true,
        nights: prefs.getBool(_nights) ?? true,
        eid: prefs.getBool(_eid) ?? true,
        zakatGiven: prefs.getInt(_zakat),
        beforeDawn: _known(dawnChoices, prefs.getInt(_dawn), 45),
        beforeSunset: _known(sunsetChoices, prefs.getInt(_sunset), 10),
        portionAfter: _known(portionChoices, PrayerName.values.asNameMap()[prefs.getString(_portion)], PrayerName.asr),
      );

  Future<void> write(SharedPreferences prefs) async {
    await prefs.setBool(_day, day);
    await prefs.setBool(_nights, nights);
    await prefs.setBool(_eid, eid);
    await prefs.setInt(_dawn, beforeDawn);
    await prefs.setInt(_sunset, beforeSunset);
    await prefs.setString(_portion, portionAfter.name);
    if (zakatGiven case final year?) {
      await prefs.setInt(_zakat, year);
    } else {
      await prefs.remove(_zakat);
    }
  }

  RamadanAlerts copyWith({bool? day, bool? nights, bool? eid,
          int? beforeDawn, int? beforeSunset, PrayerName? portionAfter}) =>
      RamadanAlerts(day: day ?? this.day, nights: nights ?? this.nights, eid: eid ?? this.eid,
          zakatGiven: zakatGiven, beforeDawn: beforeDawn ?? this.beforeDawn,
          beforeSunset: beforeSunset ?? this.beforeSunset, portionAfter: portionAfter ?? this.portionAfter);

  RamadanAlerts withZakat(int? year) => RamadanAlerts(day: day, nights: nights, eid: eid, zakatGiven: year,
      beforeDawn: beforeDawn, beforeSunset: beforeSunset, portionAfter: portionAfter);
}

const _pardon = 'اللَّهُمَّ إِنَّكَ عَفُوٌّ تُحِبُّ الْعَفْوَ فَاعْفُ عَنِّي';

/// What Ramadan and Eid are told of, four a day at most. [pagesLeft] is what is
/// left of the portion of the khatma today, then of each day after it.
///
/// Nobody knows before its evening whether Ramadan has thirty days. A day that
/// may be of Ramadan or of Eid is not told of as either, but «إن ثبت».
List<NotificationCandidate> ramadanCandidates({
  required List<PrayerDay> days,
  required HijriCalendar calendar,
  required RamadanAlerts alerts,
  required DateTime now,
  Map<PrayerName, Duration> iqamaDelays = const {},
  List<int> pagesLeft = const [],
}) {
  final result = <NotificationCandidate>[];
  final today = DateTime.utc(now.year, now.month, now.day);
  for (final prayers in days) {
    final date = prayers.date;
    final hijri = calendar.dateOf(date);
    if (hijri == null || (hijri.month != ramadan && hijri.month != _shawwal)) continue;
    final (:year, :month, :day) = hijri;
    void add(int id, DateTime time, String title, String body, {String page = 'open_mishkat'}) {
      if (!time.isAfter(now)) return;
      result.add(NotificationCandidate(id: 47000 + id, time: time, title: title, body: body,
          family: NotificationFamily.ramadan, payload: page));
    }

    final fromToday = DateTime.utc(date.year, date.month, date.day).difference(today).inDays;
    bool announced(int month) => calendar.announced.containsKey(HijriCalendar.monthKey(year, month));
    // The announcement of a day is known on that day.
    final sure = fromToday <= 0 || switch ((month, day)) {
      (ramadan, 1) => announced(ramadan) || calendar.lengthOf(year, ramadan - 1) == 30,
      (ramadan, 30) => announced(_shawwal),
      (_shawwal, 1) => announced(_shawwal) || calendar.lengthOf(year, ramadan) == 30,
      _ => true,
    };
    final zakat = alerts.eid && alerts.zakatGiven != year;
    void morning(int id) {
      if (!alerts.eid) return;
      const dates = 'كُل تمرات وترًا قبل خروجك.';
      add(id, prayers.timeFor(PrayerName.fajr).add(const Duration(minutes: 30)),
          sure ? 'صباح العيد' : 'صباح العيد إن ثبت',
          zakat ? 'أخرج زكاة الفطر قبل صلاة العيد، و$dates' : dates);
    }

    if (month == _shawwal) {
      if (day == 1) morning(200);
      if (alerts.eid && day % 7 == 2) {
        add(200 + day, DateTime(date.year, date.month, date.day, 21), 'شوال',
            'ابدأ قضاءك أو ست شوال.');
      }
      continue;
    }
    final id = (day - 1) * 4;
    if (!sure) {
      if (day == 30) morning(id);
      continue;
    }

    if (alerts.day) {
      add(id, prayers.timeFor(PrayerName.fajr).subtract(Duration(minutes: alerts.beforeDawn)),
          'السحور', 'تسحّروا فإن في السحور بركة.');
    }

    final left = alerts.day && fromToday >= 0 && fromToday < pagesLeft.length ? pagesLeft[fromToday] : 0;
    final words = [
      if (zakat && day == 27) 'جهّز زكاة الفطر، واحسب مقدارها لأسرتك.',
      if (zakat && day == 28) 'بدأ وقت جواز إخراج زكاة الفطر.',
      if (left > 0) 'بقي من وردك اليوم ${pagesCount(left)}.',
    ];
    if (words.isNotEmpty) {
      // The zakat alone keeps to the afternoon, whatever was chosen for the portion.
      final after = left > 0 ? alerts.portionAfter : PrayerName.asr;
      // The night prayer of Ramadan follows isha.
      final wait = after == PrayerName.isha ? const Duration(hours: 2)
          : prayers.iqamaWait(after, iqamaDelays) + const Duration(minutes: 30);
      add(id + 1, prayers.timeFor(after).add(wait),
          zakat && (day == 27 || day == 28) ? 'زكاة الفطر' : 'ورد اليوم', words.join(' '),
          page: zakat && (day == 27 || day == 28) ? 'open_mishkat' : 'open_khatma');
    }

    final sunset = prayers.timeFor(PrayerName.maghrib);
    if (alerts.nights && day == 20) {
      add(id + 2, sunset.subtract(const Duration(minutes: 30)), 'العشر الأواخر',
          'الليلة تبدأ العشر، ويدخل المعتكف معتكفه.');
    } else if (alerts.day) {
      add(id + 2, sunset.subtract(Duration(minutes: alerts.beforeSunset)), 'قبل الإفطار',
          'دعوة قبل الإفطار، لا تنسَ والديك.');
    }

    final evening = prayers.timeFor(PrayerName.isha);
    final longer = calendar.lengthOf(year, ramadan) == 30;
    if (day == 30 || day == 29 && !(longer && announced(_shawwal))) {
      if (alerts.eid) {
        final known = day == 30 || announced(_shawwal);
        add(id + 3, evening.add(const Duration(minutes: 30)),
            known ? 'ليلة العيد' : 'ليلة العيد إن ثبتت الرؤية',
            'أحيوا سنة التكبير.${zakat ? ' ودخل وقت زكاة الفطر.' : ''}');
      }
    } else if (alerts.nights && day >= 20) {
      final night = day + 1;
      add(id + 3, evening.add(const Duration(minutes: 90)),
          'ليلة $night${night.isOdd ? '، من ليالي الوتر' : ' من رمضان'}', 'تحرَّ ليلة القدر: $_pardon');
    }
  }
  return result;
}
