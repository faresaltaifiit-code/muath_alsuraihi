import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';

void main() {
  testWidgets('first adhan shares the existing pre-alert when times match', (tester) async {
    SharedPreferences.setMockInitialValues({'friday_first_enabled': true, 'friday_first_adhan_minutes': 60});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    final pending = <int, Map<String, dynamic>>{};
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'initialize') return true;
      if (call.method == 'pendingNotificationRequests') return pending.values.toList();
      if (call.method == 'cancel') { pending.remove(call.arguments); return null; }
      if (call.method == 'zonedSchedule') { final row = Map<String, dynamic>.from(call.arguments as Map); pending[row['id'] as int] = row; return null; }
      return null;
    });
    final now = DateTime.now();
    var date = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    while (date.weekday != DateTime.friday) { date = date.add(const Duration(days: 1)); }
    final day = PrayerDay(date: date, times: {for (final prayer in PrayerName.values) prayer: DateTime(date.year, date.month, date.day, prayer == PrayerName.fajr ? 5 : prayer == PrayerName.dhuhr ? 12 : prayer == PrayerName.asr ? 15 : prayer == PrayerName.maghrib ? 18 : 20)});
    final service = PrayerNotificationsService();
    await service.schedulePrayersAndDhikr(prayerDays: [day], dhikrDays: const [], iqamaDelays: const {}, preAdhanReminderMinutes: 60, delayMinutes: 10, morning: false, evening: false, completed: const {});
    expect(await service.hasFirstAdhanPreAlert(), isTrue);
    await service.scheduleFridayCalendar(days: [day], firstAdhanMinutes: 60, firstEnabled: true, eveningEnabled: false, lastHourEnabled: false, firstCoveredByPreAlert: true);
    expect(pending.values.where((row) => row['title'] == 'الأذان الأول للجمعة · وقت تقديري').length, 1);
    expect(pending.containsKey(45100), isFalse);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
}
