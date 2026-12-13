import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';

void main() {
  testWidgets('rolls back prior prayer and dhikr requests when scheduling fails', (tester) async {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    final pending = <int, Map<String, dynamic>>{41000: {'id': 41000, 'title': 'prayer'}, 44000: {'id': 44000, 'payload': 'old'}};
    Map<int, Map<String, dynamic>> snapshot = {};
    const plugin = MethodChannel('dexterous.com/flutter/local_notifications');
    const transaction = MethodChannel('com.faresaltaifi.muath_alsuraihi/prayer_notifications');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(plugin, (call) async {
      if (call.method == 'initialize') return true;
      if (call.method == 'pendingNotificationRequests') return pending.values.toList();
      if (call.method == 'cancel') { pending.remove(call.arguments); return null; }
      if (call.method == 'zonedSchedule') return null; // Simulate a missing request.
      return null;
    });
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(transaction, (call) async {
      if (call.method == 'getPendingSchedule') return [for (final entry in pending.entries) {
        'identifier': entry.key.toString(), 'title': entry.value['title'] ?? '',
        'body': entry.value['body'] ?? '', 'payload': entry.value['payload'],
        'triggerType': 'calendar', 'repeats': false,
        'nextMilliseconds': DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
        'components': {'hour': 5, 'minute': 0},
      }];
      if (call.method == 'beginNotificationTransaction') {
        expect(call.arguments, ['44000']);
        snapshot = Map.of(pending);
      }
      if (call.method == 'rollbackNotificationTransaction') { pending.clear(); pending.addAll(snapshot); }
      return null;
    });
    final now = DateTime.now();
    final date = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    final day = PrayerDay(date: date, times: {for (final prayer in PrayerName.values) prayer: date.add(const Duration(hours: 5))});
    final service = PrayerNotificationsService(useNativeTransactions: true);
    await expectLater(service.scheduleDhikrReminders(days: [day], fajrIqama: const Duration(minutes: 25), asrIqama: const Duration(minutes: 20), delayMinutes: 10, morning: true, evening: false, completed: const {}), throwsStateError);
    expect(pending[41000]!['title'], 'prayer');
    expect(pending[44000]!['payload'], 'old');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(plugin, null);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(transaction, null);
    debugDefaultTargetPlatformOverride = null;
  });
}
