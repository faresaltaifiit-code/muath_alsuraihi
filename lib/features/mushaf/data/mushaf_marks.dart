import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_colors.dart';
import '../presentation/mushaf_trial_index_sheet.dart';
import 'mushaf_catalog.dart';

/// The colours a marker can have.
const mushafMarkColors = [
  (AppColors.goldAccent, 'ذهبي'),
  (AppColors.emerald, 'أخضر'),
  (AppColors.favoriteRed, 'وردي'),
  (Color(0xFF4F78A8), 'أزرق'),
  (Color(0xFF7E5FA8), 'بنفسجي'),
  (Color(0xFFC4703A), 'برتقالي'),
];

/// The four page markers. Each can be given another name and colour. The
/// first one keeps the place saved by the single bookmark of earlier versions.
enum MushafMark {
  reading('القراءة', 0,
      ('qcf4_bookmark_page', 'mushaf_bookmark_surah', 'qcf4_bookmark_verse')),
  hifz('الحفظ', 1,
      ('mushaf_mark_hifz_page', 'mushaf_mark_hifz_surah', 'mushaf_mark_hifz_verse')),
  review('المراجعة', 2,
      ('mushaf_mark_review_page', 'mushaf_mark_review_surah', 'mushaf_mark_review_verse')),
  custom('مخصص', 3,
      ('mushaf_mark_custom_page', 'mushaf_mark_custom_surah', 'mushaf_mark_custom_verse'));

  const MushafMark(this._label, this._color, this._keys);

  static const nameLength = 20;

  final String _label;
  final int _color;

  String get _nameKey => 'mushaf_mark_${name}_name';
  String get _colorKey => 'mushaf_mark_${name}_color';

  /// Page, surah and verse.
  final (String, String, String) _keys;

  /// The name its owner gave it, or its own.
  String label(SharedPreferences prefs) {
    final given = prefs.getString(_nameKey)?.trim() ?? '';
    return given.isEmpty ? _label : given;
  }

  String get ownLabel => _label;

  /// Its place in [mushafMarkColors].
  int colorIndex(SharedPreferences prefs) {
    final saved = prefs.getInt(_colorKey) ?? _color;
    return saved >= 0 && saved < mushafMarkColors.length ? saved : _color;
  }

  Color color(SharedPreferences prefs) => mushafMarkColors[colorIndex(prefs)].$1;

  Future<void> customize(SharedPreferences prefs, {required String label, required int color}) async {
    final given = label.trim();
    final named = given.isEmpty || given == _label
        ? await prefs.remove(_nameKey)
        : await prefs.setString(_nameKey, given);
    if (!named || !await prefs.setInt(_colorKey, color)) throw StateError('Bookmark storage failed');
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
