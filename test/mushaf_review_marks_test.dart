import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:muath_alsuraihi/features/mushaf/data/mushaf_review_marks.dart';

void main() {
  test('review marks preserve independent words and update and remove colors', () async {
    SharedPreferences.setMockInitialValues({'qcf4_last_page': 22});
    final prefs = await SharedPreferences.getInstance();
    final store = MushafReviewMarkStore(prefs);
    const first = MushafReviewMark(page: 3, surah: 2, verse: 6, word: 3, color: MushafReviewColor.gold);
    const second = MushafReviewMark(page: 3, surah: 2, verse: 6, word: 4, color: MushafReviewColor.green);
    await Future.wait([store.save(first), store.save(second)]);
    expect(MushafReviewMarkStore(prefs).read().length, 2);
    await store.save(const MushafReviewMark(page: 3, surah: 2, verse: 6, word: 3, color: MushafReviewColor.red));
    expect(store.read().first.color, MushafReviewColor.red);
    await store.remove(first.id);
    expect(store.read().single.id, second.id);
    expect(prefs.getInt('qcf4_last_page'), 22);
  });

  test('invalid or corrupt entries never become review marks', () async {
    SharedPreferences.setMockInitialValues({MushafReviewMarkStore.key: '[{"page":0},null]'});
    final store = MushafReviewMarkStore(await SharedPreferences.getInstance());
    expect(store.read(), isEmpty);
    expect(() => store.save(const MushafReviewMark(page: 605, surah: 2, verse: 1, word: 1, color: MushafReviewColor.gold)), throwsArgumentError);
  });
}
