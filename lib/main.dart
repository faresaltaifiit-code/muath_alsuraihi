import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/services/prayer_notifications_service.dart';

const _prayerNotificationsChannel = MethodChannel(
  'com.faresaltaifi.muath_alsuraihi/prayer_notifications',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _prayerNotificationsChannel.setMethodCallHandler((call) async {
    if (call.method == 'notificationTapped') {
      PrayerNotificationEvents.handleNativeEvent(call.arguments);
    }
  });
  // A short bounded native handshake allows a cold-launch notification to
  // bypass the animated opening. A late response still reaches the app.
  await _restoreNativeNotificationTap().timeout(
    const Duration(milliseconds: 600), onTimeout: () {},
  );
  runApp(const MuathAlsuraihiApp());
}

Future<void> _restoreNativeNotificationTap() async {
  try {
    final event = await _prayerNotificationsChannel
        .invokeMethod<Object?>('takePendingNotificationPayload');
    PrayerNotificationEvents.handleNativeEvent(event);
  } catch (_) {
    // The app remains usable if the native channel is unavailable.
  }
}

