import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'umm_al_qura.dart';

/// Asks when the present and the coming Hijri month were announced in Saudi
/// Arabia, so that the calendar corrects itself after the moon is sighted.
///
/// AlAdhan publishes the starts given by the High Judicial Council. Only the
/// name of the month is sent. The calendar works without it: whatever fails or
/// makes no sense leaves the printed Umm al-Qura date in place.
class HijriAnnouncements {
  HijriAnnouncements({http.Client? client}) : _client = client;

  final http.Client? _client;
  static const _storageKey = 'hijri_announced_v1';
  static const _pause = Duration(hours: 1);
  DateTime? _asked;

  Future<HijriCalendar> saved() async {
    final raw = (await SharedPreferences.getInstance()).getString(_storageKey);
    if (raw == null) return const HijriCalendar();
    try {
      return HijriCalendar({
        for (final MapEntry(:key, :value) in (jsonDecode(raw) as Map<String, dynamic>).entries)
          int.parse(key): value as int,
      });
    } catch (_) {
      return const HijriCalendar();
    }
  }

  /// The corrected calendar, or null when there is nothing new.
  Future<HijriCalendar?> refresh(HijriCalendar calendar, DateTime now) async {
    final asked = _asked;
    if (asked != null && now.difference(asked).abs() < _pause) return null;
    final today = calendar.dateOf(now);
    if (today == null) return null;
    _asked = now;
    final months = [
      (today.year, today.month),
      today.month == 12 ? (today.year + 1, 1) : (today.year, today.month + 1),
    ];
    final found = <int, int>{};
    for (final (year, month) in months) {
      final shift = await _shiftOf(year, month);
      if (shift == null) {
        // Without an answer the next opening of the app asks again.
        _asked = null;
        return null;
      }
      found[HijriCalendar.monthKey(year, month)] = shift;
    }
    final present = HijriCalendar.monthKey(today.year, today.month);
    final next = <int, int>{
      for (final MapEntry(:key, :value) in calendar.announced.entries)
        if (key == present - 1) key: value,
      for (final MapEntry(:key, :value) in found.entries)
        if (value != 0) key: value,
    };
    final old = calendar.announced;
    if (next.length == old.length && next.entries.every((entry) => old[entry.key] == entry.value)) {
      return null;
    }
    await (await SharedPreferences.getInstance()).setString(_storageKey,
        jsonEncode({for (final entry in next.entries) '${entry.key}': entry.value}));
    return HijriCalendar(next);
  }

  Future<int?> _shiftOf(int year, int month) async {
    final printed = HijriCalendar.printedStart(year, month);
    if (printed == null) return null;
    final client = _client ?? http.Client();
    try {
      final response = await client.get(Uri.https('api.aladhan.com',
          '/v1/hToG/01-${month.toString().padLeft(2, '0')}-$year',
          {'calendarMethod': 'HJCoSA'})).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final data = (jsonDecode(response.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      final hijri = data['hijri'] as Map<String, dynamic>;
      if (int.parse('${hijri['year']}') != year ||
          (hijri['month'] as Map<String, dynamic>)['number'] != month) {
        return null;
      }
      final [day, gregorianMonth, gregorianYear] =
          ((data['gregorian'] as Map<String, dynamic>)['date'] as String).split('-').map(int.parse).toList();
      final shift = DateTime.utc(gregorianYear, gregorianMonth, day)
          .difference(DateTime.utc(printed.year, printed.month, printed.day)).inDays;
      // The moon is never more than a day away from the printed calendar.
      return shift.abs() <= 1 ? shift : null;
    } catch (_) {
      return null;
    } finally {
      if (_client == null) client.close();
    }
  }
}
