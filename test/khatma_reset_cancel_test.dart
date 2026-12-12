import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/khatma/data/khatma_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('completed history remains intact after resetting and cancelling a later plan', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await KhatmaStore.load(now: () => DateTime(2026, 12, 12));
    await store.start(30);
    await store.markPagesRead(List.generate(604, (i) => i + 1));
    expect(store.history.length, 1);
    await store.start(15);
    await store.resetActivePlan();
    await store.cancelActivePlan();
    expect(store.history.length, 1);
    expect((await KhatmaStore.load()).history.length, 1);
  });
  test('reset preserves duration, reminder, and independent reader data; cancel removes only plan', () async {
    SharedPreferences.setMockInitialValues({'qcf4_last_page': 100, 'qcf4_bookmark_page': 80, 'mushaf_review_marks_v1': 'saved'});
    var now = DateTime(2026, 12, 1);
    final store = await KhatmaStore.load(now: () => now);
    await store.start(30, reminder: 1200);
    await store.markPageRead(1);
    now = DateTime(2026, 12, 12);
    await store.resetActivePlan();
    expect((store.nextPage, store.pagesRead, store.duration, store.daysRemaining, store.reminderMinutes), (1, 0, 30, 30, 1200));
    final prefs = await SharedPreferences.getInstance();
    expect((prefs.getInt('qcf4_last_page'), prefs.getInt('qcf4_bookmark_page'), prefs.getString('mushaf_review_marks_v1')), (100, 80, 'saved'));
    await store.cancelActivePlan();
    expect(store.isActive, isFalse);
    expect(store.reminderMinutes, isNull);
    final restored = await KhatmaStore.load();
    expect(restored.isActive, isFalse);
    expect(prefs.getInt('qcf4_bookmark_page'), 80);
  });
}
