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
}
