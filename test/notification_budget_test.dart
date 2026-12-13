import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';

void main() {
  test('no slots are reserved for disabled optional reminders', () {
    expect(prayerNotificationBudget([]), 64);
    expect(prayerNotificationBudget([42000]), 63);
    expect(prayerNotificationBudget([42000, 44000, 44001]), 61);
    expect(prayerNotificationBudget([42000, 43000, 43001, 43002, 44000, 44001]), 58);
    expect(prayerNotificationBudget([42000, 42000]), 63);
    expect(prayerNotificationBudget(List.generate(64, (i) => 50000 + i)), 0);
  });
}
