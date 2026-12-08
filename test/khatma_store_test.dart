import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/khatma/data/khatma_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('allocates 604 pages and does not count repeated pages', () async {
    final plan = await KhatmaStore.load();
    await plan.start(30);
    expect(plan.todayStart, 1);
    expect(plan.todayTarget, 21);
    await plan.markPageRead(1);
    await plan.markPageRead(1);
    expect(plan.pagesRead, 1);
    expect(plan.todayRead, 1);
    final restored = await KhatmaStore.load();
    expect(restored.pagesRead, 1);
    expect(restored.todayRead, 1);
    expect(restored.todayEnd, 21);
    plan.dispose();
    restored.dispose();
  });

  test('rejects invalid durations and out-of-range pages', () async {
    final plan = await KhatmaStore.load();
    expect(() => plan.start(0), throwsArgumentError);
    await plan.start(7);
    await plan.markPageRead(0);
    await plan.markPageRead(605);
    expect(plan.pagesRead, 0);
    plan.dispose();
  });

  test('redistributes remaining pages after missed days', () async {
    var now = DateTime(2026, 12, 1);
    final plan = await KhatmaStore.load(now: () => now);
    await plan.start(7);
    expect(plan.todayTarget, 87);
    await plan.markPageRead(1);
    now = DateTime(2026, 12, 4);
    expect(plan.daysRemaining, 4);
    expect(plan.todayStart, 2);
    expect(plan.todayTarget, 151);
    expect(plan.todayEnd, 152);
    plan.dispose();
  });

  test('edits duration and reminder without losing progress', () async {
    var now = DateTime(2026, 12, 1);
    final plan = await KhatmaStore.load(now: () => now);
    await plan.start(30);
    await plan.markPageRead(1);
    await plan.markPageRead(2);
    now = DateTime(2026, 12, 3);
    await plan.markPageRead(3);
    await plan.editPlan(15, reminder: 1200);
    expect(plan.pagesRead, 3);
    expect(plan.nextPage, 4);
    expect(plan.duration, 15);
    expect(plan.daysRemaining, 13);
    expect(plan.todayRead, 1);
    expect(plan.todayTarget - plan.todayRead, 47);
    final restored = await KhatmaStore.load(now: () => now);
    expect(restored.pagesRead, 3);
    expect(restored.reminderMinutes, 1200);
    expect(restored.todayRead, 1);
    final target = restored.todayTarget;
    await restored.editPlan(15, reminder: null);
    expect(restored.todayTarget, target);
    expect(restored.reminderMinutes, isNull);
    await expectLater(restored.editPlan(0, reminder: null), throwsArgumentError);
    await expectLater(restored.editPlan(15, reminder: 1440), throwsArgumentError);
    plan.dispose();
    restored.dispose();
  });

  test('expired edited duration makes all unread pages due today', () async {
    var now = DateTime(2026, 12, 1);
    final plan = await KhatmaStore.load(now: () => now);
    await plan.start(30);
    await plan.markPageRead(1);
    now = DateTime(2026, 12, 10);
    await plan.markPageRead(2);
    await plan.editPlan(7, reminder: null);
    expect(plan.daysRemaining, 1);
    expect(plan.pagesRead, 2);
    expect(plan.todayTarget - plan.todayRead, 602);
    plan.dispose();
  });

  test('completion is recorded once and survives a new plan', () async {
    SharedPreferences.setMockInitialValues({
      'khatma_plan_v1': jsonEncode({
        'start': DateTime(2026, 12, 1).toIso8601String(),
        'duration': 7, 'read': [for (var i = 1; i < 604; i++) i],
      }),
    });
    final now = DateTime(2026, 12, 7);
    final plan = await KhatmaStore.load(now: () => now);
    await plan.markPageRead(604);
    await plan.markPageRead(604);
    expect(plan.isActive, isFalse);
    expect(plan.history.length, 1);
    expect(plan.history.single.completedAt, now);
    expect(plan.history.single.actualDays, 7);
    await plan.start(30);
    final restored = await KhatmaStore.load(now: () => now);
    expect(restored.isActive, isTrue);
    expect(restored.pagesRead, 0);
    expect(restored.history.length, 1);
    plan.dispose();
    restored.dispose();
  });

  test('legacy completed plan is preserved without inventing a completion date', () async {
    SharedPreferences.setMockInitialValues({
      'khatma_plan_v1': jsonEncode({
        'start': DateTime(2026, 11, 1).toIso8601String(),
        'duration': 30, 'read': [for (var i = 1; i <= 604; i++) i],
      }),
    });
    final plan = await KhatmaStore.load();
    expect(plan.history.length, 1);
    expect(plan.history.single.completedAt, isNull);
    await plan.start(30);
    final restored = await KhatmaStore.load();
    expect(restored.history.length, 1);
    expect(restored.history.single.completedAt, isNull);
    plan.dispose();
    restored.dispose();
  });
}
