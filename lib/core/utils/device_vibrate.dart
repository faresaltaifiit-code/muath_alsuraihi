import 'dart:io';

import 'package:flutter/services.dart';

const _screen = MethodChannel('com.faresaltaifi.muath_alsuraihi/screen');

/// Uses the iPhone haptics on iOS. On Android those depend on the touch
/// feedback setting and are very weak, so the phone vibrates directly.
Future<void> deviceVibrate(
  int milliseconds,
  Future<void> Function() haptic,
) async {
  if (!Platform.isAndroid) return haptic();
  try {
    await _screen.invokeMethod<void>('vibrate', milliseconds);
  } on MissingPluginException {
    await haptic();
  } on PlatformException {
    // The result is still shown on the screen.
  }
}
