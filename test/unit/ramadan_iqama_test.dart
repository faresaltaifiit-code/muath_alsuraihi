import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/adhan_content.dart';
import 'package:muath_alsuraihi/core/services/hijri_announcements.dart';
import 'package:muath_alsuraihi/core/services/notification_plan.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/core/services/umm_al_qura.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Silent extends HijriAnnouncements {
  @override
  Future<HijriCalendar?> refresh(HijriCalendar calendar, DateTime now) async => null;
}

class _Notifications extends PrayerNotificationsService {
  Map<PrayerName, Duration>? chosen;
  @override
  Future<List<NotificationCandidate>> reconcileCalendar({required List<PrayerDay> prayerDays, required List<PrayerDay> calendarDays, required bool completeCalendar, required bool alertsEnabled, required Map<PrayerName, Duration> iqamaDelays, PrayerAlert Function(PrayerName, DateTime)? alertFor, required int preAdhanReminderMinutes}) async {
    chosen = iqamaDelays;
    return [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PrayerDay day(DateTime date, [HijriCalendar calendar = const HijriCalendar()]) =>
      const PrayerTimesService().dayFor(date, latitude: 21.5, longitude: 39.17, calendar: calendar);
  List<int> waits(PrayerDay day) => [for (final prayer in PrayerName.values) day.iqamaWait(prayer).inMinutes];
  const usual = [25, 20, 20, 10, 20], fasting = [15, 20, 20, 10, 15];

  Future<PrayerTimesProvider> provider(DateTime now, [Map<String, Object> saved = const {}, _Notifications? notifications]) async {
    SharedPreferences.setMockInitialValues({'prayer_latitude': 21.5, 'prayer_longitude': 39.17, 'prayer_alerts_enabled': true, ...saved});
    final result = PrayerTimesProvider(notificationsService: notifications ?? _Notifications(), clock: () => now, announcements: _Silent());
    addTearDown(result.dispose);
    await result.load();
    return result;
  }
  List<int> shown(PrayerTimesProvider prayers) => [for (final prayer in PrayerName.values) prayers.iqamaDelayMinutesFor(prayer)];

  test('fajr and isha wait a quarter of an hour in Ramadan alone', () {
    expect(waits(day(DateTime(2027, 2, 7))), usual);
    expect(waits(day(DateTime(2027, 2, 8))), fasting);
    expect(waits(day(DateTime(2027, 3, 8))), fasting);
    expect(waits(day(DateTime(2027, 3, 9))), usual);
    final early = HijriCalendar({HijriCalendar.monthKey(1448, 9): -1});
    expect(waits(day(DateTime(2027, 2, 7), early)), fasting);
    final late = HijriCalendar({HijriCalendar.monthKey(1448, 10): 1});
    expect(waits(day(DateTime(2027, 3, 9), late)), fasting);
  });

  test('the notification of the iqama follows each day', () {
    final days = [day(DateTime(2027, 3, 8)), day(DateTime(2027, 3, 9))];
    List<DateTime> times(Map<PrayerName, Duration> chosen) => buildPrayerCandidates(
      days: days, iqamaDelays: chosen, preAdhanReminderMinutes: 0, firstOffset: 60, firstEnabled: false,
      firstId: 1, limit: 1000, now: DateTime(2027, 3, 7), stableCalendarIds: true).map((item) => item.time).toList();
    bool has(List<DateTime> all, DateTime time) => all.any((item) => item.isAtSameMomentAs(time));
    DateTime isha(int index, int minutes) => days[index].timeFor(PrayerName.isha).add(Duration(minutes: minutes));
    final plain = times(const {});
    expect([has(plain, isha(0, 15)), has(plain, isha(0, 20)), has(plain, isha(1, 20)), has(plain, isha(1, 15))], [true, false, true, false]);
    final own = times(const {PrayerName.isha: Duration(minutes: 30)});
    expect([has(own, isha(0, 30)), has(own, isha(1, 30)), has(own, isha(0, 15))], [true, true, false]);
  });

  test('the page and the widget follow the day, and the eve looks to tomorrow', () async {
    expect(shown(await provider(DateTime(2027, 2, 9, 9))), fasting);
    final eve = await provider(DateTime(2027, 2, 7, 23));
    expect(shown(eve), usual);
    expect(eve.iqamaDelayFor(PrayerName.fajr, eve.tomorrow), const Duration(minutes: 15));
    final rows = PrayerTimesProvider.widgetTimes([eve.today!, eve.tomorrow!], eve.iqamaDelayFor);
    double wait(Map<String, Object> row) => ((row['iqama']! as double) - (row['adhan']! as double)) / 60;
    expect([for (final row in rows) if (row['name'] == PrayerName.isha.arabicName) wait(row)], [20, 15]);
  });

  test('the wait the listener chose stays in Ramadan', () async {
    final notifications = _Notifications();
    final prayers = await provider(DateTime(2027, 2, 9, 9), {
      // Saved by an earlier version: one changed, the others as they were.
      'prayer_iqama_delay_minutes_fajr': 30, 'prayer_iqama_delay_minutes_dhuhr': 20,
      'prayer_iqama_delay_minutes_isha': 20,
    }, notifications);
    expect(shown(prayers), [30, 20, 20, 10, 15]);
    await prayers.refreshPrayerTimes();
    expect(notifications.chosen, {PrayerName.fajr: const Duration(minutes: 30)});
    // Twenty chosen in Ramadan is a choice, also after a new start.
    await prayers.setIqamaDelays({PrayerName.fajr: 30, PrayerName.dhuhr: 20, PrayerName.asr: 20, PrayerName.maghrib: 10, PrayerName.isha: 20});
    expect(shown(prayers), [30, 20, 20, 10, 20]);
    await prayers.load();
    expect(shown(prayers), [30, 20, 20, 10, 20]);
  });

  test('saving without a change chooses nothing', () async {
    final prayers = await provider(DateTime(2027, 2, 9, 9));
    await prayers.setIqamaDelays({for (final prayer in PrayerName.values) prayer: prayers.iqamaDelayMinutesFor(prayer)});
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getKeys().where((key) => key.startsWith('prayer_iqama_delay')), isEmpty);
    expect(waits(day(DateTime(2027, 3, 9))), usual);
  });
}
