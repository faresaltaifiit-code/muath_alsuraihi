import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';

void main() {
  test('only Friday dhuhr is replaced with approximate Friday wording', () {
    final friday = DateTime(2026, 12, 11, 12);
    expect(isApproximateFridayPrayer(PrayerName.dhuhr, friday), isTrue);
    expect(isApproximateFridayPrayer(PrayerName.asr, friday), isFalse);
    expect(isApproximateFridayPrayer(PrayerName.dhuhr, friday.add(const Duration(days: 1))), isFalse);
    final before = fridayPrayerNotificationText(reminder: true, minutes: 15);
    final at = fridayPrayerNotificationText(reminder: false);
    expect(at.title, 'الأذان الثاني لصلاة الجمعة');
    final iqama = fridayPrayerNotificationText(reminder: false, iqama: true);
    for (final message in [before, at, iqama]) {
      expect(message.title, contains('الجمعة'));
      expect(message.body, anyOf(contains('تقريب'), contains('تقدير')));
    }
    expect(before.title, contains('15'));
  });
}
