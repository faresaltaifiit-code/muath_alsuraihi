import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:shared_preferences/shared_preferences.dart';

import 'prayer_times_service.dart';
import 'adhan_messages.dart';
import 'friday_messages.dart';
import 'notification_plan.dart';
import 'notification_catalog.dart';
import 'pending_notification_snapshot.dart';
import '../../features/prayer_times/data/nafila_times.dart';

enum PrayerNotificationAction { openAdhan, openIqama, openMorningAzkar, openEveningAzkar, openKahf }

DateTime dhikrReminderTime(PrayerDay day, {required bool morning, required Duration iqama, required int delayMinutes}) =>
    morning
        ? day.timeFor(PrayerName.fajr).add(iqama).add(Duration(minutes: delayMinutes))
        : day.timeFor(PrayerName.maghrib).subtract(const Duration(minutes: 60));

/// Capacity remaining after counting actual pending IDs. No fixed reserve.
int prayerNotificationBudget(Iterable<int> pendingIds) {
  return (64 - pendingIds.toSet().length).clamp(0, 64);
}

({String title, String body}) preAdhanReminderText(
    PrayerName prayer, int minutes) {
  final unit = minutes == 15 ? 'دقيقة' : 'دقائق';
  return (
    title: 'اقترب موعد صلاة ${prayer.arabicName}',
    body: 'تبقّى على أذان ${prayer.arabicName} $minutes $unit، فتهيّأ للصلاة بقلب مطمئن.',
  );
}

/// Friday's mosque time is not provided by the current calculation service.
/// The user has selected calculated Dhuhr as an explicitly approximate proxy.
bool isApproximateFridayPrayer(PrayerName prayer, DateTime adhan) =>
    prayer == PrayerName.dhuhr && adhan.weekday == DateTime.friday;

({String title, String body}) fridayPrayerNotificationText(
    {required bool reminder, int minutes = 0, bool iqama = false}) {
  if (reminder) {
    final unit = minutes == 15 ? 'دقيقة' : 'دقائق';
    return (title: 'اقترب موعد صلاة الجمعة',
      body: 'تبقّى $minutes $unit على موعد الجمعة التقريبي، حسب وقت الظهر المحسوب.');
  }
  if (iqama) {
    return (title: 'وقت إقامة الجمعة التقريبي',
      body: 'الوقت تقديري حسب الظهر وإعدادات الإقامة؛ تحقّق من مسجدك.');
  }
  return (title: 'الأذان الثاني لصلاة الجمعة',
    body: 'الوقت تقديري حسب وقت الظهر المحسوب؛ تحقّق من موعد مسجدك.');
}

/// The app uses one instance from launch through scheduling and playback.
final prayerNotificationsService = PrayerNotificationsService();

/// Bridges an iOS notification tap to the app shell without coupling the
/// notification plugin to a particular screen.
class PrayerNotificationEvents {
  PrayerNotificationEvents._();

  static final _controller =
      StreamController<PrayerNotificationAction>.broadcast();
  // iOS can deliver a notification tap while Flutter is still constructing the
  // widget tree. Keep the last action as well as broadcasting it, so a cold
  // launch cannot lose the tap before the app shell starts listening.
  static PrayerNotificationAction? _pendingAction;
  static String? _lastPayload;
  static DateTime? _lastHandledAt;

  static Stream<PrayerNotificationAction> get actions => _controller.stream;

  static PrayerNotificationAction? takePendingAction() {
    final action = _pendingAction;
    _pendingAction = null;
    return action;
  }

  static void handle(NotificationResponse response) {
    handlePayload(response.payload);
  }

  static void handlePayload(String? payload) {
    final now = DateTime.now();
    if (payload == _lastPayload &&
        _lastHandledAt != null &&
        now.difference(_lastHandledAt!) < const Duration(seconds: 2)) {
      return;
    }
    final action = switch (payload) {
      'open_adhan' => PrayerNotificationAction.openAdhan,
      'open_iqama' => PrayerNotificationAction.openIqama,
      'open_kahf' => PrayerNotificationAction.openKahf,
      _ when payload?.startsWith('open_azkar_morning|') == true => PrayerNotificationAction.openMorningAzkar,
      _ when payload?.startsWith('open_azkar_evening|') == true => PrayerNotificationAction.openEveningAzkar,
      _ => null,
    };
    if (action != null) {
      _lastPayload = payload;
      _lastHandledAt = now;
      _pendingAction = action;
      _controller.add(action);
    }
  }
}

/// Computes the requests without reading preferences or touching the scheduler.
List<NotificationCandidate> buildPrayerCandidates({
  required List<PrayerDay> days,
  required Map<PrayerName, Duration> iqamaDelays,
  required int preAdhanReminderMinutes,
  required int firstOffset,
  required bool firstEnabled,
  required int firstId,
  required int limit,
  required DateTime now,
  bool stableCalendarIds = false,
}) {
  final result = <NotificationCandidate>[];
  var id = firstId;
  int candidateId(PrayerDay day, PrayerName prayer, int kind) => stableCalendarIds
      ? firstId + (day.date.weekday - 1) * 15 + prayer.index * 3 + kind
      : id++;
  for (final day in days) {
    for (final prayer in PrayerName.values) {
      final adhan = day.timeFor(prayer);
      final iqama = adhan.add(iqamaDelays[prayer] ?? prayer.defaultIqamaDelay);
      final reminder = adhan.subtract(Duration(minutes: preAdhanReminderMinutes));
      final friday = isApproximateFridayPrayer(prayer, adhan);
      if (preAdhanReminderMinutes > 0 && reminder.isAfter(now) && id < limit) {
        final first = friday && firstEnabled && firstOffset == preAdhanReminderMinutes;
        final text = first
            ? (title: 'الأذان الأول للجمعة · وقت تقديري', body: fridayMessage(FridayMessageKind.firstAdhan, adhan))
            : friday
                ? fridayPrayerNotificationText(reminder: true, minutes: preAdhanReminderMinutes)
                : preAdhanReminderText(prayer, preAdhanReminderMinutes);
        result.add(NotificationCandidate(id: candidateId(day, prayer, 0), time: reminder,
          family: first ? NotificationFamily.firstAdhan : NotificationFamily.preAdhan,
          prayerKind: PrayerNotificationKind.preAdhan, title: text.title, body: text.body));
      }
      if (adhan.isAfter(now) && id < limit) {
        final text = friday ? fridayPrayerNotificationText(reminder: false) : null;
        result.add(NotificationCandidate(id: candidateId(day, prayer, 1), time: adhan, family: NotificationFamily.prayer,
          prayerKind: PrayerNotificationKind.adhan,
          title: text?.title ?? 'حان وقت صلاة ${prayer.arabicName}',
          body: text?.body ?? adhanMessageFor(prayer, adhan),
          sound: 'adhan_notification.caf', payload: 'open_adhan'));
      }
      if (iqama.isAfter(now) && id < limit) {
        final text = friday ? fridayPrayerNotificationText(reminder: false, iqama: true) : null;
        result.add(NotificationCandidate(id: candidateId(day, prayer, 2), time: iqama, family: NotificationFamily.prayer,
          prayerKind: PrayerNotificationKind.iqama,
          title: text?.title ?? 'إقامة صلاة ${prayer.arabicName}',
          body: text?.body ?? 'قد قامت الصلاة',
          sound: 'iqama_notification.caf', payload: 'open_iqama'));
      }
    }
  }
  return List.unmodifiable(result);
}

String _dateKey(DateTime date) => '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

/// Calendar calculators do not touch the notification plugin or preferences.
Map<String, List<NotificationCandidate>> buildDhikrCandidates({
  required List<PrayerDay> days, required Duration fajrIqama, required Duration asrIqama,
  required int delayMinutes, required bool morning, required bool evening,
  required Set<String> completed, required DateTime now, bool stableCalendarIds = false,
}) {
  if (delayMinutes < 0 || delayMinutes > 120) throw ArgumentError('Invalid delay');
  final result = <String, List<NotificationCandidate>>{'dhikrMorning': [], 'dhikrEvening': []};
  for (var i = 0; i < days.length && i < 7; i++) {
    final day = days[i];
    final key = _dateKey(day.date);
    for (final isMorning in [true, false]) {
      if (!(isMorning ? morning : evening) || completed.contains('$key|${isMorning ? 'الصباح' : 'المساء'}')) continue;
      final time = dhikrReminderTime(day, morning: isMorning, iqama: isMorning ? fajrIqama : asrIqama, delayMinutes: delayMinutes);
      if (!time.isAfter(now)) continue;
      result[isMorning ? 'dhikrMorning' : 'dhikrEvening']!.add(NotificationCandidate(
        id: 44000 + (stableCalendarIds ? day.date.weekday - 1 : i) * 2 + (isMorning ? 0 : 1),
        time: time, family: NotificationFamily.dhikr,
        title: isMorning ? 'أذكار الصباح' : 'أذكار المساء', body: 'حان وقت أذكارك',
        payload: 'open_azkar_${isMorning ? 'morning' : 'evening'}|$key',
      ));
    }
  }
  return result;
}

Map<String, List<NotificationCandidate>> buildFridayCandidates({
  required List<PrayerDay> days, required int firstAdhanMinutes,
  required bool firstEnabled, required bool eveningEnabled, required bool lastHourEnabled,
  required DateTime now,
}) {
  if (![15, 30, 45, 60].contains(firstAdhanMinutes)) throw ArgumentError('Invalid first adhan offset');
  final result = <String, List<NotificationCandidate>>{'firstAdhan': [], 'fridayEvening': [], 'fridayLast': []};
  final ordered = List<PrayerDay>.of(days)..sort((a, b) => a.date.compareTo(b.date));
  for (final day in ordered) {
    final date = day.date;
    if (date.weekday == DateTime.friday) {
      final first = day.timeFor(PrayerName.dhuhr).subtract(Duration(minutes: firstAdhanMinutes));
      final last = day.timeFor(PrayerName.maghrib).subtract(const Duration(hours: 1));
      if (firstEnabled && first.isAfter(now) && result['firstAdhan']!.isEmpty) {
        result['firstAdhan']!.add(NotificationCandidate(id: 45100, time: first,
          family: NotificationFamily.firstAdhan, title: 'الأذان الأول للجمعة · وقت تقديري',
          body: fridayMessage(FridayMessageKind.firstAdhan, date), sound: 'adhan_notification.caf', payload: 'open_adhan'));
      }
      if (lastHourEnabled && last.isAfter(now) && result['fridayLast']!.isEmpty) {
        result['fridayLast']!.add(NotificationCandidate(id: 45102, time: last, family: NotificationFamily.friday,
          title: 'آخر ساعة من الجمعة', body: fridayMessage(FridayMessageKind.lastHour, date)));
      }
    } else if (date.weekday == DateTime.thursday) {
      final time = day.timeFor(PrayerName.maghrib).add(const Duration(minutes: 30));
      if (eveningEnabled && time.isAfter(now) && result['fridayEvening']!.isEmpty) {
        result['fridayEvening']!.add(NotificationCandidate(id: 45101, time: time, family: NotificationFamily.friday,
          title: 'ليلة الجمعة', body: fridayMessage(FridayMessageKind.thursdayEvening, date.add(const Duration(days: 1)))));
      }
    }
  }
  return result;
}

NotificationCandidate _nafilaCandidate(int index, int id, DateTime time, {bool daily = false}) {
  const labels = ['الضحى', 'قيام الليل', 'الوتر'];
  return NotificationCandidate(id: id, time: time, family: NotificationFamily.nafila,
    title: index == 1 ? 'قيام الليل' : 'تذكير ${labels[index]}',
    body: index == 1 ? 'حان وقت الثلث الأخير من الليل، اغتنم هذه الساعات المباركة بالصلاة والدعاء والاستغفار.' : index == 0 ? 'حان وقت صلاة الضحى' : 'حان وقت الصلاة',
    repeats: daily, recurrence: daily ? 'daily' : null);
}

List<NotificationCandidate> buildNafilaCandidates({required int index, required List<PrayerDay> days, required DateTime now, bool stableCalendarIds = false}) {
  if (index != 0 && index != 1) throw ArgumentError('Invalid nafila');
  final result = <NotificationCandidate>[];
  for (var i = 0; i < days.length; i++) {
    final times = NafilaTimes.fromDays(days[i], i + 1 < days.length ? days[i + 1] : null);
    final time = index == 0 ? times.duhaStart : times.lastThird;
    if (time == null || !time.isAfter(now)) continue;
    final slot = stableCalendarIds ? days[i].date.weekday - 1 : result.length;
    result.add(_nafilaCandidate(index, 43200 + index * 20 + slot, time));
    if (result.length == 7) break;
  }
  return result;
}

class PrayerNotificationsService {
  PrayerNotificationsService({bool? useNativeTransactions}) : _useNativeTransactions = useNativeTransactions ?? Platform.isIOS;
  final bool _useNativeTransactions;

  static const _notificationIdBase = 41000;
  static const _notificationCount = 64;
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  Future<void>? _initialization;
  static Future<void> _scheduleQueue = Future<void>.value();
  static const _transactionChannel = MethodChannel('com.faresaltaifi.muath_alsuraihi/prayer_notifications');

  Future<T> _withRollback<T>(Future<T> Function() operation, {required Set<int> ids}) async {
    if (!_useNativeTransactions) return operation();
    await _transactionChannel.invokeMethod<void>('beginNotificationTransaction', ids.map((id) => id.toString()).toList());
    try {
      final result = await operation();
      await _transactionChannel.invokeMethod<void>('commitNotificationTransaction');
      return result;
    } catch (_) {
      await _transactionChannel.invokeMethod<void>('rollbackNotificationTransaction');
      rethrow;
    }
  }

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final result = _scheduleQueue.then((_) => operation());
    _scheduleQueue = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    // Prayer times are currently provided for Saudi Arabia. Initializing the
    // database before making a TZDateTime is required for reliable iOS
    // scheduling; without it tz.local falls back to UTC.
    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Riyadh'));
    const settings = InitializationSettings(
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
        defaultPresentAlert: true,
        defaultPresentBadge: false,
        defaultPresentSound: true,
        defaultPresentBanner: true,
        defaultPresentList: true,
      ),
    );
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: PrayerNotificationEvents.handle,
    );
    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    final response = launchDetails?.notificationResponse;
    if (launchDetails?.didNotificationLaunchApp == true && response != null) {
      // Allow the widget tree to subscribe before sending the launch action.
      scheduleMicrotask(() => PrayerNotificationEvents.handle(response));
    }
  }

  Future<bool> requestPermission() async {
    await initialize();
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    final granted = await ios?.requestPermissions(
            alert: true, badge: false, sound: true) ??
        false;
    if (granted) {
      final prefs = await SharedPreferences.getInstance();
      // Build 251 did not retain an explicit off choice. Do not overwrite an
      // existing user's absent setting; initialize defaults for new users.
      if ((!prefs.containsKey('has_seen_welcome') || prefs.getBool('friday_new_install_defaults') == true) && prefs.getBool('friday_defaults_initialized') != true) {
        if (!prefs.containsKey('friday_kahf_minutes')) await prefs.setInt('friday_kahf_minutes', 9 * 60);
        if (!prefs.containsKey('friday_salawat_minutes')) await prefs.setInt('friday_salawat_minutes', 0);
        if (!prefs.containsKey('friday_evening_enabled')) await prefs.setBool('friday_evening_enabled', true);
        if (!prefs.containsKey('friday_last_hour_enabled')) await prefs.setBool('friday_last_hour_enabled', true);
        await prefs.setBool('friday_defaults_initialized', true);
        await prefs.remove('friday_new_install_defaults');
      }
    }
    return granted;
  }

  static const _catalogKey = 'notification_desired_catalog_v1';
  final _pendingBridge = const PendingNotificationBridge();

  /// Every normal scheduling operation enters here (or the calendar wrapper).
  /// The persisted catalog retains enabled but temporarily unallocated events.
  Future<List<NotificationCandidate>> reconcileNotifications(
      Map<String, List<NotificationCandidate>> changes) =>
      _serialize(() => _reconcile(changes));

  bool _matches(NotificationCandidate candidate, PendingNotificationSnapshot row) {
    final next = row.next;
    if (row.identifier != candidate.id.toString() || row.title != candidate.title ||
        row.body != candidate.body || (row.payload ?? '') != (candidate.payload ?? '') ||
        row.repeats != candidate.repeats || row.triggerType != 'calendar' || next == null ||
        next.difference(candidate.time).inMilliseconds.abs() > 1000) return false;
    final time = tz.TZDateTime.from(candidate.time, tz.local);
    if (row.components['hour'] != time.hour || row.components['minute'] != time.minute) return false;
    if (candidate.recurrence == 'weekly' && row.components['weekday'] != time.weekday % 7 + 1) return false;
    if (candidate.recurrence == 'daily' && row.components.containsKey('weekday')) return false;
    return true;
  }

  Future<List<NotificationCandidate>> _reconcile(
      Map<String, List<NotificationCandidate>> changes) async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    final oldRaw = prefs.getString(_catalogKey);
    final catalog = NotificationCatalog.decode(oldRaw);
    final oldCandidates = {
      for (final c in catalog.future(DateTime.now())) c.id: c,
    };
    catalog.replace(changes);
    final nativeBefore = _useNativeTransactions ? await _pendingBridge.read() : null;
    final actualIds = nativeBefore == null
        ? (await _plugin.pendingNotificationRequests()).map((r) => r.id.toString()).toSet()
        : nativeBefore.map((r) => r.identifier).toSet();
    final managed = actualIds.where((s) {
      final id = int.tryParse(s);
      return id != null && catalog.owns(id);
    }).map(int.parse).toSet();
    final external = actualIds.length - managed.length;
    final now = DateTime.now();
    final plan = allocateNotificationPlan(
      candidates: catalog.future(now), externalPending: external, now: now,
      protectedPrayerCount: 40,
    );
    final target = {for (final c in plan) c.id: c};
    final oldRows = {for (final row in nativeBefore ?? <PendingNotificationSnapshot>[]) row.identifier: row};
    final obsolete = managed.difference(target.keys.toSet());
    final changed = plan.where((candidate) {
      final row = oldRows[candidate.id.toString()];
      final previous = oldCandidates[candidate.id];
      // iOS does not expose the custom sound filename on a pending request.
      // Only skip a request if the previously saved specification and the
      // observable native metadata both agree. Otherwise replace in place.
      return row == null || previous == null ||
          jsonEncode(previous.toJson()) != jsonEncode(candidate.toJson()) ||
          !_matches(candidate, row);
    }).toList();
    final touched = {...obsolete, ...changed.map((c) => c.id)};
    try {
      await _withRollback(() async {
        // Free only obsolete managed IDs. Existing IDs are replaced in place.
        for (final id in obsolete) { await _plugin.cancel(id: id); }
        for (final candidate in changed) {
          if (!candidate.time.isAfter(DateTime.now())) continue;
          await _scheduleCandidate(candidate);
        }
        final rows = _useNativeTransactions ? await _pendingBridge.read() : null;
        final afterIds = rows == null
            ? (await _plugin.pendingNotificationRequests()).map((r) => r.id.toString()).toSet()
            : rows.map((r) => r.identifier).toSet();
        final expected = plan.where((c) => c.time.isAfter(DateTime.now())).map((c) => c.id.toString()).toSet();
        if (afterIds.length > 64 || !afterIds.containsAll(expected) || afterIds.any((raw) {
          final id = int.tryParse(raw);
          return id != null && catalog.owns(id) && !target.containsKey(id);
        })) {
          throw StateError('تعذر التحقق من خطة الإشعارات');
        }
        if (rows != null) {
          final byId = {for (final row in rows) row.identifier: row};
          for (final candidate in plan) {
            if (!candidate.time.isAfter(DateTime.now())) continue;
            final row = byId[candidate.id.toString()];
            if (row == null || !_matches(candidate, row)) throw StateError('تعذر التحقق من وقت أو محتوى الإشعار ${candidate.id}');
          }
        }
        if (!await prefs.setString(_catalogKey, catalog.encode())) throw StateError('تعذر حفظ خطة الإشعارات');
      }, ids: touched);
    } catch (_) {
      if (oldRaw == null) { await prefs.remove(_catalogKey); }
      else { await prefs.setString(_catalogKey, oldRaw); }
      rethrow;
    }
    return List.unmodifiable(plan);
  }

  Future<void> _scheduleCandidate(NotificationCandidate candidate) async {
    final prayer = candidate.family == NotificationFamily.prayer ||
        candidate.family == NotificationFamily.firstAdhan ||
        candidate.family == NotificationFamily.preAdhan;
    await _plugin.zonedSchedule(
      id: candidate.id, title: candidate.title, body: candidate.body,
      scheduledDate: tz.TZDateTime.from(candidate.time, tz.local),
      notificationDetails: NotificationDetails(iOS: DarwinNotificationDetails(
        presentAlert: true, presentSound: true, presentBanner: true, presentList: true,
        threadIdentifier: prayer ? 'prayer-times' : null, sound: candidate.sound,
      )),
      payload: candidate.payload,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: switch (candidate.recurrence) {
        'daily' => DateTimeComponents.time,
        'weekly' => DateTimeComponents.dayOfWeekAndTime,
        _ => null,
      },
    );
  }

  DateTime _nextFixed(int minutes, {bool weekly = false}) {
    if (minutes < 0 || minutes >= 1440) throw ArgumentError('Invalid time');
    final now = tz.TZDateTime.now(tz.local);
    var when = tz.TZDateTime(tz.local, now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
    while (!when.isAfter(now) || (weekly && when.weekday != DateTime.friday)) {
      when = tz.TZDateTime(tz.local, when.year, when.month, when.day + 1, minutes ~/ 60, minutes % 60);
    }
    return when;
  }

  NotificationCandidate _khatma(int minutes) => NotificationCandidate(
    id: 42000, time: _nextFixed(minutes), family: NotificationFamily.khatma,
    title: 'ورد ختمتك', body: 'حان وقت وردك اليوم، جعل الله القرآن نورًا لقلبك.',
    repeats: true, recurrence: 'daily',
  );

  NotificationCandidate _kahf(int minutes) => NotificationCandidate(
    id: 45000, time: _nextFixed(minutes, weekly: true), family: NotificationFamily.friday,
    title: 'سورة الكهف', body: 'تذكير بقراءة سورة الكهف يوم الجمعة',
    payload: 'open_kahf', repeats: true, recurrence: 'weekly',
  );

  /// Explicit cancellation must not resurrect the disabled request if an
  /// unrelated update fails. Save the empty intent before cancelling IDs.
  Future<void> _disableScopes(Set<String> scopes) async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    final catalog = NotificationCatalog.decode(prefs.getString(_catalogKey));
    catalog.replace({for (final scope in scopes) scope: <NotificationCandidate>[]});
    if (!await prefs.setString(_catalogKey, catalog.encode())) throw StateError('تعذر حفظ إيقاف التذكير');
    final pending = await _plugin.pendingNotificationRequests();
    for (final item in pending) {
      if (scopes.contains(notificationScope(item.id))) await _plugin.cancel(id: item.id);
    }
    if ((await _plugin.pendingNotificationRequests()).any((item) => scopes.contains(notificationScope(item.id)))) {
      throw StateError('تعذر إلغاء التذكير');
    }
    try { await _reconcile({}); } catch (_) { /* Refill on the next calendar refresh. */ }
  }

  Future<void> scheduleKhatmaReminder({required int hour, required int minute}) => _serialize(() async {
    await initialize();
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) throw ArgumentError('Invalid time');
    await _reconcile({'khatma': [_khatma(hour * 60 + minute)]});
  });

  Future<void> cancelKhatmaReminder() => _serialize(() => _disableScopes({'khatma'}));

  Future<bool> pendingKhatmaReminder() async {
    await initialize();
    return (await _plugin.pendingNotificationRequests()).any((r) => r.id == 42000);
  }

  Future<bool> pendingDhikrReminder(bool morning) async {
    await initialize();
    final scope = morning ? 'dhikrMorning' : 'dhikrEvening';
    return (await _plugin.pendingNotificationRequests()).any((r) => notificationScope(r.id) == scope);
  }

  Future<void> setDhikrReminder({required bool morning, int? hour, int? minute}) => _serialize(() async {
    await initialize();
    final scope = morning ? 'dhikrMorning' : 'dhikrEvening';
    if (hour == null || minute == null) { await _disableScopes({scope}); return; }
    // Kept for legacy callers only; calendar reminders use the actual prayer
    // times, not a fixed hour. No independent scheduler is used.
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) throw ArgumentError('Invalid time');
    await _reconcile({scope: [NotificationCandidate(
      id: morning ? 44000 : 44001, time: _nextFixed(hour * 60 + minute),
      family: NotificationFamily.dhikr, title: morning ? 'أذكار الصباح' : 'أذكار المساء',
      body: 'حان وقت أذكارك', repeats: true, recurrence: 'daily',
    )]});
  });

  Future<void> cancelDhikrForDate({required bool morning, required DateTime date}) => _serialize(() async {
    await initialize();
    final key = _dateKey(date);
    final scope = morning ? 'dhikrMorning' : 'dhikrEvening';
    final payload = 'open_azkar_${morning ? 'morning' : 'evening'}|$key';
    final prefs = await SharedPreferences.getInstance();
    final catalog = NotificationCatalog.decode(prefs.getString(_catalogKey));
    if (catalog.scopes.containsKey(scope)) {
      final kept = catalog.scopes[scope]!.where((c) => c.payload != payload).toList();
      catalog.replace({scope: kept});
      if (!await prefs.setString(_catalogKey, catalog.encode())) throw StateError('تعذر حفظ إكمال الأذكار');
    }
    for (final item in await _plugin.pendingNotificationRequests()) {
      if (notificationScope(item.id) == scope && (item.payload == payload || ((item.id == 44000 || item.id == 44001) && (item.payload == null || item.payload == '')))) await _plugin.cancel(id: item.id);
    }
  });

  Future<void> cancelDisabledDhikr() => _serialize(() async {
    final prefs = await SharedPreferences.getInstance();
    final scopes = <String>{
      if (prefs.getBool('azkar_reminder_morning') != true) 'dhikrMorning',
      if (prefs.getBool('azkar_reminder_evening') != true) 'dhikrEvening',
    };
    if (scopes.isNotEmpty) await _disableScopes(scopes);
  });

  Future<Set<int>> legacyDhikrReminders() async {
    await initialize();
    final pending = await _plugin.pendingNotificationRequests();
    return pending.where((item) => (item.id == 44000 || item.id == 44001) && (item.payload == null || item.payload == '')).map((item) => item.id).toSet();
  }

  Future<void> scheduleDhikrReminders({required List<PrayerDay> days, required Duration fajrIqama, required Duration asrIqama, required int delayMinutes, required bool morning, required bool evening, required Set<String> completed}) => _serialize(() async {
    await _reconcile(buildDhikrCandidates(days: days, fajrIqama: fajrIqama, asrIqama: asrIqama, delayMinutes: delayMinutes, morning: morning, evening: evening, completed: completed, now: DateTime.now()));
  });

  Future<void> schedulePrayersAndDhikr({required List<PrayerDay> prayerDays, required List<PrayerDay> dhikrDays, required Map<PrayerName, Duration> iqamaDelays, required int preAdhanReminderMinutes, required int delayMinutes, required bool morning, required bool evening, required Set<String> completed}) => _serialize(() async {
    final prefs = await SharedPreferences.getInstance();
    await _reconcile({
      'prayer': buildPrayerCandidates(days: prayerDays, iqamaDelays: iqamaDelays,
        preAdhanReminderMinutes: preAdhanReminderMinutes,
        firstOffset: prefs.getInt('friday_first_adhan_minutes') ?? 60,
        firstEnabled: prefs.getBool('friday_first_enabled') ?? true,
        firstId: _notificationIdBase, limit: _notificationIdBase + _notificationCount, now: DateTime.now()),
      ...buildDhikrCandidates(days: dhikrDays, fajrIqama: iqamaDelays[PrayerName.fajr] ?? PrayerName.fajr.defaultIqamaDelay, asrIqama: iqamaDelays[PrayerName.asr] ?? PrayerName.asr.defaultIqamaDelay, delayMinutes: delayMinutes, morning: morning, evening: evening, completed: completed, now: DateTime.now()),
    });
  });

  Future<bool> notificationsAreEnabled() async {
    await initialize();
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    final permissions = await ios?.checkPermissions();
    return permissions?.isEnabled == true &&
        permissions?.isAlertEnabled == true;
  }

  Future<void> openNotificationSettings() async {
    await initialize();
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    await ios?.openAppNotificationSettings();
  }

  /// One refresh constructs the complete calendar before any OS mutation.
  /// Independent reminders are retained in the same desired catalog.
  Future<List<NotificationCandidate>> reconcileCalendar({
    required List<PrayerDay> prayerDays,
    required List<PrayerDay> calendarDays,
    required bool completeCalendar,
    required bool alertsEnabled,
    required Map<PrayerName, Duration> iqamaDelays,
    required int preAdhanReminderMinutes,
  }) => _serialize(() async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final catalog = NotificationCatalog.decode(prefs.getString(_catalogKey));
    final enabled = prefs.getBool('prayer_alerts_enabled') ?? alertsEnabled;
    final offset = prefs.getInt('friday_first_adhan_minutes') ?? 60;
    final firstMinutes = [15, 30, 45, 60].contains(offset) ? offset : 60;
    final firstEnabled = enabled && (prefs.getBool('friday_first_enabled') ?? true);
    final eveningEnabled = prefs.getBool('friday_evening_enabled') ?? prefs.containsKey('friday_salawat_minutes');
    final lastEnabled = prefs.getBool('friday_last_hour_enabled') ?? true;
    final days = calendarDays.where((d) => !DateTime(d.date.year, d.date.month, d.date.day).isBefore(DateTime(now.year, now.month, now.day))).toList();
    final friday = buildFridayCandidates(days: days, firstAdhanMinutes: firstMinutes,
      firstEnabled: firstEnabled, eveningEnabled: eveningEnabled, lastHourEnabled: lastEnabled, now: now);
    final firstTimes = {
      ...friday['firstAdhan']!.map((c) => c.time),
      if (firstEnabled && !completeCalendar && friday['firstAdhan']!.isEmpty)
        ...(catalog.scopes['firstAdhan'] ?? []).map((c) => c.time),
    };
    final prayer = enabled ? buildPrayerCandidates(days: prayerDays, iqamaDelays: iqamaDelays,
      preAdhanReminderMinutes: preAdhanReminderMinutes, firstOffset: firstMinutes,
      firstEnabled: false, firstId: 41100, limit: 41205, now: now, stableCalendarIds: true)
      .where((c) => c.family != NotificationFamily.preAdhan || !firstTimes.contains(c.time)).toList()
      : <NotificationCandidate>[];
    final native = _useNativeTransactions ? await _pendingBridge.read() : <PendingNotificationSnapshot>[];
    final changes = <String, List<NotificationCandidate>>{'prayer': prayer};
    for (final row in native) {
      final id = int.tryParse(row.identifier);
      final scope = id == null ? null : notificationScope(id);
      final time = row.next;
      if (id == null || scope == null || scope == 'prayer' || scope == 'nafila2' ||
          catalog.scopes.containsKey(scope) || time == null || !time.isAfter(now) || row.triggerType != 'calendar') continue;
      final family = scope == 'khatma' ? NotificationFamily.khatma
          : scope.startsWith('nafila') ? NotificationFamily.nafila
          : scope.startsWith('dhikr') ? NotificationFamily.dhikr
          : scope == 'firstAdhan' ? NotificationFamily.firstAdhan : NotificationFamily.friday;
      // Known legacy fixed reminders: retain their actual next trigger until
      // regenerated from valid calendar data. Never invent an unknown time.
      final recurrence = row.repeats ? (row.components.containsKey('weekday') ? 'weekly' : 'daily') : null;
      (changes[scope] ??= []).add(NotificationCandidate(id: id, time: time, family: family,
        title: row.title, body: row.body, payload: row.payload,
        sound: row.payload == 'open_adhan' ? 'adhan_notification.caf' : null,
        repeats: row.repeats, recurrence: recurrence));
    }
    final pending = await _plugin.pendingNotificationRequests();
    bool hasOldScope(String scope) => catalog.scopes.containsKey(scope) || pending.any((r) => notificationScope(r.id) == scope);
    // If an optional extra day could not be fetched, do not discard a
    // previously valid future Friday event simply because it was outside
    // the partial response. Disabled events are always cleared.
    for (final entry in friday.entries) {
      final on = switch (entry.key) {'firstAdhan' => firstEnabled, 'fridayEvening' => eveningEnabled, _ => lastEnabled};
      if (!on || completeCalendar || entry.value.isNotEmpty || !hasOldScope(entry.key)) changes[entry.key] = entry.value;
    }
    final kahf = prefs.getInt('friday_kahf_minutes');
    changes['kahf'] = kahf == null ? [] : [_kahf(kahf)];
    final morning = prefs.getBool('azkar_reminder_morning') ?? false;
    final evening = prefs.getBool('azkar_reminder_evening') ?? false;
    final dhikr = buildDhikrCandidates(days: days, fajrIqama: iqamaDelays[PrayerName.fajr] ?? PrayerName.fajr.defaultIqamaDelay,
      asrIqama: iqamaDelays[PrayerName.asr] ?? PrayerName.asr.defaultIqamaDelay,
      delayMinutes: (prefs.getInt('azkar_reminder_delay') ?? 10).clamp(0, 120).toInt(),
      morning: morning, evening: evening, completed: (prefs.getStringList('azkar_completed_v1') ?? []).toSet(),
      now: now, stableCalendarIds: true);
    for (final entry in dhikr.entries) {
      final on = entry.key == 'dhikrMorning' ? morning : evening;
      if (!on || completeCalendar || !hasOldScope(entry.key)) changes[entry.key] = entry.value;
    }
    // Migrate previously recurring fixed-hour nawafil to calculated times;
    // retain pending one-shot reminders and persist their exact dates.
    for (final index in [0, 1]) {
      final scope = 'nafila$index';
      final rows = native.where((r) => r.identifier == (43000 + index).toString()).toList();
      final oldDaily = rows.any((r) => r.repeats) && !catalog.scopes.containsKey(scope);
      final daily = prefs.containsKey('nafila_daily_bank_$index') || oldDaily;
      if (daily) {
        final requests = buildNafilaCandidates(index: index, days: calendarDays, now: now, stableCalendarIds: true);
        if (completeCalendar || !hasOldScope(scope) || oldDaily) {
          if (requests.isNotEmpty) changes[scope] = requests;
        }
        if (oldDaily && requests.isNotEmpty) await prefs.setInt('nafila_daily_bank_$index', 0);
      } else if (!catalog.scopes.containsKey(scope)) {
        final oneShot = rows.where((r) => !r.repeats && r.next != null && r.next!.isAfter(now)).toList();
        if (oneShot.isNotEmpty) changes[scope] = [_nafilaCandidate(index, 43000 + index, oneShot.first.next!)];
        else if (!hasOldScope(scope)) changes[scope] = [];
      }
    }
    // Migrate the actual active khatma plan once. Explicit cancellations in
    // the desired catalog must not be resurrected from a completed plan.
    if (!catalog.scopes.containsKey('khatma')) {
      final raw = prefs.getString('khatma_plan_v1');
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        final read = (data['read'] as List? ?? const []).whereType<num>().toSet();
        final minutes = (data['reminderMinutes'] as num?)?.toInt();
        changes['khatma'] = data['start'] != null && read.length < 604 && minutes != null && minutes >= 0 && minutes < 1440 ? [_khatma(minutes)] : [];
      } else {
        final rows = native.where((r) => r.identifier == '42000' && r.next != null && r.repeats).toList();
        if (rows.isNotEmpty) {
          final time = tz.TZDateTime.from(rows.first.next!, tz.local);
          changes['khatma'] = [_khatma(time.hour * 60 + time.minute)];
        }
      }
    }
    return _reconcile(changes);
  });

  Future<void> setNafilaReminder({required int index, DateTime? time, bool daily = false}) => _serialize(() async {
    if (index < 0 || index > 2) throw RangeError.range(index, 0, 2);
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    final scope = 'nafila$index';
    if (time == null) {
      await prefs.remove('nafila_daily_bank_$index');
      await _disableScopes({scope});
      return;
    }
    if (!time.isAfter(DateTime.now())) throw StateError('وقت التذكير غير متاح');
    await _reconcile({scope: [_nafilaCandidate(index, 43000 + index, time, daily: daily)]});
    // The public daily setter is retained for legacy clients; the current
    // UI uses calculated daily candidates through reconcileCalendar.
    if (daily) { await prefs.setInt('nafila_daily_bank_$index', 0); }
    else { await prefs.remove('nafila_daily_bank_$index'); }
  });

  Future<void> scheduleDailyNafila({required int index, required List<PrayerDay> days}) => _serialize(() async {
    final candidates = buildNafilaCandidates(index: index, days: days, now: DateTime.now());
    if (candidates.isEmpty) throw StateError('المواقيت غير متاحة للتذكير');
    await _reconcile({'nafila$index': candidates});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('nafila_daily_bank_$index', 0);
  });

  Future<Set<int>> pendingNafilaReminders() async {
    await initialize();
    final pending = await _plugin.pendingNotificationRequests();
    return pending.map((r) => notificationScope(r.id)).whereType<String>().where((s) => s.startsWith('nafila')).map((s) => int.parse(s.substring(6))).toSet();
  }

  Future<Set<int>> enabledNafilaReminders() async {
    final prefs = await SharedPreferences.getInstance();
    final catalog = NotificationCatalog.decode(prefs.getString(_catalogKey));
    final pending = await pendingNafilaReminders();
    final now = DateTime.now();
    return {
      for (final index in [0, 1])
        if (prefs.containsKey('nafila_daily_bank_$index') ||
            (catalog.scopes['nafila$index'] ?? []).any((c) => c.time.isAfter(now) || c.repeats) ||
            (!catalog.scopes.containsKey('nafila$index') && pending.contains(index))) index,
    };
  }

  Future<void> setFridayReminder({required bool kahf, int? hour, int? minute}) => _serialize(() async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    final key = kahf ? 'friday_kahf_minutes' : 'friday_salawat_minutes';
    final scope = kahf ? 'kahf' : 'fridayEvening';
    if (hour == null || minute == null) {
      await prefs.remove(key);
      if (!kahf) await prefs.setBool('friday_evening_enabled', false);
      await _disableScopes({scope});
      return;
    }
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) throw ArgumentError('Invalid time');
    if (kahf) {
      await _reconcile({scope: [_kahf(hour * 60 + minute)]});
      await prefs.setInt(key, hour * 60 + minute);
    } else {
      // A Thursday reminder is calculated from Maghrib on calendar refresh.
      await prefs.setInt(key, hour * 60 + minute);
      await prefs.setBool('friday_evening_enabled', true);
    }
  });

  Future<Set<int>> pendingFridayReminders() async {
    await initialize();
    return (await _plugin.pendingNotificationRequests()).where((item) => item.id == 45000 || item.id == 45001 || (item.id >= 45100 && item.id <= 45102)).map((item) => item.id).toSet();
  }

  Future<bool> hasFirstAdhanPreAlert() async {
    await initialize();
    return (await _plugin.pendingNotificationRequests()).any((item) => item.title == 'الأذان الأول للجمعة · وقت تقديري');
  }

  Future<void> cancelFridayCalendarReminder(int id) => _serialize(() async {
    if (![45100, 45101, 45102].contains(id)) throw ArgumentError('Invalid reminder');
    await _disableScopes({notificationScope(id)!});
    // Also cancel the merged pre-alert from the old scheduler when it
    // represented the first adhan. The normal Friday adhan is unaffected.
    if (id == 45100) {
      final prefs = await SharedPreferences.getInstance();
      final catalog = NotificationCatalog.decode(prefs.getString(_catalogKey));
      if (catalog.scopes.containsKey('prayer')) {
        catalog.replace({'prayer': catalog.scopes['prayer']!.where((c) => c.family != NotificationFamily.firstAdhan).toList()});
        await prefs.setString(_catalogKey, catalog.encode());
      }
      for (final request in await _plugin.pendingNotificationRequests()) {
        if (notificationScope(request.id) == 'prayer' && request.title == 'الأذان الأول للجمعة · وقت تقديري') await _plugin.cancel(id: request.id);
      }
    }
  });

  Future<void> scheduleFridayCalendar({required List<PrayerDay> days, required int firstAdhanMinutes, required bool firstEnabled, required bool eveningEnabled, required bool lastHourEnabled, bool firstCoveredByPreAlert = false}) => _serialize(() async {
    await _reconcile(buildFridayCandidates(days: days, firstAdhanMinutes: firstAdhanMinutes, firstEnabled: firstEnabled && !firstCoveredByPreAlert, eveningEnabled: eveningEnabled, lastHourEnabled: lastHourEnabled, now: DateTime.now()));
  });

  Future<void> cancelPrayerNotifications() => _serialize(() => _disableScopes({'prayer', 'firstAdhan'}));

  Future<DateTime> scheduleTestNotification() => _serialize(() async {
    await initialize();
    if (!await notificationsAreEnabled()) {
      throw StateError('الإشعارات محجوبة من إعدادات iPhone.');
    }
    const testId = _notificationIdBase + _notificationCount;
    final pending = await _plugin.pendingNotificationRequests();
    if (!pending.any((item) => item.id == testId) && pending.length >= 64) {
      throw StateError('لا توجد مساحة لتنبيه تجريبي إضافي');
    }
    final scheduledAt =
        tz.TZDateTime.now(tz.local).add(const Duration(seconds: 10));
    const details = NotificationDetails(
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        presentBanner: true,
        presentList: true,
        threadIdentifier: 'prayer-times',
        sound: 'adhan_notification.caf',
      ),
    );
    await _plugin.zonedSchedule(
      id: testId,
      title: 'تنبيه تجريبي لمواقيت الصلاة',
      body: 'التنبيهات مفعّلة وستصلك عند الأذان والإقامة.',
      scheduledDate: scheduledAt,
      notificationDetails: details,
      payload: 'open_adhan',
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
    return scheduledAt;
  });

  Future<void> schedule({
    required List<PrayerDay> days,
    Map<PrayerName, Duration> iqamaDelays = const {},
    int preAdhanReminderMinutes = 0,
  }) => _serialize(() async {
    final prefs = await SharedPreferences.getInstance();
    await _reconcile({'prayer': buildPrayerCandidates(days: days, iqamaDelays: iqamaDelays,
      preAdhanReminderMinutes: preAdhanReminderMinutes,
      firstOffset: prefs.getInt('friday_first_adhan_minutes') ?? 60,
      firstEnabled: prefs.getBool('friday_first_enabled') ?? true,
      firstId: _notificationIdBase, limit: _notificationIdBase + _notificationCount,
      now: DateTime.now())});
  });
}
