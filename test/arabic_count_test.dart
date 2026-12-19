import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/utils/arabic_count.dart';
import 'package:muath_alsuraihi/core/utils/arabic_date.dart';

void main() {
  test('the noun alone follows the number shown beside it', () {
    String khatmas(int count) => arabicNoun(count,
        one: 'ختمة', two: 'ختمتان', few: 'ختمات', many: 'ختمة');
    expect([1, 2, 3, 10, 11, 100, 103].map(khatmas),
        ['ختمة', 'ختمتان', 'ختمات', 'ختمات', 'ختمة', 'ختمة', 'ختمات']);
  });

  test('the counted noun follows its number', () {
    expect([for (final n in [1, 2, 3, 10, 11, 21, 100, 103, 604]) pagesCount(n)], [
      'صفحة واحدة', 'صفحتين', '3 صفحات', '10 صفحات', '11 صفحة',
      '21 صفحة', '100 صفحة', '103 صفحات', '604 صفحات',
    ]);
    expect([for (final n in [5, 10, 15]) minutesCount(n)],
        ['5 دقائق', '10 دقائق', '15 دقيقة']);
    expect([for (final n in [2, 7, 30, 302]) daysCount(n)],
        ['يومان', '7 أيام', '30 يومًا', '302 يوم']);
    expect(surahsCount(114), '114 سورة');
  });

  test('a date is written with its Arabic month', () {
    expect(arabicDayMonth(DateTime(2027, 1, 10), weekday: true), 'الأحد 10 يناير');
  });
}
