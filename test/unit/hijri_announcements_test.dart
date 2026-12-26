import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:muath_alsuraihi/core/constants/adhan_content.dart';
import 'package:muath_alsuraihi/core/services/hijri_announcements.dart';
import 'package:muath_alsuraihi/core/services/notification_plan.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/core/services/umm_al_qura.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Answers like the service, with the starts of [announced] and the printed
/// calendar for every other month.
MockClient _service(Map<String, String> announced, {List<Uri>? asked}) => MockClient((request) async {
  asked?.add(request.url);
  final name = request.url.pathSegments.last;
  final [_, month, year] = name.split('-').map(int.parse).toList();
  final printed = HijriCalendar.printedStart(year, month)!;
  String two(int value) => '$value'.padLeft(2, '0');
  return http.Response(jsonEncode({'data': {
    'hijri': {'year': '$year', 'month': {'number': month}},
    'gregorian': {'date': announced[name] ?? '${two(printed.day)}-${two(printed.month)}-${printed.year}'},
  }}), 200);
});

class _Notifications extends PrayerNotificationsService {
  final isha = <DateTime>[];
  @override
  Future<List<NotificationCandidate>> reconcileCalendar({required List<PrayerDay> prayerDays, required List<PrayerDay> calendarDays, required bool completeCalendar, required bool alertsEnabled, required Map<PrayerName, Duration> iqamaDelays, PrayerAlert Function(PrayerName, DateTime)? alertFor, required int preAdhanReminderMinutes}) async {
    isha.add(prayerDays.first.timeFor(PrayerName.isha));
    return [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  const printed = HijriCalendar();
  final ramadan = HijriCalendar.monthKey(1448, 9);

  test('printed starts are those of the Umm al-Qura calendar', () {
    expect(HijriCalendar.printedStart(1448, 9), DateTime(2027, 2, 8));
    expect(HijriCalendar.printedStart(1445, 1), DateTime(2023, 7, 19));
    expect(HijriCalendar.printedStart(1501, 1), isNull);
  });

  test('every month keeps twenty-nine or thirty days whatever is announced', () {
    for (final shift in [-1, 1]) {
      for (var key = 1; key < 120; key++) {
        final calendar = HijriCalendar({key: shift});
        var length = 0;
        HijriDate? before;
        for (var offset = 0; offset < 3600; offset += 1) {
          final date = calendar.dateOf(DateTime(2023, 7, 19 + offset))!;
          if (before != null && date.month != before.month) {
            expect(length, inInclusiveRange(29, 30), reason: '$key $shift $before');
            length = 0;
          }
          length++;
          expect(date.day, length);
          before = date;
        }
      }
    }
  });

  test('Ramadan moves with its announcement, and the wait for Isha with it', () {
    // Sha'ban 1447 is printed with twenty-nine days, so Ramadan can be late.
    final late = HijriCalendar({HijriCalendar.monthKey(1447, 9): 1});
    expect(printed.labelOf(DateTime(2026, 2, 18)), '1 رَمَضان 1447 هـ');
    expect(late.labelOf(DateTime(2026, 2, 18)), '30 شَعْبان 1447 هـ');
    expect(late.labelOf(DateTime(2026, 2, 19)), '1 رَمَضان 1447 هـ');
    // Sha'ban 1448 is printed with thirty, so it can only be early.
    final early = HijriCalendar({ramadan: -1});
    final eve = DateTime(2027, 2, 7);
    expect(early.labelOf(eve), '1 رَمَضان 1448 هـ');
    expect(HijriCalendar({ramadan: 1}).labelOf(DateTime(2027, 2, 8)), '1 رَمَضان 1448 هـ');
    Duration wait(HijriCalendar calendar) {
      final day = const PrayerTimesService().dayFor(eve, latitude: 21.5, longitude: 39.17, calendar: calendar);
      return day.timeFor(PrayerName.isha).difference(day.timeFor(PrayerName.maghrib));
    }
    expect(wait(printed), const Duration(minutes: 90));
    expect(wait(early), const Duration(minutes: 120));
  });

  test('an announcement is followed, kept, and taken back', () async {
    final asked = <Uri>[];
    final now = DateTime(2027, 2, 5, 20);
    final announcements = HijriAnnouncements(
        client: _service({'01-09-1448': '07-02-2027'}, asked: asked));
    final corrected = await announcements.refresh(printed, now);
    expect(corrected!.announced, {ramadan: -1});
    expect(asked.map((url) => url.path), ['/v1/hToG/01-08-1448', '/v1/hToG/01-09-1448']);
    // Nothing about the listener leaves the phone.
    expect(asked.map((url) => url.query).toSet(), {'calendarMethod=HJCoSA'});
    expect((await HijriAnnouncements().saved()).announced, {ramadan: -1});
    // Not again within the hour.
    expect(await announcements.refresh(corrected, now.add(const Duration(minutes: 5))), isNull);
    expect(asked, hasLength(2));
    final back = await HijriAnnouncements(client: _service({})).refresh(corrected, now);
    expect(back!.announced, isEmpty);
  });

  test('the widget of the date follows the announcement', () {
    final eve = DateTime(2027, 2, 7);
    final plain = PrayerTimesProvider.widgetDates(printed, eve);
    final early = PrayerTimesProvider.widgetDates(HijriCalendar({ramadan: -1}), eve);
    expect(plain, hasLength(60));
    expect(plain['2027-02-07'], [30, 8]);
    expect(plain['2027-02-08'], [1, 9]);
    expect(early['2027-02-07'], [1, 9]);
    expect(early['2027-02-08'], [2, 9]);
  });

  test('without the service the times and the date are there all the same', () async {
    for (final client in [
      MockClient((_) async => http.Response('SERVER_ERROR', 500)),
      MockClient((_) async => throw http.ClientException('offline')),
    ]) {
      SharedPreferences.setMockInitialValues({'prayer_alerts_enabled': true, 'prayer_latitude': 21.5, 'prayer_longitude': 39.17});
      final provider = PrayerTimesProvider(
        notificationsService: _Notifications(), clock: () => DateTime(2027, 2, 8, 9),
        announcements: HijriAnnouncements(client: client));
      await provider.load();
      await provider.refreshPrayerTimes();
      await pumpEventQueue();
      final today = provider.today!;
      expect(today.hijriDate, '1 رَمَضان 1448 هـ');
      for (final prayer in PrayerName.values) {
        expect(today.timeFor(prayer).day, 8);
      }
      expect(today.timeFor(PrayerName.isha).difference(today.timeFor(PrayerName.maghrib)), const Duration(minutes: 120));
      expect(provider.error, isNull);
      provider.dispose();
    }
  });

  test('a failure or a senseless answer leaves the calendar alone', () async {
    final now = DateTime(2027, 2, 5, 20);
    for (final client in [
      MockClient((_) async => http.Response('SERVER_ERROR', 500)),
      MockClient((_) async => http.Response('{"data": "x"}', 200)),
      MockClient((_) async => throw http.ClientException('offline')),
      _service({'01-09-1448': '20-02-2027'}),
    ]) {
      expect(await HijriAnnouncements(client: client).refresh(printed, now), isNull);
    }
    expect((await HijriAnnouncements().saved()).announced, isEmpty);
  });

  test('the notifications are planned again after an announcement', () async {
    final start = HijriCalendar.printedStart(1450, 9)!;
    SharedPreferences.setMockInitialValues({
      'prayer_alerts_enabled': true, 'prayer_latitude': 21.5, 'prayer_longitude': 39.17,
    });
    // The month before has thirty days here, so Ramadan can come a day early.
    final eve = DateTime(start.year, start.month, start.day - 1, 9);
    final notifications = _Notifications();
    String two(int value) => '$value'.padLeft(2, '0');
    final provider = PrayerTimesProvider(
      notificationsService: notifications, clock: () => eve,
      announcements: HijriAnnouncements(client: _service(
          {'01-09-1450': '${two(eve.day)}-${two(eve.month)}-${eve.year}'})),
    );
    await provider.load();
    final before = provider.today!;
    await provider.refreshPrayerTimes();
    await pumpEventQueue();
    expect(notifications.isha, hasLength(2));
    expect(before.hijriDate, '30 شَعْبان 1450 هـ');
    expect(provider.today!.hijriDate, '1 رَمَضان 1450 هـ');
    expect(notifications.isha.last.difference(notifications.isha.first), const Duration(minutes: 30));
    provider.dispose();
  });
}
