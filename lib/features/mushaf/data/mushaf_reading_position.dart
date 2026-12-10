import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Resolve the same automatic reading page used by the reader, independently
/// of the manually saved bookmark and Khatma session.
int? lastMushafReadingPage(SharedPreferences? preferences) {
  if (preferences == null) return null;
  int? page;
  try {
    final raw = preferences.getString('mushaf_reading_position');
    final decoded = raw == null ? null : jsonDecode(raw);
    if (decoded is Map && decoded['page'] is num) {
      final value = decoded['page'] as num;
      if (value.isFinite) page = value.toInt();
    }
  } catch (_) {
    // Older or damaged saved data falls back to the existing legacy key.
  }
  page ??= preferences.getInt('qcf4_last_page');
  return page?.clamp(1, 604);
}
