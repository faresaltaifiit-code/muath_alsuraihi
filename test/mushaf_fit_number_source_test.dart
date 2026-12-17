import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_safe_fit_bounds.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_side_marks.dart';

void main() {
  test('every page is fitted to its lines only, without the printed header', () {
    expect(mushafSafeFitBounds.length, 604);
    for (final MapEntry(key: page, value: lines) in mushafSafeFitBounds.entries) {
      if (page <= 2) continue;
      // The header is printed above 495 and the number below 36.
      expect(lines.top, greaterThan(60), reason: 'page $page');
      expect(lines.bottom, lessThan(490), reason: 'page $page');
      expect(lines.height, inInclusiveRange(398, 420), reason: 'page $page');
    }
  });

  test('the margin marks are named as the Mushaf prints them', () {
    expect([for (var page = 1; page <= 604; page++) ?mushafSideMark(page)].length, 252);
    expect(mushafSideMark(1), isNull);
    expect(mushafSideMark(285), isNull);
    for (final (page, name) in const [
      (5, 'ربع الحزب ١'),
      (11, 'الحزب ٢'),
      (22, 'الجزء ٢ · الحزب ٣'),
      (176, 'سجدة'),
      (272, 'الحزب ٢٨ · سجدة'),
      (289, 'ثلاثة أرباع الحزب ٢٩'),
      (293, 'سجدة · سكتة لطيفة على ألف عوجا'),
      (454, 'ربع الحزب ٤٦ · سجدة'),
      (519, 'ثلاثة أرباع الحزب ٥٢'),
      (582, 'الجزء ٣٠ · الحزب ٥٩'),
      (600, 'ثلاثة أرباع الحزب ٦٠'),
    ]) {
      expect(mushafSideMark(page), name, reason: 'page $page');
    }
  });
}
