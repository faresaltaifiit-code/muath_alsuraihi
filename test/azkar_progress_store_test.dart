import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/features/azkar/azkar_progress_store.dart';

void main() {
  test('daily, period and prayer sessions persist independently', () async {
    SharedPreferences.setMockInitialValues({});
    final first = await AzkarProgressStore.load();
    final day = DateTime(2026, 12, 13);
    final morning = AzkarProgressStore.sessionKey(day, 'الصباح');
    final evening = AzkarProgressStore.sessionKey(day, 'المساء');
    final fajr = AzkarProgressStore.sessionKey(day, 'بعد الصلاة', prayer: 'الفجر');
    final asr = AzkarProgressStore.sessionKey(day, 'بعد الصلاة', prayer: 'العصر');
    final tomorrow = AzkarProgressStore.sessionKey(day.add(const Duration(days: 1)), 'الصباح');
    await first.save(morning, {'word': 2}, 3);
    await first.save(evening, {'word': 1}, 0);
    await first.save(fajr, {'word': 3}, 1);
    final second = await AzkarProgressStore.load();
    expect(second.counts(morning), {'word': 2}); expect(second.index(morning), 3);
    expect(second.counts(evening), {'word': 1}); expect(second.counts(fajr), {'word': 3});
    expect(second.counts(asr), isEmpty); expect(second.counts(tomorrow), isEmpty);
    expect(second.completed(fajr, {'word': 3}), isTrue);
    expect(second.completed(morning, {'word': 3}), isFalse);
  });
}
