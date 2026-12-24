import 'package:flutter/services.dart';

const _screen = MethodChannel('com.faresaltaifi.muath_alsuraihi/screen');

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
