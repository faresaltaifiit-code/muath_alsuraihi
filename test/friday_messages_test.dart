import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/friday_messages.dart';

void main() {
  test('each type cycles through twelve distinct weekly reminders', () {
    for (final kind in FridayMessageKind.values) {
      final start = DateTime(2026, 12, 11);
      final messages = List.generate(13, (i) => fridayMessage(kind, start.add(Duration(days: 7 * i))));
      expect(messages.take(12).toSet().length, 12);
      expect(messages.last, messages.first);
    }
  });
  test('Friday reminders follow local prayer times and chosen first adhan offset', () {
    final times = fridayReminderTimes(fridayDhuhr: DateTime(2026, 12, 18, 12, 15), thursdayMaghrib: DateTime(2026, 12, 17, 17, 40), fridayMaghrib: DateTime(2026, 12, 18, 17, 41), firstAdhanMinutes: 45);
    expect(times.firstAdhan, DateTime(2026, 12, 18, 11, 30));
    expect(times.thursdayEvening, DateTime(2026, 12, 17, 18, 10));
    expect(times.lastHour, DateTime(2026, 12, 18, 16, 41));
  });
}
