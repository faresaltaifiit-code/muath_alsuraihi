import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// A review mark is separate from reading position, bookmarks and khatma.
// Keep `red` for existing saved marks; it is displayed using the new pink.
enum MushafReviewColor { gold, red, green, pink }

class MushafReviewMark {
  const MushafReviewMark({required this.page, required this.surah,
    required this.verse, required this.word, required this.color});

  final int page, surah, verse, word;
  final MushafReviewColor color;
  String get id => '$surah:$verse:$word';

  bool get valid => page >= 1 && page <= 604 && surah >= 1 && surah <= 114 &&
      verse >= 1 && verse <= 286 && word >= 1 && word <= 300;

  Map<String, Object> toJson() => {
    'page': page, 'surah': surah, 'verse': verse, 'word': word,
    'color': color.name,
  };

  static MushafReviewMark? fromJson(Object? value) {
    if (value is! Map || value['page'] is! int || value['surah'] is! int ||
        value['verse'] is! int || value['word'] is! int || value['color'] is! String) {
      return null;
    }
    final colorName = value['color'] as String;
    final colors = MushafReviewColor.values.where((c) => c.name == colorName);
    if (colors.isEmpty) return null;
    final mark = MushafReviewMark(page: value['page'] as int,
      surah: value['surah'] as int, verse: value['verse'] as int,
      word: value['word'] as int, color: colors.first);
    return mark.valid ? mark : null;
  }
}

/// Stores user choices only; callers must independently validate geometry.
class MushafReviewMarkStore {
  MushafReviewMarkStore(this.preferences);
  static const key = 'mushaf_review_marks_v1';
  final SharedPreferences preferences;
  Future<void> _pending = Future.value();

  String? _readText;
  List<MushafReviewMark> _readMarks = const [];

  /// The same list until something is saved: every page asks for it.
  List<MushafReviewMark> read() {
    final text = preferences.getString(key) ?? '[]';
    if (text != _readText) {
      _readMarks = _decode(text);
      _readText = text;
    }
    return _readMarks;
  }

  static List<MushafReviewMark> _decode(String text) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is! List) return [];
      final unique = <String, MushafReviewMark>{};
      for (final value in decoded) {
        final mark = MushafReviewMark.fromJson(value);
        if (mark != null) unique[mark.id] = mark;
      }
      return unique.values.toList(growable: false);
    } catch (_) { return []; }
  }

  Future<void> save(MushafReviewMark mark) {
    if (!mark.valid) throw ArgumentError('Invalid review mark');
    return _enqueue(() async {
      final marks = {for (final existing in read()) existing.id: existing};
      marks[mark.id] = mark;
      if (!await preferences.setString(key, jsonEncode(marks.values.toList()))) {
        throw StateError('Could not save review marks');
      }
    });
  }

  Future<void> remove(String id) => _enqueue(() async {
    final marks = read().where((mark) => mark.id != id).toList();
    if (!await preferences.setString(key, jsonEncode(marks))) {
      throw StateError('Could not save review marks');
    }
  });

  Future<void> _enqueue(Future<void> Function() operation) {
    final next = _pending.then((_) => operation());
    _pending = next.catchError((Object _) {});
    return next;
  }
}
