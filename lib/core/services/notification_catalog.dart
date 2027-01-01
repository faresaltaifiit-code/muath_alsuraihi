import 'dart:convert';

import 'package:timezone/timezone.dart' as tz;

import 'notification_plan.dart';

/// All request IDs created by this feature, including the pre-252 IDs.
/// The diagnostic notification (41064) is deliberately not managed here.
String? notificationScope(int id) {
  if ((id >= 41000 && id < 41064) || (id >= 41100 && id < 41205)) return 'prayer';
  if (id == 42000) return 'khatma';
  if (id >= 43000 && id <= 43002) return 'nafila${id - 43000}';
  if (id >= 43200 && id < 43260) return 'nafila${(id - 43200) ~/ 20}';
  if (id >= 44000 && id < 44014) return id.isEven ? 'dhikrMorning' : 'dhikrEvening';
  if (id == 45200) return 'bedtime';
  if (id >= 45201 && id <= 45205) return 'salawat$id';
  if (id == 45206) return 'renewal';
  if (id >= 45300 && id < 45307) return 'reading';
  if (id == 45000) return 'kahf';
  if (id == 45001 || id == 45101) return 'fridayEvening';
  if (id == 45100) return 'firstAdhan';
  if (id == 45102) return 'fridayLast';
  if (id >= 46000 && id < 47000) return 'occasions';
  if (id >= 47000 && id < 47300) return 'ramadan';
  if (id >= 48000 && id < 49000) return 'siraj';
  return null;
}

/// The catalog is desired intent, not a cache of successfully scheduled IDs.
/// Empty scopes are meaningful: their legacy requests must be removed.
class NotificationCatalog {
  NotificationCatalog([Map<String, List<NotificationCandidate>>? scopes])
      : scopes = scopes == null ? {} : Map.of(scopes);
  final Map<String, List<NotificationCandidate>> scopes;

  factory NotificationCatalog.decode(String? raw) {
    if (raw == null) return NotificationCatalog();
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return NotificationCatalog(decoded.map((key, value) => MapEntry(key,
      (value as List).map((row) => NotificationCandidate.fromJson(Map<String, dynamic>.from(row as Map))).toList(),
    )));
  }

  String encode() => jsonEncode(scopes.map((key, value) => MapEntry(key, value.map((c) => c.toJson()).toList())));

  bool owns(int id) {
    final scope = notificationScope(id);
    return scope != null && scopes.containsKey(scope);
  }

  void replace(Map<String, List<NotificationCandidate>> changes) {
    for (final entry in changes.entries) {
      if (entry.value.any((candidate) => notificationScope(candidate.id) != entry.key)) {
        throw ArgumentError('Notification outside its scope: ${entry.key}');
      }
      scopes[entry.key] = List.of(entry.value);
    }
  }

  /// Fixed recurring reminders survive across their previous next trigger.
  /// Variable prayer / dhikr / nafila reminders must be regenerated, not
  /// repeated at a stale wall clock time.
  Iterable<NotificationCandidate> future(DateTime now) sync* {
    final instant = tz.TZDateTime.from(now, tz.local);
    for (final candidate in scopes.values.expand((list) => list)) {
      if (candidate.recurrence == 'daily' || candidate.recurrence == 'weekly') {
        final original = tz.TZDateTime.from(candidate.time, tz.local);
        var next = tz.TZDateTime(tz.local, instant.year, instant.month, instant.day, original.hour, original.minute, original.second);
        while (!next.isAfter(instant) || (candidate.recurrence == 'weekly' && next.weekday != original.weekday)) {
          next = tz.TZDateTime(tz.local, next.year, next.month, next.day + 1, original.hour, original.minute, original.second);
        }
        yield candidate.at(next);
      } else if (candidate.time.isAfter(now)) {
        yield candidate;
      }
    }
  }
}
