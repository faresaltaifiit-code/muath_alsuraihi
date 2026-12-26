const arabicWeekdays = [
  'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد',
];

const arabicMonths = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

/// «10 يناير», or «الأحد 10 يناير» with its [weekday].
String arabicDayMonth(DateTime date, {bool weekday = false}) =>
    '${weekday ? '${arabicWeekdays[date.weekday - 1]} ' : ''}'
    '${date.day} ${arabicMonths[date.month - 1]}';

/// «يناير 2027».
String arabicMonthYear(DateTime date) => '${arabicMonths[date.month - 1]} ${date.year}';
