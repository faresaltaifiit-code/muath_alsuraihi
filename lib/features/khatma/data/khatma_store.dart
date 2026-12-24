import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/khatma_widget_bridge.dart';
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

/// An unconfirmed reading session, separate from completed pages.
class KhatmaReadingSession {
  const KhatmaReadingSession({
    required this.firstPage,
    required this.currentPage,
  });

  final int firstPage;
  final int currentPage;

  bool get isValid =>
      firstPage >= 1 &&
      currentPage <= KhatmaStore.pageCount &&
      firstPage <= currentPage;

  Map<String, dynamic> toJson() => {
    'firstPage': firstPage,
    'currentPage': currentPage,
  };

  static KhatmaReadingSession? fromJson(Object? value) {
    if (value is! Map) return null;

    final first = value['firstPage'];
    final current = value['currentPage'];

    if (first is! int || current is! int) return null;

    final session = KhatmaReadingSession(
      firstPage: first,
      currentPage: current,
    );

    return session.isValid ? session : null;
  }
}

/// A single local plan. Pages are tracked individually to avoid double-counting.
class KhatmaStore extends ChangeNotifier {
  KhatmaStore._(this._prefs, this._now, this._writePlan);

  static const _key = 'khatma_plan_v1';
  static const pageCount = 604;
  final SharedPreferences _prefs;
  final DateTime Function() _now;

  final Future<bool> Function(String value)? _writePlan;

  KhatmaReadingSession? _readingSession;

  KhatmaReadingSession? get readingSession =>
      isActive ? _readingSession : null;
  DateTime? _start;
  int _duration = 30;

  /// The page the plan began at; those before it were read without the app.
  int _from = 1;
  bool splitByPrayers = true;
  final Set<int> _read = {};
  String? _day;
  final List<int> _dailyPages = [];
  int? reminderMinutes;
  final List<KhatmaCompletion> _history = [];
  List<KhatmaCompletion> get history => List.unmodifiable(_history.reversed);

  static Future<KhatmaStore> load({
    DateTime Function()? now,
    Future<bool> Function(String value)? writePlan,
  }) async {
    final store = KhatmaStore.read(await SharedPreferences.getInstance(),
        now: now, writePlan: writePlan);
    publishKhatmaToWidget(store.widgetDays());
    return store;
  }

  /// The plan as it is saved, at once.
  static KhatmaStore read(
    SharedPreferences prefs, {
    DateTime Function()? now,
    Future<bool> Function(String value)? writePlan,
  }) {
    final store = KhatmaStore._(prefs, now ?? DateTime.now, writePlan);
    final raw = store._prefs.getString(_key);
    if (raw != null) {
      try {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        store._start = DateTime.tryParse(data['start'] as String? ?? '');
        store._duration = ((data['duration'] as num?)?.toInt() ?? 30).clamp(1, 604);
        store._read.addAll((data['read'] as List? ?? const []).whereType<num>().map((v) => v.toInt()).where((v) => v >= 1 && v <= pageCount));
        store._from = ((data['from'] as num?)?.toInt() ?? 1).clamp(1, pageCount);
        store.splitByPrayers = data['split'] != false;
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
        store._readingSession = store.isActive
            ? KhatmaReadingSession.fromJson(data['readingSession'])
            : null;

        store._day = data['day'] as String?;
        store._dailyPages.addAll((data['dailyPages'] as List? ?? const []).whereType<num>().map((v) => v.toInt()).where((v) => v >= 1 && v <= pageCount));
      } catch (_) {
        store._start = null;
        store._read.clear();
        store._readingSession = null;
      }
    }
    return store;
  }

  bool get isActive => _start != null && pagesRead < pageCount;
  int get pagesRead => _read.length;
  double get progress => pagesRead / pageCount;
  int get duration => _duration;
  /// Whole days since the plan began, the first day being none.
  int get daysElapsed {
    if (_start == null) return 0;
    final start = DateTime(_start!.year, _start!.month, _start!.day);
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    // Calendar dates, not elapsed hours, avoid daylight-saving errors.
    final elapsed = DateTime.utc(today.year, today.month, today.day)
        .difference(DateTime.utc(start.year, start.month, start.day)).inDays;
    return math.max(0, elapsed);
  }

  int get daysRemaining =>
      _start == null ? 0 : math.max(1, _duration - daysElapsed);

  /// The last day of the plan, or today once its days are over.
  DateTime get finishDate {
    final now = _now();
    return DateTime(now.year, now.month, now.day + daysRemaining - 1);
  }

  /// The pages that the days before today left unread.
  int get pagesLate {
    if (!isActive) return 0;
    final whole = pageCount - _from + 1;
    final due = whole * math.min(daysElapsed, _duration) ~/ _duration;
    return math.max(0, due - (pagesRead - (_from - 1)));
  }

  List<int> unreadUntil(int page) =>
      _remaining.takeWhile((unread) => unread <= page).toList();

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

  /// Each day's portion for the phone's widget, so that it stays right when the
  /// app is not opened. Empty without an active plan.
  List<Map<String, Object>> widgetDays([int count = 14]) {
    if (!isActive) return const [];
    final now = _now();
    final first = DateTime.utc(_start!.year, _start!.month, _start!.day);
    final remaining = pageCount - pagesRead;
    return [
      for (var offset = 0; offset < count; offset++)
        {
          'start': DateTime(now.year, now.month, now.day + offset).millisecondsSinceEpoch / 1000,
          'read': offset == 0 ? todayRead : 0,
          'target': offset == 0
              ? todayTarget
              : (remaining / math.max(1, _duration - math.max(0,
                  DateTime.utc(now.year, now.month, now.day + offset).difference(first).inDays))).ceil(),
        },
    ];
  }

  /// A plan that starts [from] a later page counts those before it as read.
  Future<void> start(int days,
      {int? reminder, int from = 1, bool? split}) async {
    if (days < 1 || days > 604) throw ArgumentError.value(days, 'days');
    if (from < 1 || from > pageCount) throw ArgumentError.value(from, 'from');
    _start = _now();
    _duration = days;
    _from = from;
    splitByPrayers = split ?? splitByPrayers;
    _read
      ..clear()
      ..addAll([for (var page = 1; page < from; page++) page]);
    _readingSession = null;
    _day = null;
    _dailyPages.clear();
    reminderMinutes = reminder;
    await _save();
  }

  /// Restarts the current plan without touching completed history or settings.
  Future<void> resetActivePlan() => _replaceActivePlan(reset: true);

  /// Removes only the active plan. Reminder cancellation is coordinated by UI.
  Future<void> cancelActivePlan() => _replaceActivePlan(reset: false);

  Future<void> _replaceActivePlan({required bool reset}) async {
    if (!isActive) throw StateError('No active Khatma');
    final oldStart = _start;
    final oldFrom = _from;
    final oldDay = _day;
    final oldRead = Set<int>.of(_read);
    final oldDaily = List<int>.of(_dailyPages);
    final oldSession = _readingSession;
    final oldReminder = reminderMinutes;
    _start = reset ? _now() : null;
    _from = 1;
    _read.clear();
    _readingSession = null;
    _day = null;
    _dailyPages.clear();
    if (!reset) reminderMinutes = null;
    try {
      await _save();
    } catch (_) {
      _start = oldStart; _from = oldFrom; _day = oldDay; reminderMinutes = oldReminder;
      _read..clear()..addAll(oldRead);
      _dailyPages..clear()..addAll(oldDaily);
      _readingSession = oldSession;
      rethrow;
    }
  }

  /// Change total duration from the original start, retaining every read page.
  /// A duration already elapsed means the remaining pages are due today.
  Future<void> editPlan(int days,
      {required int? reminder, bool? split}) async {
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
    splitByPrayers = split ?? splitByPrayers;
    await _save();
  }

  /// Saves position without recording any page as read.
  /// Passing null discards the unconfirmed session.
  Future<void> saveReadingSession(
    KhatmaReadingSession? session,
  ) async {
    if (!isActive) return;

    if (session != null && !session.isValid) {
      throw ArgumentError('Invalid reading session');
    }

    final previous = _readingSession;

    if (previous?.firstPage == session?.firstPage &&
        previous?.currentPage == session?.currentPage) {
      return;
    }

    _readingSession = session;

    try {
      await _save();
    } catch (_) {
      _readingSession = previous;
      rethrow;
    }
  }

  bool isPageRead(int page) => _read.contains(page);

  Future<void> markPageRead(int page) async {
    await markPagesRead([page]);
  }

  /// Records only explicitly confirmed pages, never an inferred interval.
  /// Returns the number of newly recorded pages.
  Future<int> markPagesRead(
    Iterable<int> pages, {
    bool finishSession = false,
    KhatmaReadingSession? remainingSession,
  }) async {
    if (!isActive) return 0;

    if (remainingSession != null &&
        (!finishSession || !remainingSession.isValid)) {
      throw ArgumentError('Invalid remaining reading session');
    }

    final confirmed = pages.toSet();

    if (confirmed.isEmpty ||
        confirmed.any((page) => page < 1 || page > pageCount)) {
      return 0;
    }

    confirmed.removeAll(_read);

    if (confirmed.isEmpty &&
        (!finishSession ||
            (_readingSession == null && remainingSession == null))) {
      return 0;
    }

    final previousRead = Set<int>.of(_read);
    final previousDay = _day;
    final previousDaily = List<int>.of(_dailyPages);
    final previousHistory = List<KhatmaCompletion>.of(_history);
    final previousSession = _readingSession;

    if (confirmed.isNotEmpty && _day != _today) {
      final dailyPages = _todayPages;
      _day = _today;

      _dailyPages
        ..clear()
        ..addAll(dailyPages);
    }

    _read.addAll(confirmed);

    final completed = _read.length == pageCount;

    if (completed) {
      _history.add(KhatmaCompletion(
        start: _start!,
        completedAt: _now(),
        plannedDays: _duration,
      ));
    }

    if (completed) {
      _readingSession = null;
    } else if (finishSession) {
      _readingSession = remainingSession;
    }

    try {
      await _save();
    } catch (_) {
      _read
        ..clear()
        ..addAll(previousRead);

      _day = previousDay;

      _dailyPages
        ..clear()
        ..addAll(previousDaily);

      _history
        ..clear()
        ..addAll(previousHistory);

      _readingSession = previousSession;

      rethrow;
    }

    if (completed && reminderMinutes != null) {
      try {
        await prayerNotificationsService.cancelKhatmaReminder();
      } catch (_) {
        // Progress remains saved if notifications are unavailable.
      }
    }

    return confirmed.length;
  }

  Future<void> _save() async {
    final value = jsonEncode({
      'start': _start?.toIso8601String(),
      'duration': _duration,
      'from': _from,
      'split': splitByPrayers,
      'read': _read.toList()..sort(),
      'day': _day,
      'dailyPages': _dailyPages,
      'reminderMinutes': reminderMinutes,
      'history': _history.map((e) => e.toJson()).toList(),
      'readingSession': _readingSession?.toJson(),
    });

    try {
      final saved = await (
        _writePlan?.call(value) ??
        _prefs.setString(_key, value)
      );

      if (!saved) {
        throw StateError('Khatma plan storage failed');
      }
    } catch (_) {
      try {
        await _prefs.reload();
      } catch (_) {
        // The original storage error remains visible to the caller.
      }

      rethrow;
    }

    publishKhatmaToWidget(widgetDays());
    notifyListeners();
  }
}
