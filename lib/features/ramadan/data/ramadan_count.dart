import '../../../core/services/umm_al_qura.dart';
import '../../../core/utils/arabic_count.dart';

/// A number under what it counts, with its noun after it.
typedef RamadanCount = ({String over, String number, String noun});

/// How long it is to Ramadan, or which day of it this is. Null where the
/// calendar does not reach it.
RamadanCount? ramadanCountAt(DateTime now, HijriCalendar calendar) {
  if (calendar.dateOf(now) case (year: _, month: 9, :final day)) {
    return (over: 'اليوم', number: '$day', noun: 'رمضان');
  }
  final left = daysToRamadan(now, calendar);
  if (left == null) return null;
  return (
    over: 'بقي على رمضان',
    // One day and two are said in a word, without a number.
    number: left > 2 ? '$left' : '',
    noun: arabicNoun(left, one: 'يوم واحد', two: 'يومان', few: 'أيام', many: 'يومًا', plain: 'يوم'),
  );
}

/// The days left to the first of the next Ramadan.
int? daysToRamadan(DateTime now, HijriCalendar calendar) {
  for (var days = 1; days <= 385; days++) {
    final date = calendar.dateOf(DateTime(now.year, now.month, now.day + days));
    if (date == null) return null;
    if (date.month == 9 && date.day == 1) return days;
  }
  return null;
}
