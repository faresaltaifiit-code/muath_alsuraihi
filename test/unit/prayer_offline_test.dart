import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/saudi_cities.dart';
import 'package:muath_alsuraihi/core/services/notification_plan.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Times extends PrayerTimesService {
  bool online = true;
  final requests = <String>[];

  @override
  Future<List<PrayerDay>> fetchMonth({required int year, required int month, required double latitude, required double longitude}) async {
    if (!online) throw StateError('offline');
    requests.add('$year-$month @ $latitude');
    final count = DateTime(year, month + 1, 0).day;
    return [
      for (var day = 1; day <= count; day++)
        PrayerDay(date: DateTime(year, month, day), hijriDate: '$day', times: {
          for (final prayer in PrayerName.values)
            prayer: DateTime(year, month, day, 5 + prayer.index * 3),
        }),
    ];
  }
}

class _Notifications extends PrayerNotificationsService {
  final scheduled = <List<DateTime>>[];
  @override
  Future<List<NotificationCandidate>> reconcileCalendar({required List<PrayerDay> prayerDays, required List<PrayerDay> calendarDays, required bool completeCalendar, required bool alertsEnabled, required Map<PrayerName, Duration> iqamaDelays, required int preAdhanReminderMinutes}) async {
    scheduled.add([for (final day in prayerDays) day.date]);
    return [];
  }
}

PrayerCity _city(String name) => saudiCities.firstWhere((city) => city.name == name);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Times times;
  late _Notifications notifications;
  late DateTime now;

  Future<PrayerTimesProvider> open() async {
    final provider = PrayerTimesProvider(
      prayerTimesService: times, notificationsService: notifications, clock: () => now,
    );
    addTearDown(provider.dispose);
    await provider.load();
    return provider;
  }

  setUp(() {
    times = _Times();
    notifications = _Notifications();
    now = DateTime(2027, 2, 10, 13);
    SharedPreferences.setMockInitialValues({'prayer_alerts_enabled': true});
  });

  test('no city is assumed before the listener chooses', () async {
    final provider = await open();
    await provider.refreshPrayerTimes();
    expect(provider.hasLocation, isFalse);
    expect(provider.today, isNull);
    expect(provider.locationLabel, isNot(contains('جدة')));
    expect(provider.error, PrayerTimesProvider.noLocationMessage);
    expect(times.requests, isEmpty);
    expect(notifications.scheduled, isEmpty);
  });

  test('a chosen city works for weeks without internet, notifications included', () async {
    final first = await open();
    await first.useCity(_city('الرياض'));
    expect(first.today!.date, DateTime(2027, 2, 10));
    expect(times.requests, hasLength(2));

    times.online = false;
    now = DateTime(2027, 3, 5, 13);
    final later = await open();
    // Available from the saved copy before any request is made.
    expect(later.today!.date, DateTime(2027, 3, 5));
    expect(later.locationLabel, 'الرياض');
    expect(later.usesManualCity, isTrue);
    await later.refreshPrayerTimes();
    expect(later.error, isNull);
    expect(later.nextPrayer, PrayerName.maghrib);
    expect(notifications.scheduled.last.first, DateTime(2027, 3, 5));
    expect(notifications.scheduled.last, hasLength(later.scheduledDaysCount));
  });

  test('an earlier day is never shown as today', () async {
    final provider = await open();
    await provider.useCity(_city('الرياض'));
    times.online = false;
    now = DateTime(2027, 2, 11, 0, 1);
    expect(provider.today!.date, DateTime(2027, 2, 11));
    expect(provider.nextPrayer, PrayerName.fajr);
    now = DateTime(2027, 5, 1, 9);
    expect(provider.today, isNull);
    expect(provider.nextPrayer, isNull);
    await provider.refreshPrayerTimes();
    expect(provider.error, contains('الإنترنت'));
  });

  test('times of one city are never shown for another', () async {
    final provider = await open();
    await provider.useCity(_city('الرياض'));
    times.online = false;
    await provider.useCity(_city('تبوك'));
    expect(provider.locationLabel, 'تبوك');
    expect(provider.today, isNull);
    expect(provider.error, isNotNull);
    // Returning to the saved city works again without internet.
    await provider.useCity(_city('الرياض'));
    expect(provider.today, isNotNull);
    expect(provider.error, isNull);
  });

  test('saved times avoid repeated downloads, and a refresh is honoured', () async {
    final provider = await open();
    await provider.useCity(_city('الرياض'));
    await provider.refreshPrayerTimes();
    expect(times.requests, hasLength(2));
    await provider.refreshPrayerTimes(force: true);
    expect(times.requests, hasLength(4));
    times.online = false;
    await provider.refreshPrayerTimes(force: true);
    expect(provider.today, isNotNull);
    expect(provider.error, contains('المحفوظة'));
  });

  test('a damaged saved copy is ignored', () async {
    SharedPreferences.setMockInitialValues({'prayer_times_cache_v1': '{"days": 4'});
    final provider = await open();
    expect(provider.isLoaded, isTrue);
    expect(provider.today, isNull);
  });

  test('every city is unique and inside Saudi Arabia', () {
    expect(saudiCities.map((city) => city.name).toSet(), hasLength(saudiCities.length));
    for (final city in saudiCities) {
      expect(city.latitude, inInclusiveRange(16, 32.2), reason: city.name);
      expect(city.longitude, inInclusiveRange(34.5, 55.7), reason: city.name);
    }
  });
}
