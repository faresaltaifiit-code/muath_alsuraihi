import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/adhan_content.dart';
import 'package:muath_alsuraihi/core/constants/saudi_cities.dart';
import 'package:muath_alsuraihi/core/services/notification_plan.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Notifications extends PrayerNotificationsService {
  final scheduled = <List<DateTime>>[];
  @override
  Future<List<NotificationCandidate>> reconcileCalendar({required List<PrayerDay> prayerDays, required List<PrayerDay> calendarDays, required bool completeCalendar, required bool alertsEnabled, required Map<PrayerName, Duration> iqamaDelays, PrayerAlert Function(PrayerName, DateTime)? alertFor, required int preAdhanReminderMinutes}) async {
    scheduled.add([for (final day in prayerDays) day.date]);
    return [];
  }
}

PrayerCity _city(String name) => saudiCities.firstWhere((city) => city.name == name);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Notifications notifications;
  late DateTime now;

  Future<PrayerTimesProvider> open() async {
    final provider = PrayerTimesProvider(
      notificationsService: notifications, clock: () => now,
    );
    addTearDown(provider.dispose);
    await provider.load();
    return provider;
  }

  setUp(() {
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
    expect(notifications.scheduled, isEmpty);
  });

  test('a chosen city works at once and for good, notifications included', () async {
    final first = await open();
    await first.useCity(_city('الرياض'));
    expect(first.today!.date, DateTime(2027, 2, 10));
    expect(first.error, isNull);

    // Two years later, never having been online.
    now = DateTime(2029, 3, 5, 9);
    final later = await open();
    // Available before any refresh.
    expect(later.today!.date, DateTime(2029, 3, 5));
    expect(later.locationLabel, 'الرياض');
    expect(later.usesManualCity, isTrue);
    await later.refreshPrayerTimes();
    expect(later.error, isNull);
    expect(later.nextPrayer, isNotNull);
    expect(notifications.scheduled.last.first, DateTime(2029, 3, 5));
    expect(notifications.scheduled.last, hasLength(later.scheduledDaysCount));
  });

  test('an earlier day is never shown as today', () async {
    final provider = await open();
    await provider.useCity(_city('الرياض'));
    now = DateTime(2027, 2, 11, 0, 1);
    expect(provider.today!.date, DateTime(2027, 2, 11));
    now = DateTime(2027, 5, 1, 9);
    expect(provider.today!.date, DateTime(2027, 5, 1));
    expect(provider.yesterday!.date, DateTime(2027, 4, 30));
    expect(provider.tomorrow!.date, DateTime(2027, 5, 2));
  });

  test('times of one city are never shown for another', () async {
    final provider = await open();
    await provider.useCity(_city('الرياض'));
    final riyadh = provider.today!.times;
    await provider.useCity(_city('تبوك'));
    expect(provider.locationLabel, 'تبوك');
    expect(provider.today!.times, isNot(riyadh));
    await provider.useCity(_city('الرياض'));
    expect(provider.today!.times, riyadh);
  });

  test('the listener can always refresh, and old downloaded times are dropped', () async {
    SharedPreferences.setMockInitialValues({
      'prayer_alerts_enabled': true, 'prayer_times_cache_v1': '{"days": 4',
      'prayer_latitude': 24.7136, 'prayer_longitude': 46.6753,
    });
    final provider = await open();
    expect(provider.today, isNotNull);
    expect((await SharedPreferences.getInstance()).containsKey('prayer_times_cache_v1'), isFalse);
    await provider.refreshPrayerTimes(force: true);
    expect(provider.error, isNull);
    expect(notifications.scheduled, isNotEmpty);
  });

  test('every city is unique and inside Saudi Arabia', () {
    expect(saudiCities.map((city) => city.name).toSet(), hasLength(saudiCities.length));
    for (final city in saudiCities) {
      expect(city.latitude, inInclusiveRange(16, 32.2), reason: city.name);
      expect(city.longitude, inInclusiveRange(34.5, 55.7), reason: city.name);
    }
  });
}
