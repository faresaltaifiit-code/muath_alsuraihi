import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';

void main() {
  testWidgets('failed Kahf update keeps the previous chosen time', (tester) async {
    SharedPreferences.setMockInitialValues({'friday_kahf_minutes': 540});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    const plugin = MethodChannel('dexterous.com/flutter/local_notifications');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(plugin, (call) async {
      if (call.method == 'initialize') return true;
      if (call.method == 'pendingNotificationRequests') return <Map<String, dynamic>>[];
      return null;
    });
    await expectLater(PrayerNotificationsService(useNativeTransactions: false)
        .setFridayReminder(kahf: true, hour: 10, minute: 30), throwsStateError);
    expect((await SharedPreferences.getInstance()).getInt('friday_kahf_minutes'), 540);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(plugin, null);
    debugDefaultTargetPlatformOverride = null;
  });
}
