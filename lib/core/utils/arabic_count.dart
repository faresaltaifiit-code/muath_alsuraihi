/// The counted noun as Arabic requires it: 3 to 10 take the plural, 11 to 99 the
/// singular in the accusative, and the hundreds the plain singular.
String arabicCount(
  int count, {
  required String one,
  required String two,
  required String few,
  required String many,
  String? plain,
}) =>
    switch (count) {
      1 => one,
      2 => two,
      _ => '$count ${arabicNoun(count, one: one, two: two, few: few, many: many, plain: plain)}',
    };

/// The noun alone, for a number shown apart from its word.
String arabicNoun(
  int count, {
  required String one,
  required String two,
  required String few,
  required String many,
  String? plain,
}) =>
    switch (count) {
      1 => one,
      2 => two,
      _ => switch (count % 100) {
          >= 3 && <= 10 => few,
          >= 11 => many,
          _ => plain ?? many,
        },
    };

/// [two] is «صفحتان» as a subject, and «صفحتين» after a preposition or a verb.
String pagesCount(int count, {String two = 'صفحتين'}) => arabicCount(count,
    one: 'صفحة واحدة', two: two, few: 'صفحات', many: 'صفحة');

String minutesCount(int count) => arabicCount(count,
    one: 'دقيقة واحدة', two: 'دقيقتين', few: 'دقائق', many: 'دقيقة');

String daysCount(int count, {String two = 'يومان'}) => arabicCount(count,
    one: 'يوم واحد', two: two, few: 'أيام', many: 'يومًا', plain: 'يوم');

String surahsCount(int count) => arabicCount(count,
    one: 'سورة واحدة', two: 'سورتان', few: 'سور', many: 'سورة');

String wordsCount(int count) => arabicCount(count,
    one: 'كلمة واحدة', two: 'كلمتين', few: 'كلمات', many: 'كلمة');
