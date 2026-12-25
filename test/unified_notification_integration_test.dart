import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/core/services/umm_al_qura.dart';
import 'package:muath_alsuraihi/features/calendar/data/occasions.dart';
import 'package:muath_alsuraihi/core/services/notification_catalog.dart';
import 'package:muath_alsuraihi/core/services/notification_plan.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';

List<PrayerDay> calendar() {
  final now = DateTime.now();
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  return List.generate(8, (index) {
    final date = DateTime(tomorrow.year, tomorrow.month, tomorrow.day + index);
    return PrayerDay(date: date, sunrise: date.add(Duration(hours: 6, minutes: index)), times: {
      for (final prayer in PrayerName.values) prayer: date.add(Duration(hours: [5, 12, 15, 18, 20][prayer.index], minutes: index)),
    });
  });
}

void main() {
  testWidgets('actual shared executor plans all four activation scenarios and preserves independent reminders', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final pending = <int, Map<String, dynamic>>{};
    var peak = 0;
    var dropNext = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'initialize') return true;
      if (call.method == 'pendingNotificationRequests') return pending.values.toList();
      if (call.method == 'cancel') {
        final args = call.arguments;
        pending.remove(args is Map ? args['id'] : args);
      }
      if (call.method == 'zonedSchedule') {
        final request = Map<String, dynamic>.from(call.arguments as Map);
        final id = request['id'] as int;
        if (dropNext) { dropNext = false; return null; }
        if (!pending.containsKey(id) && pending.length == 64) throw StateError('iOS cap exceeded');
        pending[id] = request;
        if (pending.length > peak) peak = pending.length;
      }
      return null;
    });
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });
    for (final scenario in [0, 1, 2, 3]) {
      final days = calendar();
      final dhikr = scenario == 1 || scenario == 3;
      final nafila = scenario == 2 || scenario == 3;
      SharedPreferences.setMockInitialValues({
        'prayer_alerts_enabled': true,
        'friday_first_enabled': true,
        'friday_first_adhan_minutes': 60,
        'friday_kahf_minutes': 540,
        'friday_evening_enabled': true,
        'friday_last_hour_enabled': true,
        'azkar_reminder_morning': dhikr,
        'azkar_reminder_evening': dhikr,
        if (nafila) 'nafila_daily_bank_0': 1,
        if (nafila) 'nafila_daily_bank_1': 0,
        if (scenario == 3) 'khatma_plan_v1': jsonEncode({'start': days.first.date.toIso8601String(), 'read': [], 'reminderMinutes': 1200}),
      });
      pending.clear();
      pending[99000] = {'id': 99000, 'title': 'unrelated'};
      // Simulate old prayer IDs and both nafila banks before upgrade.
      pending[41000] = {'id': 41000, 'title': 'old prayer'};
      if (nafila) {
        for (var i = 0; i < 7; i++) { pending[43210 + i] = {'id': 43210 + i, 'title': 'old duha'}; }
      }
      peak = pending.length;
      final service = PrayerNotificationsService(useNativeTransactions: false);
      Future<List<NotificationCandidate>> refresh() => service.reconcileCalendar(
        prayerDays: days.take(6).toList(), calendarDays: days,
        completeCalendar: true, alertsEnabled: true, iqamaDelays: const {},
        preAdhanReminderMinutes: scenario == 3 ? 15 : 0,
      );
      final plan = await refresh();
      expect(plan.map((c) => c.id).toSet().length, plan.length);
      expect(pending.length, plan.length + 1);
      expect(pending[99000]!['title'], 'unrelated');
      expect(pending.containsKey(41000), isFalse);
      expect(pending.keys.any((id) => id >= 43210 && id < 43217), isFalse);
      expect(plan.where((c) => c.family == NotificationFamily.prayer).length, greaterThanOrEqualTo(40));
      expect(plan.where((c) => c.family == NotificationFamily.firstAdhan).length, 1);
      expect(plan.where((c) => c.family == NotificationFamily.friday).length, 3);
      expect(plan.any((c) => c.family == NotificationFamily.dhikr), dhikr);
      expect(plan.any((c) => c.family == NotificationFamily.nafila), nafila);
      expect(plan.any((c) => c.family == NotificationFamily.khatma), scenario == 3);
      if (dhikr) {
        expect(plan.any((c) => c.payload?.startsWith('open_azkar_morning|') == true), isTrue);
        expect(plan.any((c) => c.payload?.startsWith('open_azkar_evening|') == true), isTrue);
      }
      if (nafila) {
        expect(plan.any((c) => notificationScope(c.id) == 'nafila0'), isTrue);
        expect(plan.any((c) => notificationScope(c.id) == 'nafila1'), isTrue);
      }
      for (final candidate in plan) {
        expect(pending[candidate.id]!['title'], candidate.title);
        expect(pending[candidate.id]!['body'], candidate.body);
      }
      final second = await refresh();
      expect(second.map((c) => c.id).toSet(), plan.map((c) => c.id).toSet());
      expect(peak, lessThanOrEqualTo(64));
      final counts = {for (final family in NotificationFamily.values) family.name: plan.where((c) => c.family == family).length};
      final core = plan.where((c) => c.family == NotificationFamily.prayer).toList()..sort((a, b) => a.time.compareTo(b.time));
      debugPrint('scenario $scenario: $counts, core through ${core.last.time}, pending=${pending.length}');
      if (scenario == 3) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('prayer_alerts_enabled', false);
        await service.cancelPrayerNotifications();
        expect(pending.keys.any((id) => ['prayer', 'firstAdhan'].contains(notificationScope(id))), isFalse);
        expect(pending.containsKey(45000), isTrue);
        expect(pending.containsKey(42000), isTrue);
        expect(await service.pendingDhikrReminder(true), isTrue);
        expect((await service.enabledNafilaReminders()).containsAll([0, 1]), isTrue);
        await service.setNafilaReminder(index: 0);
        expect(pending.keys.any((id) => notificationScope(id) == 'nafila0'), isFalse);
        expect((await service.enabledNafilaReminders()).contains(1), isTrue);
        await prefs.setBool('azkar_reminder_morning', false);
        await service.cancelDisabledDhikr();
        expect(await service.pendingDhikrReminder(true), isFalse);
        expect(await service.pendingDhikrReminder(false), isTrue);
      }
    }
    final dates = calendar();
    SharedPreferences.setMockInitialValues({
      'unified_notifications_v255': true,
      'azkar_reminder_morning': false,
      'friday_last_hour_enabled': false,
      'khatma_plan_v1': jsonEncode({'start': dates.first.date.toIso8601String(), 'read': [], 'reminderMinutes': 1200}),
    });
    pending.clear();
    pending[99000] = {'id': 99000, 'title': 'external'};
    final unified = PrayerNotificationsService(useNativeTransactions: false);
    final active = await unified.reconcileCalendar(prayerDays: dates.take(6).toList(), calendarDays: dates,
      completeCalendar: true, alertsEnabled: true, iqamaDelays: const {}, preAdhanReminderMinutes: 15);
    final byId = {for (final c in active) c.id: c};
    expect(byId.keys, containsAll([42000, 45000, 45100, 45101, 45102, for (var i = 45200; i <= 45206; i++) i]));
    final lastPrayer = active.where((c) => c.prayerKind == PrayerNotificationKind.adhan || c.prayerKind == PrayerNotificationKind.iqama)
        .map((c) => c.time).reduce((a,b) => a.isAfter(b) ? a : b);
    expect(byId[45206]!.time, lastPrayer.subtract(const Duration(hours: 24)));
    expect(byId[45200]!.payload, 'open_azkar_sleep');
    expect(byId[45200]!.time.hour, 21);
    expect(byId[45200]!.time.minute, 30);
    final fri = dates.firstWhere((d) => d.date.weekday == DateTime.friday);
    final thu = dates.firstWhere((d) => d.date.weekday == DateTime.thursday);
    // They come every week, so this week's may still be ahead.
    void expectWeekly(int id, DateTime next) => expect(byId[id]!.time.isAtSameMomentAs(next) ||
        byId[id]!.time.isAtSameMomentAs(DateTime(next.year, next.month, next.day - 7, next.hour, next.minute)),
        isTrue, reason: '$id: ${byId[id]!.time}, not $next');
    expectWeekly(45101, thu.timeFor(PrayerName.maghrib).add(const Duration(minutes: 30)));
    expect(byId[45201]!.time.hour, 22);
    expectWeekly(45202, fri.timeFor(PrayerName.fajr).add(PrayerName.fajr.defaultIqamaDelay).add(const Duration(minutes: 30)));
    expect(byId[45203]!.time.hour, 10);
    expectWeekly(45204, fri.timeFor(PrayerName.dhuhr).add(PrayerName.dhuhr.defaultIqamaDelay).add(const Duration(hours: 1)));
    expectWeekly(45205, fri.timeFor(PrayerName.maghrib).subtract(const Duration(minutes: 30)));
    expectWeekly(45102, fri.timeFor(PrayerName.maghrib).subtract(const Duration(hours: 1)));
    // Both hours may still be ahead today: the morning's after midnight.
    final morning = active.singleWhere((c) => c.payload?.startsWith('open_azkar_morning') == true);
    final afterFajr = dates.first.timeFor(PrayerName.fajr).add(PrayerName.fajr.defaultIqamaDelay).add(const Duration(hours: 1));
    expect(morning.time, anyOf(afterFajr, DateTime(afterFajr.year, afterFajr.month, afterFajr.day - 1, afterFajr.hour, afterFajr.minute)));
    final evening = active.singleWhere((c) => c.payload?.startsWith('open_azkar_evening') == true);
    expect((evening.time.hour, evening.time.minute), (17, 0));
    // These come again by themselves, so closing the app for weeks ends none.
    for (final (id, recurrence) in [(44000, 'daily'), (44001, 'daily'), (45200, 'daily'), (42000, 'daily'),
        for (final id in [45000, 45101, 45102, 45201, 45202, 45203, 45204, 45205]) (id, 'weekly')]) {
      expect(byId[id]!.recurrence, recurrence, reason: '$id');
      expect(pending[id]!['matchDateTimeComponents'],
          recurrence == 'daily' ? DateTimeComponents.time.index : DateTimeComponents.dayOfWeekAndTime.index, reason: '$id');
    }
    // Those bound to the sun each day keep their own dates.
    expect(active.where((c) => c.family == NotificationFamily.prayer).every((c) => !c.repeats), isTrue);
    expect(peak, lessThanOrEqualTo(64));
    // A Khatma reminder stands in for the call to the Quran; without it the
    // call comes with the rest; there is nothing to choose.
    bool reading() => pending.keys.any((id) => notificationScope(id) == 'reading');
    Future<void> again() => unified.reconcileCalendar(prayerDays: dates.take(6).toList(), calendarDays: dates,
      completeCalendar: true, alertsEnabled: true, iqamaDelays: const {}, preAdhanReminderMinutes: 15);
    expect(reading(), isFalse);
    await unified.cancelKhatmaReminder();
    await again();
    expect(reading(), isTrue);
    expect(peak, lessThanOrEqualTo(64));
    await unified.scheduleKhatmaReminder(hour: 20, minute: 0);
    await again();
    expect(reading(), isFalse);
    // What the reader wrote on the calendar comes before all of it, the nearest
    // first, and stays when the other alerts are turned off.
    final stored = await SharedPreferences.getInstance(), present = DateTime.now();
    await writeOccasions(stored, [
      for (var slot = 0; slot < 5; slot++)
        Occasion(slot: slot, title: 'مناسبة $slot', date: DateTime(present.year, present.month, present.day + 40 - slot * 5)),
    ]);
    await again();
    final nearest = {46008, 46009, 46006, 46007, 46004, 46005};
    Set<int> written() => pending.keys.where((id) => notificationScope(id) == 'occasions').toSet();
    expect(written(), nearest);
    expect(peak, lessThanOrEqualTo(64));
    await stored.setBool('unified_notifications_v255', false);
    await unified.cancelPrayerNotifications();
    expect(pending.keys.toSet(), {42000, 99000, ...nearest});
    // Deleting the nearest lets the next one in.
    await unified.setOccasions(occasionCandidates(
        readOccasions(stored).where((item) => item.slot != 4).toList(), const HijriCalendar(), present));
    expect(written(), {46006, 46007, 46004, 46005, 46002, 46003});

    // A full device queue retains a desired reminder without claiming it
    // was scheduled. It is retried when an actual slot becomes available.
    SharedPreferences.setMockInitialValues({});
    pending.clear();
    for (var i = 0; i < 64; i++) { pending[99000 + i] = {'id': 99000 + i, 'title': 'external'}; }
    final full = PrayerNotificationsService(useNativeTransactions: false);
    await full.scheduleKhatmaReminder(hour: 20, minute: 0);
    expect(pending.length, 64);
    expect(await full.pendingKhatmaReminder(), isFalse);
    pending.remove(99000);
    await full.reconcileNotifications({});
    expect(await full.pendingKhatmaReminder(), isTrue);
    expect(pending.length, 64);

    // A failure is not reported as success. Native rollback is exercised in
    // notification_transaction_test.dart; this mock has no native transaction.
    SharedPreferences.setMockInitialValues({});
    pending.clear();
    dropNext = true;
    await expectLater(PrayerNotificationsService(useNativeTransactions: false).scheduleKhatmaReminder(hour: 20, minute: 0), throwsStateError);
    debugDefaultTargetPlatformOverride = null;
  });

  test('variable Friday and nafila requests keep actual calendar times', () {
    final days = calendar();
    final now = DateTime.now();
    final friday = days.firstWhere((d) => d.date.weekday == DateTime.friday);
    final thursday = days.firstWhere((d) => d.date.weekday == DateTime.thursday);
    final f = buildFridayCandidates(days: days, firstAdhanMinutes: 60, firstEnabled: true, eveningEnabled: true, lastHourEnabled: true, now: now);
    expect(f['firstAdhan']!.single.time, friday.timeFor(PrayerName.dhuhr).subtract(const Duration(hours: 1)));
    expect(f['fridayLast']!.single.time, friday.timeFor(PrayerName.maghrib).subtract(const Duration(hours: 1)));
    expect(f['fridayEvening']!.single.time, thursday.timeFor(PrayerName.maghrib).add(const Duration(minutes: 30)));
    final duha = buildNafilaCandidates(index: 0, days: days, now: now, stableCalendarIds: true);
    final night = buildNafilaCandidates(index: 1, days: days, now: now, stableCalendarIds: true);
    expect(duha.length, 7);
    expect(night.length, 7);
    expect(duha.first.time, days.first.sunrise!.add(const Duration(minutes: 15)));
    expect(duha.every((c) => !c.repeats), isTrue);
    expect(night.every((c) => !c.repeats), isTrue);
    final maghrib = days.first.timeFor(PrayerName.maghrib);
    expect(night.first.time, maghrib.add(Duration(microseconds: days[1].timeFor(PrayerName.fajr).difference(maghrib).inMicroseconds * 2 ~/ 3)));
  });
}
