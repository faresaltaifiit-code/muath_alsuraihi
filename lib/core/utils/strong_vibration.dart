import 'dart:io';

import 'package:flutter/services.dart';

const _screen = MethodChannel('com.faresaltaifi.muath_alsuraihi/screen');

/// Two full vibrations, as for a call. The touch haptics are too faint to be
/// noticed by a reader who is not holding the phone, or by who turns with it to
/// find the qibla.
Future<void> vibrateTwice() async {
  try {
    if (Platform.isAndroid) {
      await _screen.invokeMethod<void>('vibrateStrong');
      return;
    }
    await HapticFeedback.vibrate();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await HapticFeedback.vibrate();
  } on MissingPluginException {
    await HapticFeedback.vibrate();
  } on PlatformException {
    // What it tells is shown on the page too.
  }
}
