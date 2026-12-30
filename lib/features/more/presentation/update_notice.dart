import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_urls.dart';
import '../../../widgets/app_ask_sheet.dart';
import 'more_screen.dart';

const _toldKey = 'update_told_at';
const _pause = Duration(days: 7);

/// The signs that a line about the new version can have.
const _signs = {
  'quran': Icons.auto_stories_outlined,
  'audio': Icons.headphones_outlined,
  'tasmee': Icons.mic_none_rounded,
  'qibla': Icons.explore_outlined,
  'prayer': Icons.access_time_rounded,
  'bell': Icons.notifications_none_rounded,
  'adhkar': Icons.wb_twilight_rounded,
};

/// Whether [offered] is a later version than [installed], as 1.10.0 is than
/// 1.9.2. What is not a version is never later.
bool isLaterVersion(String offered, String installed) {
  List<int>? parts(String version) {
    final numbers = version.trim().split('.').map(int.tryParse).toList();
    return numbers.contains(null) ? null : numbers.cast<int>();
  }

  final a = parts(offered), b = parts(installed);
  if (a == null || b == null) return false;
  for (var i = 0; i < a.length || i < b.length; i++) {
    final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

/// Tells of a new version in the store of this phone, at most once a week, and
/// never holds anybody up. The version is written in a small file next to the
/// recitations, for each store by itself, once the update can be had there.
/// Without the internet or the file nothing is said.
///
/// [free] tells whether the home page is in view, so that nobody is disturbed
/// in their reading.
Future<void> tellOfUpdate(
  NavigatorState navigator, {
  required bool Function() free,
  http.Client? client,
  DateTime? now,
  Future<void> Function(Uri store)? open,
}) async {
  final asking = client ?? http.Client();
  try {
    final preferences = await SharedPreferences.getInstance();
    final today = now ?? DateTime.now();
    final told = preferences.getInt(_toldKey);
    // A clock that was set back does not silence it for longer.
    if (told != null &&
        today.difference(DateTime.fromMillisecondsSinceEpoch(told)).abs() < _pause) {
      return;
    }
    final response = await asking
        .get(Uri.parse(AppUrls.updateUrl))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) return;
    final stores = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final offer = stores[defaultTargetPlatform == TargetPlatform.android ? 'android' : 'ios'];
    if (offer is! Map<String, dynamic>) return;
    final installed = (await PackageInfo.fromPlatform()).version;
    if (!isLaterVersion(offer['version'] as String, installed)) return;
    final points = [
      for (final point in (offer['points'] as List? ?? const []).take(3))
        (_signs[point['sign']] ?? Icons.check_rounded, point['text'] as String),
    ];
    if (!navigator.mounted || !free()) return;
    await preferences.setInt(_toldKey, today.millisecondsSinceEpoch);
    if (!navigator.mounted) return;
    final agreed = await showAppAskSheet(
      navigator.context,
      title: 'نسخة جديدة من التطبيق',
      text: 'فيها تحسينات تفيدك، والتحديث مجاني.',
      points: points,
      yes: 'حدّث الآن',
      no: 'لاحقًا',
    );
    if (!agreed) return;
    final store = Uri.parse(storeUrl());
    await (open?.call(store) ?? launchUrl(store, mode: LaunchMode.externalApplication));
  } catch (error) {
    debugPrint('Update notice: $error');
  } finally {
    if (client == null) asking.close();
  }
}
