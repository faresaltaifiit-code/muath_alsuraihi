import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:muath_alsuraihi/core/services/phone_time_zone.dart';
import 'package:muath_alsuraihi/core/services/notification_plan.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';

void main() {
  testWidgets('actual prayer scheduling uses the generated requests', (tester) async {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final pending = <int, Map<String, dynamic>>{};
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'initialize') return true;
      if (call.method == 'pendingNotificationRequests') return pending.values.toList();
      if (call.method == 'cancel') { pending.remove(call.arguments); return null; }
      if (call.method == 'zonedSchedule') {
        final request = Map<String, dynamic>.from(call.arguments as Map);
        pending[request['id'] as int] = request;
      }
      return null;
    });
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });
    final now = DateTime.now();
    final date = DateTime(now.year, now.month, now.day).add(const Duration(days: 2));
    final day = PrayerDay(date: date, times: {
      for (final prayer in PrayerName.values)
        prayer: date.add(Duration(hours: [5, 12, 15, 18, 20][prayer.index])),
    });
    final candidates = buildPrayerCandidates(days: [day], iqamaDelays: const {},
      preAdhanReminderMinutes: 15, firstOffset: 60, firstEnabled: true,
      firstId: 41000, limit: 41060, now: now);
    expect(candidates.length, 15);
    expect(candidates.where((c) => c.prayerKind == PrayerNotificationKind.adhan).length, 5);
    final iqama = candidates.where((c) => c.prayerKind == PrayerNotificationKind.iqama);
    expect(iqama.length, 5);
    expect(iqama.every((c) => c.sound == null && c.payload == iqamaPayload), isTrue);
    await PrayerNotificationsService().schedule(days: [day], preAdhanReminderMinutes: 15);
    expect(pending.length, candidates.length);
    for (final candidate in candidates) {
      final request = pending[candidate.id];
      expect(request, isNotNull);
      expect(request!['title'], candidate.title);
      expect(request['body'], candidate.body);
      expect(request['payload'], candidate.payload ?? '');
      // The build server does not keep Riyadh time.
      final zone = phoneTimeZone();
      final expected = tz.TZDateTime.from(candidate.time, zone);
      final wallTime = DateTime.parse(request['scheduledDateTime'] as String);
      final scheduled = tz.TZDateTime(zone, wallTime.year, wallTime.month,
          wallTime.day, wallTime.hour, wallTime.minute, wallTime.second);
      expect(request['timeZoneName'], zone.name);
      expect(scheduled.millisecondsSinceEpoch, expected.millisecondsSinceEpoch);
      final details = Map<String, dynamic>.from(request['platformSpecifics'] as Map);
      expect(details['sound'], candidate.sound);
    }
    debugDefaultTargetPlatformOverride = null;
  });

  test('UTC and Riyadh representations preserve the scheduled instant', () {
    tz_data.initializeTimeZones();
    final riyadh = tz.getLocation('Asia/Riyadh');
    final utc = DateTime.utc(2026, 12, 14, 4, 45);
    final local = tz.TZDateTime(riyadh, 2026, 12, 14, 7, 45);
    expect(tz.TZDateTime.from(utc, riyadh), local);
    expect(local.toUtc(), utc);
  });
}
