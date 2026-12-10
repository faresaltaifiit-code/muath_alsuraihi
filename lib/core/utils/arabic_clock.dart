/// Isolates the period and digits so their visual order is stable in RTL/LTR.
String arabicClock(int hour, int minute) {
  assert(hour >= 0 && hour < 24 && minute >= 0 && minute < 60);
  final displayedHour = hour % 12 == 0 ? 12 : hour % 12;
  final suffix = hour < 12 ? 'ص' : 'م';
  return '\u2066\u2067$suffix\u2069 $displayedHour:${minute.toString().padLeft(2, '0')}\u2069';
}
