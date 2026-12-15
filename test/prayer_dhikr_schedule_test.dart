import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/notification_plan.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Times extends PrayerTimesService {
  @override
  Future<List<PrayerDay>> fetchMonth({required int year, required int month, required double latitude, required double longitude}) async {
    final now = DateTime.now();
    if (month != now.month) return const [];
    return [
      for (var offset = 0; offset < 6; offset++)
        for (final date in [DateTime(now.year, now.month, now.day + offset)])
          PrayerDay(date: date, times: {for (final prayer in PrayerName.values) prayer: DateTime(date.year, date.month, date.day, 12)}),
    ];
  }
}

class _Notifications extends PrayerNotificationsService {
  int prayerDays = 0;
  int dhikrDays = 0;
  @override
  Future<List<NotificationCandidate>> reconcileCalendar({required List<PrayerDay> prayerDays, required List<PrayerDay> calendarDays, required bool completeCalendar, required bool alertsEnabled, required Map<PrayerName, Duration> iqamaDelays, required int preAdhanReminderMinutes}) async {
    this.prayerDays = prayerDays.length;
    this.dhikrDays = calendarDays.where((day) => !day.date.isBefore(DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day))).length;
    expect(completeCalendar, isFalse);
    expect(alertsEnabled, isTrue);
    return [];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('failure fetching the optional dhikr day still reschedules the full prayer horizon', () async {
    SharedPreferences.setMockInitialValues({'prayer_alerts_enabled': true, 'azkar_reminder_morning': true, 'prayer_latitude': 24.71, 'prayer_longitude': 46.68});
    final notifications = _Notifications();
    final provider = PrayerTimesProvider(prayerTimesService: _Times(), notificationsService: notifications);
    await provider.load();
    await provider.refreshPrayerTimes();
    expect(notifications.prayerDays, provider.scheduledDaysCount);
    expect(notifications.dhikrDays, provider.scheduledDaysCount);
    expect(provider.error, isNull);
    provider.dispose();
  });
}
