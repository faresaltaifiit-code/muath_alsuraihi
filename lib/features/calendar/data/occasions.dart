import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/notification_plan.dart';
import '../../../core/services/umm_al_qura.dart';
import '../../../core/utils/arabic_date.dart';

/// Something the reader wrote on a day. It belongs to the civil day, so that an
/// appointment stays where it is when a Hijri month is announced late.
class Occasion {
  const Occasion({required this.slot, required this.title, required this.date});

  /// Its place among the requests of the phone, never shared with another.
  final int slot;
  final String title;
  final DateTime date;

  Occasion copyWith({String? title, DateTime? date}) =>
      Occasion(slot: slot, title: title ?? this.title, date: date ?? this.date);
}

const _key = 'occasions_v1';

/// The most that are kept, each with two requests of its own.
const maxOccasions = 500;

/// All that was written, by day. What cannot be read is left out.
List<Occasion> readOccasions(SharedPreferences prefs) {
  try {
    return [
      for (final row in jsonDecode(prefs.getString(_key) ?? '[]') as List)
        if (row case {'slot': final int slot, 'title': final String title, 'date': final String date})
          if (DateTime.tryParse(date) case final date?)
            Occasion(slot: slot, title: title, date: DateTime(date.year, date.month, date.day)),
    ]..sort((a, b) => a.date.compareTo(b.date));
  } on FormatException {
    return [];
  }
}

Future<void> writeOccasions(SharedPreferences prefs, List<Occasion> occasions) => prefs.setString(
    _key,
    jsonEncode([
      for (final item in occasions)
        {'slot': item.slot, 'title': item.title, 'date': item.date.toIso8601String().substring(0, 10)},
    ]));

/// The first place that nothing has, or null where all are taken.
int? freeSlot(List<Occasion> occasions) {
  final taken = {for (final item in occasions) item.slot};
  for (var slot = 0; slot < maxOccasions; slot++) {
    if (!taken.contains(slot)) return slot;
  }
  return null;
}

/// The evening before at nine, and the morning of the day at nine.
List<NotificationCandidate> occasionCandidates(
        List<Occasion> occasions, HijriCalendar calendar, DateTime now) =>
    [
      for (final item in occasions)
        for (final (index, time, word) in [
          (0, DateTime(item.date.year, item.date.month, item.date.day - 1, 21), 'غدًا'),
          (1, DateTime(item.date.year, item.date.month, item.date.day, 9), 'اليوم'),
        ])
          if (time.isAfter(now))
            NotificationCandidate(
              id: 46000 + item.slot * 2 + index,
              time: time,
              family: NotificationFamily.occasion,
              title: '$word: ${item.title}',
              body: [
                arabicWeekdays[item.date.weekday - 1],
                ?calendar.dayMonthOf(item.date),
                arabicDayMonth(item.date),
              ].join(' · '),
              payload: 'open_calendar',
            ),
    ];
