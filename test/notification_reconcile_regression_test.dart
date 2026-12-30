import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:muath_alsuraihi/core/services/notification_catalog.dart';
import 'package:muath_alsuraihi/core/constants/adhan_content.dart';
import 'package:muath_alsuraihi/core/services/notification_plan.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';

// This fake models the method-channel boundary, not the Swift implementation.
// It restores only the IDs named in beginNotificationTransaction.
class _Device {
  static const plugin = MethodChannel('dexterous.com/flutter/local_notifications');
  static const native = MethodChannel('com.faresaltaifi.muath_alsuraihi/prayer_notifications');
  final pending = <int, Map<String, dynamic>>{};
  Map<int, Map<String, dynamic>>? _before;
  Set<int> _touched = {};
  int attempts = 0;
  int? failAt;
  int rollbacks = 0;
  int successfulWritesAtFailure = 0;
  int _writes = 0;
  int peak = 0;

  Map<int, Map<String, dynamic>> snapshot() => {
    for (final row in pending.entries) row.key: Map.of(row.value),
  };

  void addExternal(int count) {
    for (var i = 0; i < count; i++) {
      pending[99000 + i] = {'id': 99000 + i, 'title': 'external $i', 'body': 'keep'};
    }
    if (pending.length > peak) peak = pending.length;
  }

  Map<String, dynamic> row(int id, Map<String, dynamic> request) {
    final raw = request['scheduledDateTime'];
    if (raw == null && id >= 99000) {
      return {'identifier': '$id', 'title': request['title'], 'body': request['body'], 'triggerType': 'other', 'repeats': false};
    }
    // Convert the actual wall-clock request, not the expected candidate.
    final local = DateTime.parse(raw as String);
    final zone = tz.getLocation(request['timeZoneName'] as String);
    final date = tz.TZDateTime(zone, local.year, local.month, local.day, local.hour, local.minute, local.second);
    final repeat = request['matchDateTimeComponents'];
    return {
      'identifier': '$id', 'title': request['title'] ?? '', 'body': request['body'] ?? '',
      'payload': request['payload'], 'triggerType': 'calendar', 'repeats': repeat != null,
      'nextMilliseconds': date.millisecondsSinceEpoch, 'timeZone': zone.name,
      'components': <String, int>{
        'hour': date.hour, 'minute': date.minute, 'second': date.second,
        if (repeat == DateTimeComponents.dayOfWeekAndTime.index) 'weekday': date.weekday % 7 + 1,
        if (repeat == null) ...{'year': date.year, 'month': date.month, 'day': date.day},
      },
    };
  }

  void install() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(plugin, (call) async {
      switch (call.method) {
        case 'initialize': return true;
        case 'getNotificationAppLaunchDetails': return null;
        case 'pendingNotificationRequests': return pending.values.toList();
        case 'cancel':
          final arg = call.arguments;
          pending.remove(arg is Map ? arg['id'] : arg);
          return null;
        case 'zonedSchedule':
          attempts++;
          if (attempts == failAt) {
            successfulWritesAtFailure = _writes;
            failAt = null;
            throw PlatformException(code: 'injected_schedule_failure');
          }
          final request = Map<String, dynamic>.from(call.arguments as Map);
          final id = request['id'] as int;
          if (!pending.containsKey(id) && pending.length >= 64) {
            throw PlatformException(code: 'capacity_exceeded');
          }
          pending[id] = request;
          _writes++;
          if (pending.length > peak) peak = pending.length;
          return null;
        default: return null;
      }
    });
    messenger.setMockMethodCallHandler(native, (call) async {
      switch (call.method) {
        case 'getPendingSchedule': return [for (final e in pending.entries) row(e.key, e.value)];
        case 'beginNotificationTransaction':
          expect(_before, isNull, reason: 'No nested native transactions');
          _touched = (call.arguments as List).map((id) => int.parse(id.toString())).toSet();
          _before = snapshot();
          _writes = 0;
          return null;
        case 'commitNotificationTransaction':
          _before = null;
          return null;
        case 'rollbackNotificationTransaction':
          final previous = _before!;
          for (final id in _touched) {
            if (previous.containsKey(id)) {
              pending[id] = Map.of(previous[id]!);
            } else {
              pending.remove(id);
            }
          }
          _before = null;
          rollbacks++;
          return null;
        default: throw MissingPluginException(call.method);
      }
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(plugin, null);
      messenger.setMockMethodCallHandler(native, null);
      debugDefaultTargetPlatformOverride = null;
    });
  }
}

const _catalogKey = 'notification_desired_catalog_v1';

List<PrayerDay> _days({int shift = 0, int count = 8}) {
  final now = DateTime.now();
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  return List.generate(count, (i) {
    final date = DateTime(tomorrow.year, tomorrow.month, tomorrow.day + i);
    return PrayerDay(date: date, sunrise: date.add(Duration(hours: 6, minutes: i + shift)), times: {
      for (final p in PrayerName.values) p: date.add(Duration(hours: [5, 12, 15, 18, 20][p.index], minutes: i + shift)),
    });
  });
}

Future<List<NotificationCandidate>> _refresh(PrayerNotificationsService service, List<PrayerDay> days, {bool complete = true}) => service.reconcileCalendar(
  prayerDays: days.take(6).toList(), calendarDays: days, completeCalendar: complete,
  alertsEnabled: true, iqamaDelays: const {}, preAdhanReminderMinutes: 0,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Device device;
  late PrayerNotificationsService service;

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'prayer_alerts_enabled': true, 'friday_first_enabled': false,
      'friday_evening_enabled': false, 'friday_last_hour_enabled': false,
    });
    device = _Device();
  });

  test('voice changes preserve pending non-adhan requests and roll back on failure', () async {
    device.install();
    service = PrayerNotificationsService(useNativeTransactions: true);
    device.addExternal(1);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('unified_notifications_v255', true);
    await service.scheduleKhatmaReminder(hour: 20, minute: 0);
    await _refresh(service, _days());
    final before = device.snapshot();
    final oldCatalog = prefs.getString(_catalogKey);
    final adhanIds = before.entries.where((e) => e.value['payload'] == 'open_adhan')
        .map((e) => e.key).toSet();
    expect(adhanIds.length, greaterThan(2));
    // Fajr has a voice of its own, which another voice for the rest leaves as it is.
    expect(before.values.where((e) => e['payload'] == 'open_adhan_fajr_farouq'), isNotEmpty);
    expect(before.keys, containsAll([42000, 45000, 45100, 45200]));
    device.failAt = device.attempts + 2;
    await expectLater(service.setAdhanVoices(const AdhanVoices(others: AdhanVoice.nafis)), throwsA(isA<PlatformException>()));
    expect(device.pending, equals(before));
    expect(prefs.getString(_catalogKey), oldCatalog);
    expect(await service.readAdhanVoices(), const AdhanVoices());
    await service.setAdhanVoices(const AdhanVoices(others: AdhanVoice.nafis));
    expect(await service.readAdhanVoices(), const AdhanVoices(others: AdhanVoice.nafis));
    expect(device.pending.keys.toSet(), before.keys.toSet());
    for (final entry in before.entries) {
      if (adhanIds.contains(entry.key)) {
        expect(device.row(entry.key, device.pending[entry.key]!), {
          ...device.row(entry.key, entry.value), 'payload': 'open_adhan_nafis',
        });
      } else {
        expect(device.pending[entry.key], equals(entry.value));
      }
    }
    await service.setAdhanVoices(const AdhanVoices());
    expect(await service.readAdhanVoices(), const AdhanVoices());
    expect(device.pending.keys.toSet(), before.keys.toSet());
    for (final id in adhanIds) {
      expect(device.row(id, device.pending[id]!), equals(device.row(id, before[id]!)));
    }
    expect(device.peak, lessThanOrEqualTo(64));
  });

  test('full queue protects nearest 40 prayer events and all external requests', () async {
    device.install();
    service = PrayerNotificationsService(useNativeTransactions: true);
    device.addExternal(18);
    final days = _days();
    final initial = await _refresh(service, days);
    final protected = initial.where((c) => c.family == NotificationFamily.prayer).toList()..sort((a,b) => a.time.compareTo(b.time));
    expect(protected.length, greaterThanOrEqualTo(40));
    final before = device.snapshot();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('azkar_reminder_morning', true);
    await prefs.setBool('azkar_reminder_evening', true);
    final after = await _refresh(service, days);
    expect(after.where((c) => c.family == NotificationFamily.prayer).length, greaterThanOrEqualTo(40));
    for (final c in protected.take(40)) { expect(device.pending[c.id], before[c.id]); }
    for (var i = 0; i < 18; i++) { expect(device.pending[99000+i], before[99000+i]); }
    expect(after.any((c) => c.family == NotificationFamily.dhikr), isTrue);
    expect(device.pending.length, 64);
    expect(device.peak, lessThanOrEqualTo(64));
  });

  for (final index in [0, 1]) {
    test('failed ${index == 0 ? 'duha' : 'qiyam'} refresh restores actual prior requests and intent', () async {
      device.install();
      service = PrayerNotificationsService(useNativeTransactions: true);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('nafila_daily_bank_$index', 0);
      final days = _days();
      await _refresh(service, days);
      final before = device.snapshot();
      final raw = prefs.getString(_catalogKey);
      expect(before.keys.any((id) => notificationScope(id) == 'nafila$index'), isTrue);
      // Keep prayer dates unchanged and move only the selected nafila stream.
      device.failAt = device.attempts + 2;
      await expectLater(service.reconcileCalendar(
        prayerDays: days.take(6).toList(), calendarDays: _days(shift: 7),
        completeCalendar: true, alertsEnabled: true, iqamaDelays: const {}, preAdhanReminderMinutes: 0,
      ), throwsA(isA<PlatformException>()));
      expect(device.successfulWritesAtFailure, greaterThan(0));
      expect(device.rollbacks, 1);
      expect(device.pending, equals(before));
      expect(prefs.getString(_catalogKey), raw);
      expect(prefs.containsKey('nafila_daily_bank_$index'), isTrue);
    });
  }

  test('failed Kahf time change retains the original weekly pending request', () async {
    device.install();
    service = PrayerNotificationsService(useNativeTransactions: true);
    await service.setFridayReminder(kahf: true, hour: 9, minute: 0);
    final prefs = await SharedPreferences.getInstance();
    final before = device.snapshot();
    expect(before[45000], isNotNull);
    final raw = prefs.getString(_catalogKey);
    device.failAt = device.attempts + 1;
    await expectLater(service.setFridayReminder(kahf: true, hour: 10, minute: 15), throwsA(isA<PlatformException>()));
    expect(device.rollbacks, 1);
    expect(device.pending, equals(before));
    expect(prefs.getInt('friday_kahf_minutes'), 540);
    expect(prefs.getString(_catalogKey), raw);
  });

  test('dhikr intent survives lack of capacity and schedules after a slot opens', () async {
    device.install();
    service = PrayerNotificationsService(useNativeTransactions: true);
    device.addExternal(24);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('azkar_reminder_evening', true);
    final days = _days();
    final first = await _refresh(service, days);
    expect(first.where((c) => c.family == NotificationFamily.prayer).length, 40);
    expect(first.any((c) => c.family == NotificationFamily.dhikr), isFalse);
    expect(prefs.getBool('azkar_reminder_evening'), isTrue);
    final before = device.snapshot();
    device.pending.remove(99000);
    final after = await service.reconcileNotifications({});
    expect(after.where((c) => c.family == NotificationFamily.prayer).length, 40);
    expect(after.any((c) => c.payload?.startsWith('open_azkar_evening|') == true), isTrue);
    for (final c in first) { expect(device.pending[c.id], before[c.id]); }
    expect(device.pending.length, 64);
    expect(device.peak, lessThanOrEqualTo(64));
  });

  test('missing optional extra calendar day does not shorten existing prayer coverage', () async {
    device.install();
    service = PrayerNotificationsService(useNativeTransactions: true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('azkar_reminder_morning', true);
    final days = _days();
    final initial = await _refresh(service, days);
    final before = device.snapshot();
    final after = await _refresh(service, days.take(6).toList(), complete: false);
    final core = initial.where((c) => c.family == NotificationFamily.prayer);
    expect(after.where((c) => c.family == NotificationFamily.prayer).map((c) => c.id).toSet(), core.map((c) => c.id).toSet());
    for (final c in core) { expect(device.pending[c.id], before[c.id]); }
  });

  test('rollback after first successful replacement restores full recurring requests', () async {
    device.install();
    service = PrayerNotificationsService(useNativeTransactions: true);
    device.addExternal(1);
    await service.setFridayReminder(kahf: true, hour: 9, minute: 0);
    await service.scheduleKhatmaReminder(hour: 20, minute: 0);
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_catalogKey);
    final catalog = NotificationCatalog.decode(raw);
    final before = device.snapshot();
    final kahf = catalog.scopes['kahf']!.single;
    final khatma = catalog.scopes['khatma']!.single;
    device.failAt = device.attempts + 2;
    await expectLater(service.reconcileNotifications({
      'kahf': [kahf.at(kahf.time.add(const Duration(minutes: 15)))],
      'khatma': [khatma.at(khatma.time.add(const Duration(minutes: 15)))],
    }), throwsA(isA<PlatformException>()));
    expect(device.successfulWritesAtFailure, 1);
    expect(device.rollbacks, 1);
    // Deep map equality includes the request's dates, recurrence, payload,
    // titles, bodies and platform-specific options, not just identifiers.
    expect(device.pending, equals(before));
    expect(prefs.getString(_catalogKey), raw);
    expect(device.pending[99000], before[99000]);
  });

  test('morning follows fajr iqama and evening is one hour before maghrib', () {
    final days = _days();
    final d = days.first;
    expect(dhikrReminderTime(d, morning: false, iqama: const Duration(minutes: 20), delayMinutes: 10), d.timeFor(PrayerName.maghrib).subtract(const Duration(minutes: 60)));
    expect(dhikrReminderTime(d, morning: true, iqama: const Duration(minutes: 25), delayMinutes: 10), d.timeFor(PrayerName.fajr).add(const Duration(minutes: 35)));
    final plan = buildDhikrCandidates(days: days, fajrIqama: const Duration(minutes: 25), asrIqama: const Duration(minutes: 20), delayMinutes: 15, morning: false, evening: true, completed: const {}, now: DateTime.now());
    expect(plan['dhikrMorning'], isEmpty);
    expect(plan['dhikrEvening']!.length, 7);
    for (var i = 0; i < 7; i++) { expect(plan['dhikrEvening']![i].time, days[i].timeFor(PrayerName.maghrib).subtract(const Duration(minutes: 60))); }
  });
}
