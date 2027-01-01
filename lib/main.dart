import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:muath_alsuraihi/core/utils/ready_preferences.dart';

import 'app.dart';
import 'core/services/prayer_notifications_service.dart';
import 'core/services/sky_weather.dart';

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
  final preferences = prepareReadyPreferences();
  await _restoreNativeNotificationTap().timeout(
    const Duration(milliseconds: 600), onTimeout: () {},
  );
  await preferences;
  skyWeather.start();
  final runtime = AppRuntime()..start();
  // A CarPlay-only launch has no FlutterView until the phone scene connects.
  // Keep the audio and channel running headlessly, then attach the UI once.
  Timer? attachTimer;
  void attachPhoneView() {
    if (WidgetsBinding.instance.platformDispatcher.implicitView == null) return;
    attachTimer?.cancel();
    runApp(MuathAlsuraihiApp(runtime: runtime));
  }
  if (WidgetsBinding.instance.platformDispatcher.implicitView != null) {
    attachPhoneView();
  } else {
    attachTimer = Timer.periodic(const Duration(milliseconds: 200), (_) => attachPhoneView());
  }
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

