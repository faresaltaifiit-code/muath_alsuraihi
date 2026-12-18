import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'mushaf_full_catalog.dart';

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

/// An explicitly selected verse for the automatic reading position only.
({int surah, int verse, String name})? lastMushafReadingVerse(
    SharedPreferences? preferences) {
  if (preferences == null) return null;
  try {
    final raw = preferences.getString('mushaf_reading_position');
    final value = raw == null ? null : jsonDecode(raw);
    if (value is! Map || value['page'] is! int ||
        value['surah'] is! int || value['verse'] is! int) return null;
    final page = fullMushafCatalog.page(value['page'] as int);
    if (page == null) return null;
    final surah = value['surah'] as int;
    final verse = value['verse'] as int;
    for (final range in page.ranges) {
      if (range.surah == surah && verse >= range.firstVerse && verse <= range.lastVerse) {
        return (surah: surah, verse: verse, name: range.name);
      }
    }
  } catch (_) {
    // Invalid or legacy positions have no reliably selected verse.
  }
  return null;
}

/// Where reading resumes: the chosen ayah, or the one its page opens with.
({String name, String ayah})? lastMushafReadingAyah(
    SharedPreferences? preferences) {
  final page = lastMushafReadingPage(preferences);
  if (page == null) return null;
  final verse = lastMushafReadingVerse(preferences);
  if (verse != null) return (name: verse.name, ayah: 'الآية ${verse.verse}');
  final first = fullMushafCatalog.page(page)!.ranges.first;
  return (name: first.name, ayah: 'من الآية ${first.firstVerse}');
}
