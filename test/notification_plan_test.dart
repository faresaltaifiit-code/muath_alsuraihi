import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/notification_plan.dart';

void main() {
  test('prayers have priority and remaining slots cover families fairly', () {
    final now = DateTime(2026, 12, 1);
    final items = <NotificationCandidate>[
      for (var i = 0; i < 58; i++) NotificationCandidate(id: i, time: now.add(Duration(minutes: i + 1)), family: NotificationFamily.prayer),
      for (final family in [NotificationFamily.dhikr, NotificationFamily.nafila, NotificationFamily.friday, NotificationFamily.khatma])
        for (var i = 0; i < 4; i++) NotificationCandidate(id: 100 + family.index * 10 + i, time: now.add(Duration(hours: i + 2)), family: family),
    ];
    final plan = allocateNotificationPlan(candidates: items, externalPending: 2, now: now);
    expect(plan.length, 62);
    expect(plan.where((item) => item.family == NotificationFamily.prayer).length, 58);
    expect(plan.where((item) => item.family != NotificationFamily.prayer).map((item) => item.family).toSet().length, 4);
  });
  test('four activation scenarios use only enabled candidates and prioritize prayer', () {
    final now = DateTime(2026, 12, 1);
    final prayer = [for (var i = 0; i < 50; i++) NotificationCandidate(id: i, time: now.add(Duration(hours: i + 1)), family: NotificationFamily.prayer, title: 'prayer', sound: 'adhan.caf')];
    final dhikr = [for (var i = 0; i < 14; i++) NotificationCandidate(id: 100 + i, time: now.add(Duration(hours: i + 1)), family: NotificationFamily.dhikr)];
    final nafila = [for (var i = 0; i < 14; i++) NotificationCandidate(id: 200 + i, time: now.add(Duration(hours: i + 1)), family: NotificationFamily.nafila)];
    final friday = [NotificationCandidate(id: 300, time: now.add(const Duration(hours: 8)), family: NotificationFamily.firstAdhan), NotificationCandidate(id: 301, time: now.add(const Duration(hours: 9)), family: NotificationFamily.friday)];
    final scenarios = [<NotificationCandidate>[...prayer], [...prayer, ...dhikr], [...prayer, ...nafila], [...prayer, ...dhikr, ...nafila, ...friday]];
    for (final input in scenarios) {
      final result = allocateNotificationPlan(candidates: input, externalPending: 0, now: now);
      expect(result.length, lessThanOrEqualTo(64));
      expect(result.where((item) => item.family == NotificationFamily.prayer).length, 50);
      expect(result.map((item) => item.id).toSet().length, result.length);
      expect(result.first.sound, 'adhan.caf');
    }
    final all = allocateNotificationPlan(candidates: scenarios.last, externalPending: 0, now: now);
    expect(all[50].family, NotificationFamily.firstAdhan);
    expect(all.any((item) => item.family == NotificationFamily.dhikr), isTrue);
    expect(all.any((item) => item.family == NotificationFamily.nafila), isTrue);
  });
}
