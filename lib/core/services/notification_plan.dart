/// Candidate requests retain their stable identifiers and user preferences.
enum NotificationFamily { prayer, firstAdhan, preAdhan, dhikr, nafila, friday, khatma, reading, occasion, ramadan, siraj }

enum PrayerNotificationKind { adhan, iqama, preAdhan }

class NotificationCandidate {
  const NotificationCandidate({required this.id, required this.time, required this.family, this.title = '', this.body = '', this.payload, this.sound, this.repeats = false, this.recurrence, this.prayerKind});
  final int id;
  final DateTime time;
  final NotificationFamily family;
  final String title, body;
  final String? payload, sound, recurrence;
  final bool repeats;
  final PrayerNotificationKind? prayerKind;

  NotificationCandidate at(DateTime value) => NotificationCandidate(
    id: id, time: value, family: family, title: title, body: body,
    payload: payload, sound: sound, repeats: repeats, recurrence: recurrence,
    prayerKind: prayerKind,
  );

  Map<String, Object?> toJson() => {
    'id': id, 'time': time.millisecondsSinceEpoch, 'family': family.name,
    'title': title, 'body': body, 'payload': payload, 'sound': sound,
    'repeats': repeats, 'recurrence': recurrence, 'prayerKind': prayerKind?.name,
  };

  factory NotificationCandidate.fromJson(Map<String, dynamic> json) => NotificationCandidate(
    id: json['id'] as int, time: DateTime.fromMillisecondsSinceEpoch(json['time'] as int),
    family: NotificationFamily.values.byName(json['family'] as String),
    title: json['title'] as String, body: json['body'] as String,
    payload: json['payload'] as String?, sound: json['sound'] as String?,
    repeats: json['repeats'] as bool, recurrence: json['recurrence'] as String?,
    prayerKind: json['prayerKind'] == null ? null : PrayerNotificationKind.values.byName(json['prayerKind'] as String),
  );
}

/// Prayer events are allocated first. Other enabled families receive one slot
/// per round, ordered by their next due event, until the device budget is full.
List<NotificationCandidate> allocateNotificationPlan({required Iterable<NotificationCandidate> candidates, required int externalPending, DateTime? now, int? protectedPrayerCount, int capacity = 64}) {
  if (externalPending < 0 || externalPending > capacity) throw ArgumentError('Invalid pending count');
  final instant = now ?? DateTime.now();
  final all = candidates.where((candidate) => candidate.time.isAfter(instant)).toList();
  if (all.map((candidate) => candidate.id).toSet().length != all.length) throw ArgumentError('Duplicate notification ID');
  final groups = <NotificationFamily, List<NotificationCandidate>>{
    for (final family in NotificationFamily.values) family: all.where((candidate) => candidate.family == family).toList()..sort((a, b) => a.time.compareTo(b.time)),
  };
  final result = <NotificationCandidate>[];
  final limit = capacity - externalPending;
  final prayers = groups[NotificationFamily.prayer]!;
  final protected = protectedPrayerCount ?? limit;
  if (protected < 0) throw ArgumentError('Invalid protected prayer count');
  final firstCount = protected.clamp(0, limit).toInt();
  result.addAll(prayers.take(firstCount));
  if (result.length < limit) result.addAll(groups[NotificationFamily.firstAdhan]!.take(limit - result.length));
  if (protectedPrayerCount != null && result.length < limit) {
    final fixed = [...groups[NotificationFamily.friday]!, ...groups[NotificationFamily.khatma]!]
      ..sort((a, b) => a.time.compareTo(b.time));
    result.addAll(fixed.take(limit - result.length));
    groups[NotificationFamily.friday]!.clear();
    groups[NotificationFamily.khatma]!.clear();
  }
  // At most one per individual reminder stream per round. In particular,
  // morning/evening and duha/qiyam do not starve one another.
  final optional = <String, List<NotificationCandidate>>{};
  for (final family in NotificationFamily.values.where((f) => f != NotificationFamily.prayer && f != NotificationFamily.firstAdhan)) {
    for (final candidate in groups[family]!) {
      final stream = switch (family) {
        NotificationFamily.dhikr => candidate.id >= 44000 && candidate.id < 44014 ? 'dhikr:${candidate.id % 2}' : family.name,
        NotificationFamily.nafila => candidate.id >= 43200 && candidate.id < 43260 ? 'nafila:${(candidate.id - 43200) ~/ 20}' : candidate.id >= 43000 && candidate.id <= 43002 ? 'nafila:${candidate.id - 43000}' : family.name,
        NotificationFamily.friday => [45000, 45101, 45102].contains(candidate.id) ? 'friday:${candidate.id}' : family.name,
        _ => family.name,
      };
      (optional[stream] ??= []).add(candidate);
    }
  }
  // Protect the minimum core prayer horizon, then allocate optional streams
  // fairly; remaining slots extend the prayer horizon.
  while (result.length < limit) {
    final heads = optional.entries.where((entry) => entry.value.isNotEmpty).toList()..sort((a, b) => a.value.first.time.compareTo(b.value.first.time));
    if (heads.isEmpty) break;
    for (final entry in heads) {
      if (result.length == limit) break;
      result.add(entry.value.removeAt(0));
    }
  }
  result.addAll(prayers.skip(firstCount).take(limit - result.length));
  return List.unmodifiable(result);
}
