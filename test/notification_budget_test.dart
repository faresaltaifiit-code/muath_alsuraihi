import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';

void main() {
  test('dhikr reminders count towards total budget without removing khatma', () {
    expect(prayerNotificationBudget([42000, 44000, 44001]), 58);
    expect(prayerNotificationBudget([42000, 43000, 43001, 43002, 44000, 44001]), 58);
  });
  test('reserves space for khatma and three independent reminders', () {
    expect(prayerNotificationBudget([]), 60);
    expect(prayerNotificationBudget([42000]), 60);
    expect(prayerNotificationBudget([42000, 43000, 43001, 43002]), 60);
    expect(prayerNotificationBudget([42000, 43000, 43001, 43002, 999]), 59);
    expect(prayerNotificationBudget(List.generate(64, (i) => 50000 + i)), 0);
  });
}
