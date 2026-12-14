import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/devotional_messages.dart';

void main() {
  test('each group cycles through 30 distinct messages deterministically', () {
    final bodies = <String>{};
    final start = DateTime.utc(2026, 12, 17);
    for (final group in Devotion.values) {
      for (var index = 0; index < 30; index++) {
        final slot = index % 6;
        final offset = group == Devotion.salawat ? (index ~/ 6) * 7 + (slot < 2 ? 0 : 1) : index;
        final date = start.add(Duration(days: offset));
        final message = devotionalMessage(group, date, fridaySlot: slot);
        expect(message.title, isNotEmpty);
        expect(bodies.add(message.body), isTrue);
        expect(devotionalMessage(group, date, fridaySlot: slot), message);
      }
    }
    expect(bodies.length, 180);
  });
}
