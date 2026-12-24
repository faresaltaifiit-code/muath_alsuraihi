import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _key = 'bundled_recordings_build_v1';

/// The player keeps a copy of each recording that comes with the app and goes
/// on playing it after an update, even when the update brought another
/// recording under the same name. The words and their times are then those of
/// the new recording while the old one is heard. So the copies are dropped
/// once with every new build, and the player takes the new ones.
Future<void> dropOldRecordings() async {
  try {
    final info = await PackageInfo.fromPlatform();
    final build = '${info.version}+${info.buildNumber}';
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_key) == build) return;
    try {
      await AudioPlayer.clearAssetCache();
    } on PathNotFoundException {
      // Nothing was played yet.
    }
    await prefs.setString(_key, build);
  } catch (_) {
    // Tried again the next time the app is opened. The recording still plays.
  }
}
