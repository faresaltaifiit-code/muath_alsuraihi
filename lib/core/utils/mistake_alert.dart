import 'dart:io';

import 'package:flutter/services.dart';

const _screen = MethodChannel('com.faresaltaifi.muath_alsuraihi/screen');

/// Two full vibrations, as for a call. The touch haptics are too faint to be
/// noticed by a reader who is not holding the phone.
Future<void> vibrateForMistake() async {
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
    // The mistake is still shown in red.
  }
}

/// Plays the short bell beside the open microphone, at the media volume. It is
/// native because an audio plugin would take the session from the microphone.
Future<void> ringMistakeBell() async {
  try {
    await _screen.invokeMethod<void>('bell', 'assets/audio/tasmee_bell.wav');
  } on MissingPluginException {
    // The mistake is still shown in red.
  } on PlatformException {
    // The mistake is still shown in red.
  }
}
