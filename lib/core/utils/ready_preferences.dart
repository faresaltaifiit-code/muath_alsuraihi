import 'package:shared_preferences/shared_preferences.dart';

/// The saved settings, read once before the first screen. Screens use them for
/// their first frame, so a card never shows empty values and then changes.
SharedPreferences? readyPreferences;

Future<void> prepareReadyPreferences() async {
  try {
    readyPreferences = await SharedPreferences.getInstance()
        .timeout(const Duration(milliseconds: 600));
  } catch (_) {
    // Each screen still reads the settings itself.
  }
}
