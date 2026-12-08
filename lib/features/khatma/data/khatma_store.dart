import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/prayer_notifications_service.dart';

/// A completed local plan. Old plans may not have a known completion date.
class KhatmaCompletion {
  const KhatmaCompletion({required this.start, required this.completedAt,
    required this.plannedDays});
  final DateTime start;
  final DateTime? completedAt;
  final int plannedDays;

  int? get actualDays {
    final end = completedAt;
    if (end == null) return null;
    return math.max(1, DateTime.utc(end.year, end.month, end.day)
        .difference(DateTime.utc(start.year, start.month, start.day)).inDays + 1);
  }

  Map<String, dynamic> toJson() => {
    'start': start.toIso8601String(),
    'completedAt': completedAt?.toIso8601String(),
    'plannedDays': plannedDays,
  };

  static KhatmaCompletion? fromJson(Object? value) {
    if (value is! Map) return null;
    final start = DateTime.tryParse(value['start']?.toString() ?? '');
    final days = value['plannedDays'];
    if (start == null || days is! int || days < 1 || days > 604) return null;
    return KhatmaCompletion(start: start,
      completedAt: DateTime.tryParse(value['completedAt']?.toString() ?? ''),
      plannedDays: days);
  }
}

/// A single local plan. Pages are tracked individually to avoid double-counting.
class KhatmaStore extends ChangeNotifier {
  KhatmaStore._(this._prefs, this._now);

  static const _key = 'khatma_plan_v1';
  static const pageCount = 604;
  final SharedPreferences _prefs;
  final DateTime Function() _now;
  DateTime? _start;
  int _duration = 30;
  final Set<int> _read = {};
  String? _day;
  final List<int> _dailyPages = [];
  int? reminderMinutes;
  final List<KhatmaCompletion> _history = [];
  List<KhatmaCompletion> get history => List.unmodifiable(_history.reversed);

  static Future<KhatmaStore> load({DateTime Function()? now}) async {
    final store = KhatmaStore._(await SharedPreferences.getInstance(), now ?? DateTime.now);
    final raw = store._prefs.getString(_key);
    if (raw != null) {
      try {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        store._start = DateTime.tryParse(data['start'] as String? ?? '');
        store._duration = ((data['duration'] as num?)?.toInt() ?? 30).clamp(1, 604);
        store._read.addAll((data['read'] as List? ?? const []).whereType<num>().map((v) => v.toInt()).where((v) => v >= 1 && v <= pageCount));
        store.reminderMinutes = (data['reminderMinutes'] as num?)?.toInt();
        final history = data['history'];
        if (history is List) {
          for (final item in history) {
            final entry = KhatmaCompletion.fromJson(item);
            if (entry != null) store._history.add(entry);
          }
        } else if (store._start != null && store.pagesRead == pageCount) {
          // Migrate a completed pre-history plan without inventing its end date.
          store._history.add(KhatmaCompletion(start: store._start!,
            completedAt: null, plannedDays: store._duration));
        }
        store._day = data['day'] as String?;
        store._dailyPages.addAll((data['dailyPages'] as List? ?? const []).whereType<num>().map((v) => v.toInt()).where((v) => v >= 1 && v <= pageCount));
      } catch (_) {
        store._start = null;
        store._read.clear();
      }
    }
    return store;
  }

  bool get isActive => _start != null && pagesRead < pageCount;
  int get pagesRead => _read.length;
  double get progress => pagesRead / pageCount;
  int get duration => _duration;
  int get daysRemaining {
    if (_start == null) return 0;
    final start = DateTime(_start!.year, _start!.month, _start!.day);
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    // Calendar dates, not elapsed hours, avoid daylight-saving errors.
    final elapsed = DateTime.utc(today.year, today.month, today.day)
        .difference(DateTime.utc(start.year, start.month, start.day)).inDays;
    return math.max(1, _duration - math.max(0, elapsed));
  }

  List<int> get _remaining => [for (var p = 1; p <= pageCount; p++) if (!_read.contains(p)) p];
  String get _today => _now().toIso8601String().substring(0, 10);
  List<int> get _todayPages {
    if (_start == null) return const [];
    if (_day == _today) return _dailyPages;
    final remaining = _remaining;
    return remaining.take((remaining.length / daysRemaining).ceil()).toList();
  }
  int get todayTarget => _start == null ? 0 : _todayPages.length;
  int get todayStart => _todayPages.isEmpty ? pageCount : _todayPages.first;
  int get todayEnd => _todayPages.isEmpty ? pageCount : _todayPages.last;
  int get todayRead => _todayPages.where(_read.contains).length;
  int get nextPage => _remaining.isEmpty ? pageCount : _remaining.first;

  Future<void> start(int days, {int? reminder}) async {
    if (days < 1 || days > 604) throw ArgumentError.value(days, 'days');
    _start = _now();
    _duration = days;
    _read.clear();
    _day = null;
    _dailyPages.clear();
    reminderMinutes = reminder;
    await _save();
  }

  /// Change total duration from the original start, retaining every read page.
  /// A duration already elapsed means the remaining pages are due today.
  Future<void> editPlan(int days, {required int? reminder}) async {
    if (!isActive) throw StateError('No active Khatma');
    if (days < 1 || days > pageCount) throw ArgumentError.value(days, 'days');
    if (reminder != null && (reminder < 0 || reminder >= 1440)) {
      throw ArgumentError.value(reminder, 'reminder');
    }
    if (days != _duration) {
      final readToday = _todayPages.where(_read.contains).toList();
      _duration = days;
      final remaining = _remaining;
      final due = (remaining.length / daysRemaining).ceil();
      // Credit today's completed pages without double-counting them in the
      // newly allocated unread quota. On the last day all unread pages are due.
      _day = _today;
      _dailyPages
        ..clear()
        ..addAll(readToday)
        ..addAll(remaining.take(due))
        ..sort();
    }
    reminderMinutes = reminder;
    await _save();
  }

  Future<void> markPageRead(int page) async {
    if (!isActive || page < 1 || page > pageCount || _read.contains(page)) return;
    if (_day != _today) {
      final pages = _todayPages;
      _day = _today;
      _dailyPages..clear()..addAll(pages);
    }
    _read.add(page);
    if (_read.length == pageCount) {
      _history.add(KhatmaCompletion(start: _start!,
        completedAt: _now(), plannedDays: _duration));
    }
    await _save();
    if (_read.length == pageCount && reminderMinutes != null) {
      try { await prayerNotificationsService.cancelKhatmaReminder(); } catch (_) { /* Progress remains saved if notification service is unavailable. */ }
    }
  }

  Future<void> _save() async {
    await _prefs.setString(_key, jsonEncode({'start': _start?.toIso8601String(), 'duration': _duration, 'read': _read.toList()..sort(), 'day': _day, 'dailyPages': _dailyPages, 'reminderMinutes': reminderMinutes, 'history': _history.map((e) => e.toJson()).toList()}));
    notifyListeners();
  }
}
