import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('schedules two days and cancels only the completed period', (tester) async {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    final pending = <int, Map<String, dynamic>>{42000: {'id': 42000, 'title': 'khatma'}, 41000: {'id': 41000, 'title': 'prayer'}};
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'initialize') return true;
      if (call.method == 'getNotificationAppLaunchDetails') return null;
      if (call.method == 'pendingNotificationRequests') return pending.values.toList();
      if (call.method == 'cancel') { pending.remove(call.arguments); return null; }
      if (call.method == 'zonedSchedule') { final row = Map<String, dynamic>.from(call.arguments as Map); pending[row['id'] as int] = row; return null; }
      return null;
    });
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    PrayerDay day(DateTime d) => PrayerDay(date: d, times: {for (final prayer in PrayerName.values) prayer: DateTime(d.year, d.month, d.day, prayer == PrayerName.fajr ? 5 : prayer == PrayerName.asr ? 15 : 12)});
    final service = PrayerNotificationsService();
    await service.scheduleDhikrReminders(days: [day(tomorrow), day(tomorrow.add(const Duration(days: 1)))], fajrIqama: const Duration(minutes: 25), asrIqama: const Duration(minutes: 20), delayMinutes: 10, morning: true, evening: true, completed: {});
    expect(pending.length, 6);
    expect(pending[44000]!['payload'], startsWith('open_azkar_morning|'));
    expect(pending[44001]!['payload'], startsWith('open_azkar_evening|'));
    await service.cancelDhikrForDate(morning: true, date: tomorrow);
    expect(pending.containsKey(44000), isFalse);
    expect(pending.containsKey(44001), isTrue);
    expect(pending.containsKey(44002), isTrue);
    expect(pending.containsKey(42000), isTrue);
    expect(pending.containsKey(41000), isTrue);
    // Rebuild the window after seven days, as happens when the app refreshes.
    final nextWeek = tomorrow.add(const Duration(days: 7));
    await service.scheduleDhikrReminders(days: [day(nextWeek), day(nextWeek.add(const Duration(days: 1)))], fajrIqama: const Duration(minutes: 25), asrIqama: const Duration(minutes: 20), delayMinutes: 10, morning: true, evening: true, completed: {});
    expect(pending.length, 6);
    expect(pending[44000]!['payload'], contains('${nextWeek.year}-${nextWeek.month.toString().padLeft(2, '0')}-${nextWeek.day.toString().padLeft(2, '0')}'));
    expect(pending.containsKey(41000), isTrue);
    expect(pending.containsKey(42000), isTrue);
    // A user cancellation is scoped to the requested period, even without a
    // subsequent network/calendar refresh.
    await service.setDhikrReminder(morning: true);
    expect(pending.keys.where((id) => id >= 44000 && id < 44014 && id.isEven), isEmpty);
    expect(pending[44001], isNotNull);
    expect(pending[41000], isNotNull);
    expect(pending[42000], isNotNull);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  test('morning follows fajr iqama; evening is 60 minutes before maghrib', () {
    final date = DateTime(2026, 12, 13);
    final day = PrayerDay(date: date, times: {for (final prayer in PrayerName.values) prayer: DateTime(2026, 12, 13, prayer == PrayerName.fajr ? 5 : prayer == PrayerName.asr ? 15 : prayer == PrayerName.maghrib ? 18 : 12)});
    expect(dhikrReminderTime(day, morning: true, iqama: const Duration(minutes: 25), delayMinutes: 10), DateTime(2026, 12, 13, 5, 35));
    expect(dhikrReminderTime(day, morning: false, iqama: const Duration(minutes: 20), delayMinutes: 15), DateTime(2026, 12, 13, 17));
  });
  test('notification payload opens the matching period', () async {
    final actions = <PrayerNotificationAction>[];
    final subscription = PrayerNotificationEvents.actions.listen(actions.add);
    PrayerNotificationEvents.handlePayload('open_azkar_morning|2026-12-13');
    await Future<void>.delayed(Duration.zero);
    expect(actions, [PrayerNotificationAction.openMorningAzkar]);
    PrayerNotificationEvents.handlePayload('open_kahf');
    await Future<void>.delayed(Duration.zero);
    expect(actions.last, PrayerNotificationAction.openKahf);
    await subscription.cancel();
    PrayerNotificationEvents.takePendingAction();
  });
}
