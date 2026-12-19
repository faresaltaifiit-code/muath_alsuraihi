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

  test('records multiple sessions without counting pages twice', () async {
    final plan = await KhatmaStore.load();
    await plan.start(30);

    expect(await plan.markPagesRead(
      List.generate(9, (i) => i + 1),
    ), 9);

    expect(plan.pagesRead, 9);
    expect(plan.todayRead, 9);
    expect(plan.nextPage, 10);

    expect(await plan.markPagesRead(
      List.generate(8, (i) => i + 8),
    ), 6);

    expect(plan.pagesRead, 15);
    expect(plan.todayRead, 15);
    expect(plan.nextPage, 16);

    expect(await plan.markPagesRead([9, 9, 15]), 0);

    final restored = await KhatmaStore.load();
    expect(restored.pagesRead, 15);
    expect(restored.nextPage, 16);
    expect(restored.todayRead, 15);

    plan.dispose();
    restored.dispose();
  });

  test('preserves skipped pages and resumes at first unread page', () async {
    final plan = await KhatmaStore.load();
    await plan.start(30);

    expect(await plan.markPagesRead([1, 2, 3, 9]), 4);

    expect(plan.nextPage, 4);
    expect(plan.isPageRead(9), isTrue);
    expect(plan.isPageRead(4), isFalse);
    expect(plan.isPageRead(8), isFalse);

    expect(await plan.markPagesRead([4, 5, 6, 7, 8, 9]), 5);

    expect(plan.pagesRead, 9);
    expect(plan.nextPage, 10);

    plan.dispose();
  });

  test('rejects invalid batch without partial progress', () async {
    final plan = await KhatmaStore.load();
    await plan.start(30);

    expect(await plan.markPagesRead([1, 0, 2]), 0);
    expect(await plan.markPagesRead([1, 605]), 0);
    expect(await plan.markPagesRead([]), 0);
    expect(plan.pagesRead, 0);
    expect(plan.nextPage, 1);

    plan.dispose();
  });

  test('extra reading is credited without overflowing daily target', () async {
    final plan = await KhatmaStore.load();
    await plan.start(30);

    expect(plan.todayTarget, 21);

    expect(await plan.markPagesRead(
      List.generate(25, (i) => i + 1),
    ), 25);

    expect(plan.pagesRead, 25);
    expect(plan.todayTarget, 21);
    expect(plan.todayRead, 21);
    expect(plan.nextPage, 26);

    plan.dispose();
  });

  test('new day reallocates unread pages after partial sessions', () async {
    var now = DateTime(2026, 12, 1, 20);
    final plan = await KhatmaStore.load(now: () => now);

    await plan.start(30);
    await plan.markPagesRead(List.generate(9, (i) => i + 1));

    now = DateTime(2026, 12, 2, 5);

    expect(plan.todayStart, 10);
    expect(plan.todayRead, 0);

    expect(await plan.markPagesRead([10, 11, 12]), 3);

    expect(plan.pagesRead, 12);
    expect(plan.todayRead, 3);
    expect(plan.nextPage, 13);

    final restored = await KhatmaStore.load(now: () => now);
    expect(restored.pagesRead, 12);
    expect(restored.todayRead, 3);
    expect(restored.nextPage, 13);

    plan.dispose();
    restored.dispose();
  });

  test('batch completion creates exactly one history entry', () async {
    final plan = await KhatmaStore.load();

    await plan.start(30);

    expect(await plan.markPagesRead(
      List.generate(604, (i) => i + 1),
    ), 604);

    expect(plan.pagesRead, 604);
    expect(plan.isActive, isFalse);
    expect(plan.progress, 1.0);
    expect(plan.history.length, 1);

    expect(await plan.markPagesRead([603, 604]), 0);
    expect(plan.history.length, 1);

    final restored = await KhatmaStore.load();
    expect(restored.history.length, 1);
    expect(restored.pagesRead, 604);

    await restored.start(30);
    expect(restored.pagesRead, 0);
    expect(restored.history.length, 1);

    plan.dispose();
    restored.dispose();
  });

  test('unconfirmed session survives reload without counting reading', () async {
    final plan = await KhatmaStore.load();

    await plan.start(30);
    await plan.markPagesRead([1, 2, 3, 4, 5]);

    await plan.saveReadingSession(
      const KhatmaReadingSession(
        firstPage: 6,
        currentPage: 9,
      ),
    );

    expect(plan.pagesRead, 5);
    expect(plan.todayRead, 5);
    expect(plan.nextPage, 6);

    plan.dispose();

    final prefs = await SharedPreferences.getInstance();

    await prefs.setInt('qcf4_last_page', 200);
    await prefs.setString(
      'mushaf_reading_position',
      jsonEncode({'page': 200}),
    );

    final restored = await KhatmaStore.load();

    expect(restored.readingSession?.firstPage, 6);
    expect(restored.readingSession?.currentPage, 9);
    expect(restored.pagesRead, 5);
    expect(restored.nextPage, 6);

    restored.dispose();
  });

  test('confirmation saves progress and clears session together', () async {
    final plan = await KhatmaStore.load();

    await plan.start(30);
    await plan.markPagesRead([1, 2, 3, 4, 5]);

    await plan.saveReadingSession(
      const KhatmaReadingSession(
        firstPage: 6,
        currentPage: 9,
      ),
    );

    expect(
      await plan.markPagesRead(
        [6, 7, 8, 9],
        finishSession: true,
      ),
      4,
    );

    expect(plan.readingSession, isNull);
    expect(plan.pagesRead, 9);
    expect(plan.nextPage, 10);

    final restored = await KhatmaStore.load();

    expect(restored.readingSession, isNull);
    expect(restored.pagesRead, 9);
    expect(restored.nextPage, 10);

    expect(
      await restored.markPagesRead(
        [6, 7, 8, 9],
        finishSession: true,
      ),
      0,
    );

    plan.dispose();
    restored.dispose();
  });

  test('session rejects invalid bounds and resets with new plan', () async {
    final plan = await KhatmaStore.load();

    await plan.start(30);

    await expectLater(
      plan.saveReadingSession(
        const KhatmaReadingSession(
          firstPage: 9,
          currentPage: 6,
        ),
      ),
      throwsArgumentError,
    );

    await expectLater(
      plan.saveReadingSession(
        const KhatmaReadingSession(
          firstPage: 604,
          currentPage: 605,
        ),
      ),
      throwsArgumentError,
    );

    await plan.saveReadingSession(
      const KhatmaReadingSession(
        firstPage: 1,
        currentPage: 9,
      ),
    );

    await plan.editPlan(15, reminder: null);

    expect(plan.readingSession?.currentPage, 9);
    expect(plan.pagesRead, 0);

    await plan.start(7);

    expect(plan.readingSession, isNull);
    expect(plan.pagesRead, 0);

    final restored = await KhatmaStore.load();

    expect(restored.readingSession, isNull);
    expect(restored.pagesRead, 0);
    expect(restored.duration, 7);

    plan.dispose();
    restored.dispose();
  });

  test('failed session write restores previous reading position', () async {
    final plan = await KhatmaStore.load();

    await plan.start(30);

    await plan.saveReadingSession(
      const KhatmaReadingSession(
        firstPage: 1,
        currentPage: 3,
      ),
    );

    plan.dispose();

    final failing = await KhatmaStore.load(
      writePlan: (_) async => false,
    );

    await expectLater(
      failing.saveReadingSession(
        const KhatmaReadingSession(
          firstPage: 1,
          currentPage: 9,
        ),
      ),
      throwsStateError,
    );

    expect(failing.readingSession?.currentPage, 3);
    expect(failing.pagesRead, 0);

    final restored = await KhatmaStore.load();

    expect(restored.readingSession?.currentPage, 3);
    expect(restored.pagesRead, 0);

    failing.dispose();
    restored.dispose();
  });

  test('failed confirmation preserves progress and pending session', () async {
    final plan = await KhatmaStore.load();

    await plan.start(30);
    await plan.markPagesRead([1, 2, 3, 4, 5]);

    await plan.saveReadingSession(
      const KhatmaReadingSession(
        firstPage: 6,
        currentPage: 9,
      ),
    );

    plan.dispose();

    final failing = await KhatmaStore.load(
      writePlan: (_) async => false,
    );

    await expectLater(
      failing.markPagesRead(
        [6, 7, 8, 9],
        finishSession: true,
      ),
      throwsStateError,
    );

    expect(failing.pagesRead, 5);
    expect(failing.todayRead, 5);
    expect(failing.nextPage, 6);
    expect(failing.readingSession?.currentPage, 9);

    final restored = await KhatmaStore.load();

    expect(restored.pagesRead, 5);
    expect(restored.readingSession?.firstPage, 6);
    expect(restored.readingSession?.currentPage, 9);

    failing.dispose();
    restored.dispose();
  });

  test('partial confirmation retains the current page', () async {
    final plan = await KhatmaStore.load();

    await plan.start(30);
    await plan.markPagesRead([1, 2, 3, 4, 5]);

    await plan.saveReadingSession(
      const KhatmaReadingSession(
        firstPage: 6,
        currentPage: 9,
      ),
    );

    expect(
      await plan.markPagesRead(
        [6, 7, 8],
        finishSession: true,
        remainingSession: const KhatmaReadingSession(
          firstPage: 9,
          currentPage: 9,
        ),
      ),
      3,
    );

    plan.dispose();

    final restored = await KhatmaStore.load();

    expect(restored.pagesRead, 8);
    expect(restored.todayRead, 8);
    expect(restored.nextPage, 9);
    expect(restored.isPageRead(9), isFalse);

    expect(restored.readingSession?.firstPage, 9);
    expect(restored.readingSession?.currentPage, 9);

    expect(
      await restored.markPagesRead(
        [9],
        finishSession: true,
      ),
      1,
    );

    expect(restored.pagesRead, 9);
    expect(restored.nextPage, 10);
    expect(restored.readingSession, isNull);

    restored.dispose();
  });

  test('failed partial confirmation preserves original session', () async {
    final plan = await KhatmaStore.load();

    await plan.start(30);
    await plan.markPagesRead([1, 2, 3, 4, 5]);

    await plan.saveReadingSession(
      const KhatmaReadingSession(
        firstPage: 6,
        currentPage: 9,
      ),
    );

    plan.dispose();

    final failing = await KhatmaStore.load(
      writePlan: (_) async => false,
    );

    await expectLater(
      failing.markPagesRead(
        [6, 7, 8],
        finishSession: true,
        remainingSession: const KhatmaReadingSession(
          firstPage: 9,
          currentPage: 9,
        ),
      ),
      throwsStateError,
    );

    expect(failing.pagesRead, 5);
    expect(failing.nextPage, 6);
    expect(failing.readingSession?.firstPage, 6);
    expect(failing.readingSession?.currentPage, 9);

    failing.dispose();

    final restored = await KhatmaStore.load();

    expect(restored.pagesRead, 5);
    expect(restored.nextPage, 6);
    expect(restored.readingSession?.firstPage, 6);
    expect(restored.readingSession?.currentPage, 9);

    restored.dispose();
  });

  test('an older plan keeps its pages and takes the new settings', () async {
    SharedPreferences.setMockInitialValues({
      'khatma_plan_v1': '{"start":"2026-12-01T00:00:00.000","duration":30,"read":[1,2,3]}',
    });
    final store = await KhatmaStore.load(now: () => DateTime(2026, 12, 4));
    expect((store.pagesRead, store.splitByPrayers), (3, true));
    expect(store.finishDate, DateTime(2026, 12, 30));
    // Three days at 604 / 30 pages were due, and three pages were read.
    expect(store.pagesLate, 57);
    store.dispose();
  });

  test('a plan from a later page survives reloading, and starting over clears it', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await KhatmaStore.load(now: () => DateTime(2026, 12, 1));
    await store.start(10, from: 505, split: false);
    expect((store.pagesRead, store.todayStart, store.todayTarget), (504, 505, 10));
    final loaded = await KhatmaStore.load(now: () => DateTime(2026, 12, 3));
    expect((loaded.pagesLate, loaded.splitByPrayers), (20, false));
    await loaded.resetActivePlan();
    expect((loaded.pagesRead, loaded.pagesLate), (0, 0));
    expect(() => loaded.start(10, from: 605), throwsArgumentError);
  });
}
