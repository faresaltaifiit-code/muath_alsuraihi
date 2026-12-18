import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';

List<PrayerDay> calendar() {
  final now = DateTime.now();
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  return List.generate(8, (index) {
    final date = DateTime(tomorrow.year, tomorrow.month, tomorrow.day + index);
    return PrayerDay(date: date, sunrise: date.add(Duration(hours: 6, minutes: index)), times: {
      for (final prayer in PrayerName.values) prayer: date.add(Duration(hours: [5, 12, 15, 18, 20][prayer.index], minutes: index)),
    });
  });
}

void main() {
  testWidgets('adhkar done before their time stay silent today and come tomorrow', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final pending = <int, Map<String, dynamic>>{};
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'initialize') return true;
      if (call.method == 'pendingNotificationRequests') return pending.values.toList();
      if (call.method == 'cancel') pending.remove(call.arguments is Map ? (call.arguments as Map)['id'] : call.arguments);
      if (call.method == 'zonedSchedule') pending[(call.arguments as Map)['id'] as int] = Map<String, dynamic>.from(call.arguments as Map);
      return null;
    });
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });
    final now = DateTime.now();
    // Today with its evening adhkar still ahead, whatever the hour is now.
    final ahead = now.add(const Duration(minutes: 2));
    if (ahead.day == now.day) {
      final today = DateTime(now.year, now.month, now.day);
      final days = [
        PrayerDay(date: today, sunrise: today.add(const Duration(hours: 6)), times: {
          for (final prayer in PrayerName.values) prayer: ahead.add(const Duration(hours: 1)),
        }),
        ...calendar(),
      ];
      String two(int value) => '$value'.padLeft(2, '0');
      SharedPreferences.setMockInitialValues({
        'unified_notifications_v255': true,
        'azkar_completed_v1': ['${now.year}-${two(now.month)}-${two(now.day)}|المساء'],
      });
      final plan = await PrayerNotificationsService(useNativeTransactions: false).reconcileCalendar(
        prayerDays: days.take(6).toList(), calendarDays: days, completeCalendar: true,
        alertsEnabled: true, iqamaDelays: const {}, preAdhanReminderMinutes: 0);
      final evening = plan.where((c) => c.payload?.startsWith('open_azkar_evening') == true).toList();
      expect(evening, isNotEmpty);
      expect(evening.any((c) => c.repeats), isFalse);
      expect(evening.any((c) => c.time.day == now.day && c.time.month == now.month), isFalse);
    }
    debugDefaultTargetPlatformOverride = null;
  });
}
