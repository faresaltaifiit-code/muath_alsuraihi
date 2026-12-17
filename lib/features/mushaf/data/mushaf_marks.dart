import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_colors.dart';
import '../presentation/mushaf_trial_index_sheet.dart';
import 'mushaf_catalog.dart';

/// The four page markers. The first one keeps the place saved by the single
/// bookmark of earlier versions.
enum MushafMark {
  reading('القراءة', AppColors.goldAccent,
      ('qcf4_bookmark_page', 'mushaf_bookmark_surah', 'qcf4_bookmark_verse')),
  hifz('الحفظ', AppColors.emerald,
      ('mushaf_mark_hifz_page', 'mushaf_mark_hifz_surah', 'mushaf_mark_hifz_verse')),
  review('المراجعة', AppColors.favoriteRed,
      ('mushaf_mark_review_page', 'mushaf_mark_review_surah', 'mushaf_mark_review_verse')),
  custom('مخصص', Color(0xFF4F78A8),
      ('mushaf_mark_custom_page', 'mushaf_mark_custom_surah', 'mushaf_mark_custom_verse'));

  const MushafMark(this._label, this.color, this._keys);

  static const customNameKey = 'mushaf_mark_custom_name';
  static const customNameLength = 20;

  final String _label;
  final Color color;

  /// Page, surah and verse.
  final (String, String, String) _keys;

  /// The last one carries the name its owner gave it.
  String label(SharedPreferences prefs) {
    if (this != custom) return _label;
    final name = prefs.getString(customNameKey)?.trim() ?? '';
    return name.isEmpty ? _label : name;
  }

  MushafIndexTarget? read(SharedPreferences prefs, MushafCatalog catalog) =>
      resolveMushafMark(
        catalog,
        page: prefs.getInt(_keys.$1),
        surah: prefs.getInt(_keys.$2),
        verse: prefs.getInt(_keys.$3),
      );

  /// Saves the place, or removes it when [place] is null. A failed write puts
  /// the earlier place back and throws.
  Future<void> write(SharedPreferences prefs, MushafIndexTarget? place) async {
    final before = [
      for (final key in [_keys.$3, _keys.$2, _keys.$1]) (key, prefs.getInt(key)),
    ];
    Future<void> put(String key, int? value) async {
      final saved = value == null ? await prefs.remove(key) : await prefs.setInt(key, value);
      if (!saved) throw StateError('Bookmark storage failed');
    }

    try {
      await put(_keys.$3, place?.verse);
      await put(_keys.$2, place?.surah);
      await put(_keys.$1, place?.page);
    } catch (_) {
      for (final (key, value) in before) {
        try {
          await put(key, value);
        } catch (_) {
          // Best-effort rollback.
        }
      }
      rethrow;
    }
  }
}

/// Restores a marker without guessing an ambiguous verse.
/// Invalid verse metadata falls back to its saved page.
MushafIndexTarget? resolveMushafMark(MushafCatalog catalog,
    {required int? page, required int? surah, required int? verse}) {
  final entry = page == null ? null : catalog.page(page);
  if (entry == null) return null;
  if (verse == null) return MushafIndexTarget(entry.page);
  final matches = entry.ranges.where((range) =>
      (surah == null || range.surah == surah) &&
      verse >= range.firstVerse && verse <= range.lastVerse).toList();
  return matches.length != 1
      ? MushafIndexTarget(entry.page)
      : MushafIndexTarget(entry.page, surah: matches.single.surah, verse: verse);
}

String describeMushafPlace(MushafCatalog catalog, MushafIndexTarget place) {
  final ranges = catalog.page(place.page)!.ranges;
  final name = ranges.firstWhere((range) => range.surah == place.surah,
      orElse: () => ranges.first).name;
  return '$name · صفحة ${place.page}${place.verse == null ? '' : ' · الآية ${place.verse}'}';
}
