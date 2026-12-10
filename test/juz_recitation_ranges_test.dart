import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_catalog.dart';

void main() {
  test('all juz include exactly the surahs between their opening verses', () {
    const expected = <(int, int)>[
      (1,2), (2,2), (2,3), (3,4), (4,4), (4,5), (5,6), (6,7), (7,8), (8,9),
      (9,11), (11,12), (12,14), (15,16), (17,18), (18,20), (21,22), (23,25), (25,27), (27,29),
      (29,33), (33,36), (36,39), (39,41), (41,45), (46,51), (51,57), (58,66), (67,77), (78,114),
    ];
    for (var juz = 1; juz <= 30; juz++) {
      expect(mushafJuzSurahRange(juz), expected[juz - 1], reason: 'juz $juz');
    }
  });
}
