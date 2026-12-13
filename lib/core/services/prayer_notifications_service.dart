import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:shared_preferences/shared_preferences.dart';

import 'prayer_times_service.dart';
import 'adhan_messages.dart';

enum PrayerNotificationAction { openAdhan, openIqama, openMorningAzkar, openEveningAzkar, openKahf }

DateTime dhikrReminderTime(PrayerDay day, {required bool morning, required Duration iqama, required int delayMinutes}) =>
    day.timeFor(morning ? PrayerName.fajr : PrayerName.asr).add(iqama).add(Duration(minutes: delayMinutes));

/// Capacity after cancelling the app's prayer IDs; other pending IDs are kept.
int prayerNotificationBudget(Iterable<int> pendingIds) {
  final ids = pendingIds.toSet();
  final existingNafila = ids.where((id) => id >= 43000 && id <= 43002).length;
  final reserved = 3 - existingNafila + (ids.contains(42000) ? 0 : 1);
  return (64 - ids.length - reserved).clamp(0, 64);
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
  return (title: 'موعد صلاة الجمعة التقريبي',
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

class PrayerNotificationsService {
  PrayerNotificationsService();

  static const _notificationIdBase = 41000;
  static const _notificationCount = 64;
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  Future<void>? _initialization;
  static Future<void> _scheduleQueue = Future<void>.value();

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
    return await ios?.requestPermissions(
            alert: true, badge: false, sound: true) ??
        false;
  }

  /// Separate ID from prayer alerts so rescheduling prayers never clears it.
  Future<void> scheduleKhatmaReminder({required int hour, required int minute}) => _serialize(() async {
    await initialize();
    final pending = await _plugin.pendingNotificationRequests();
    if (!pending.any((item) => item.id == 42000) && pending.length >= 64) {
      throw StateError('لا توجد مساحة متاحة لتذكير الختمة');
    }
    final now = tz.TZDateTime.now(tz.local);
    var when = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!when.isAfter(now)) when = when.add(const Duration(days: 1));
    await _plugin.zonedSchedule(
      id: 42000,
      title: 'ورد ختمتك',
      body: 'حان وقت وردك اليوم، جعل الله القرآن نورًا لقلبك.',
      scheduledDate: when,
      notificationDetails: const NotificationDetails(iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true)),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  });

  Future<void> cancelKhatmaReminder() => _serialize(() async {
    await initialize();
    await _plugin.cancel(id: 42000);
  });

  Future<void> setDhikrReminder({required bool morning, int? hour, int? minute}) => _serialize(() async {
    await initialize();
    final id = morning ? 44000 : 44001;
    if (hour == null || minute == null) { await _plugin.cancel(id: id); return; }
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) throw ArgumentError('Invalid reminder time');
    final pending = await _plugin.pendingNotificationRequests();
    if (!pending.any((item) => item.id == id) && pending.length >= 64) {
      throw StateError('لا توجد مساحة لتذكير إضافي');
    }
    final now = tz.TZDateTime.now(tz.local);
    var when = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!when.isAfter(now)) when = when.add(const Duration(days: 1));
    await _plugin.zonedSchedule(
      id: id, title: morning ? 'أذكار الصباح' : 'أذكار المساء',
      body: 'حان وقت أذكارك', scheduledDate: when,
      notificationDetails: const NotificationDetails(iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true)),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  });

  Future<void> cancelDhikrForDate({required bool morning, required DateTime date}) => _serialize(() async {
    await initialize();
    final day = '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final payload = 'open_azkar_${morning ? 'morning' : 'evening'}|$day';
    final pending = await _plugin.pendingNotificationRequests();
    for (final item in pending) {
      if ((item.id >= 44000 && item.id < 44014 && item.payload == payload) || (item.id == (morning ? 44000 : 44001) && item.payload == null)) await _plugin.cancel(id: item.id);
    }
  });

  Future<Set<int>> legacyDhikrReminders() async {
    await initialize();
    final pending = await _plugin.pendingNotificationRequests();
    return pending.where((item) => (item.id == 44000 || item.id == 44001) && item.payload == null).map((item) => item.id).toSet();
  }

  Future<void> scheduleDhikrReminders({required List<PrayerDay> days, required Duration fajrIqama, required Duration asrIqama, required int delayMinutes, required bool morning, required bool evening, required Set<String> completed}) => _serialize(() => _scheduleDhikrReminders(days: days, fajrIqama: fajrIqama, asrIqama: asrIqama, delayMinutes: delayMinutes, morning: morning, evening: evening, completed: completed));

  Future<void> schedulePrayersAndDhikr({required List<PrayerDay> prayerDays, required List<PrayerDay> dhikrDays, required Map<PrayerName, Duration> iqamaDelays, required int preAdhanReminderMinutes, required int delayMinutes, required bool morning, required bool evening, required Set<String> completed}) => _serialize(() async {
    await initialize();
    for (var id = 44000; id < 44014; id++) { await _plugin.cancel(id: id); }
    await _schedulePrayers(days: prayerDays, iqamaDelays: iqamaDelays, preAdhanReminderMinutes: preAdhanReminderMinutes);
    await _scheduleDhikrReminders(days: dhikrDays, fajrIqama: iqamaDelays[PrayerName.fajr] ?? PrayerName.fajr.defaultIqamaDelay, asrIqama: iqamaDelays[PrayerName.asr] ?? PrayerName.asr.defaultIqamaDelay, delayMinutes: delayMinutes, morning: morning, evening: evening, completed: completed);
  });

  Future<void> _scheduleDhikrReminders({required List<PrayerDay> days, required Duration fajrIqama, required Duration asrIqama, required int delayMinutes, required bool morning, required bool evening, required Set<String> completed}) async {
    if (delayMinutes < 0 || delayMinutes > 120) throw ArgumentError('Invalid delay');
    await initialize();
    for (var id = 44000; id < 44014; id++) { await _plugin.cancel(id: id); }
    final pending = await _plugin.pendingNotificationRequests();
    var available = prayerNotificationBudget(pending.map((item) => item.id));
    final requiredPeriods = <bool>{};
    final scheduledPeriods = <bool>{};
    final now = DateTime.now();
    const details = NotificationDetails(iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true));
    for (var i = 0; i < days.length && i < 7; i++) {
      final day = days[i];
      final key = '${day.date.year}-${day.date.month.toString().padLeft(2, '0')}-${day.date.day.toString().padLeft(2, '0')}';
      for (final isMorning in [true, false]) {
        if (!(isMorning ? morning : evening) || completed.contains('$key|${isMorning ? 'الصباح' : 'المساء'}')) continue;
        final time = dhikrReminderTime(day, morning: isMorning, iqama: isMorning ? fajrIqama : asrIqama, delayMinutes: delayMinutes);
        if (!time.isAfter(now)) continue;
        requiredPeriods.add(isMorning);
        if (available <= 0) continue;
        await _schedule(id: 44000 + i * 2 + (isMorning ? 0 : 1), title: isMorning ? 'أذكار الصباح' : 'أذكار المساء', body: 'حان وقت أذكارك', time: time, details: details, payload: 'open_azkar_${isMorning ? 'morning' : 'evening'}|$key');
        scheduledPeriods.add(isMorning);
        available--;
      }
    }
    if (!scheduledPeriods.containsAll(requiredPeriods)) throw StateError('لا توجد مساحة كافية لتذكيرات الأذكار');
  }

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

  Future<void> setNafilaReminder({required int index, DateTime? time, bool daily = false}) => _serialize(() async {
    if (index < 0 || index > 2) throw RangeError.range(index, 0, 2);
    await initialize();
    final id = 43000 + index;
    if (time == null) { await _plugin.cancel(id: id); return; }
    if (!time.isAfter(DateTime.now())) throw StateError('وقت التذكير غير متاح');
    final pending = await _plugin.pendingNotificationRequests();
    if (!pending.any((item) => item.id == id) && pending.length >= 64) {
      throw StateError('لا توجد مساحة لتذكير إضافي');
    }
    const labels = ['الضحى', 'قيام الليل', 'الوتر'];
    await _plugin.zonedSchedule(id: id, title: index == 1 ? 'قيام الليل' : 'تذكير ${labels[index]}', body: index == 1 ? 'حان وقت الثلث الأخير من الليل، اغتنم هذه الساعات المباركة بالصلاة والدعاء والاستغفار.' : 'حان وقت الصلاة', scheduledDate: tz.TZDateTime.from(time, tz.local),
      notificationDetails: const NotificationDetails(iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true)), androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, matchDateTimeComponents: daily ? DateTimeComponents.time : null);
  });

  Future<Set<int>> pendingNafilaReminders() async {
    await initialize();
    final pending = await _plugin.pendingNotificationRequests();
    return pending.where((item) => item.id >= 43000 && item.id <= 43002)
        .map((item) => item.id - 43000).toSet();
  }

  Future<void> setFridayReminder({required bool kahf, int? hour, int? minute}) => _serialize(() async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    final key = kahf ? 'friday_kahf_minutes' : 'friday_salawat_minutes';
    final id = kahf ? 45000 : 45001;
    if (hour == null || minute == null) { await _plugin.cancel(id: id); await prefs.remove(key); return; }
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) throw ArgumentError('Invalid time');
    final pending = await _plugin.pendingNotificationRequests();
    if (!pending.any((item) => item.id == id) && prayerNotificationBudget(pending.map((item) => item.id)) < 1) throw StateError('لا توجد مساحة للتذكير');
    await _scheduleFriday(kahf, hour * 60 + minute);
    await prefs.setInt(key, hour * 60 + minute);
  });

  Future<Set<int>> pendingFridayReminders() async {
    await initialize();
    return (await _plugin.pendingNotificationRequests()).where((item) => item.id == 45000 || item.id == 45001).map((item) => item.id).toSet();
  }

  Future<void> _scheduleFriday(bool kahf, int minutes) async {
    final now = tz.TZDateTime.now(tz.local);
    var when = tz.TZDateTime(tz.local, now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
    while (when.weekday != DateTime.friday || !when.isAfter(now)) { when = when.add(const Duration(days: 1)); }
    await _plugin.zonedSchedule(id: kahf ? 45000 : 45001, title: kahf ? 'سورة الكهف' : 'الصلاة على النبي ﷺ', body: kahf ? 'تذكير بقراءة سورة الكهف يوم الجمعة' : 'أكثروا من الصلاة على النبي ﷺ يوم الجمعة', scheduledDate: when, notificationDetails: const NotificationDetails(iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true)), payload: kahf ? 'open_kahf' : null, androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime);
  }

  Future<void> cancelPrayerNotifications() => _serialize(_cancelPrayerNotifications);

  Future<void> _cancelPrayerNotifications() async {
    await initialize();
    for (var index = 0; index < _notificationCount; index++) {
      await _plugin.cancel(id: _notificationIdBase + index);
    }
  }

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
    await _plugin.cancel(id: testId);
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
  }) => _serialize(() => _schedulePrayers(
        days: days,
        iqamaDelays: iqamaDelays,
        preAdhanReminderMinutes: preAdhanReminderMinutes,
      ));

  Future<void> _schedulePrayers({
    required List<PrayerDay> days,
    required Map<PrayerName, Duration> iqamaDelays,
    required int preAdhanReminderMinutes,
  }) async {
    await initialize();
    await _plugin.cancel(id: 45000);
    await _plugin.cancel(id: 45001);
    await _cancelPrayerNotifications();
    var id = _notificationIdBase;
    final pending = await _plugin.pendingNotificationRequests();
    final limit = _notificationIdBase + prayerNotificationBudget(pending.map((item) => item.id)).clamp(0, _notificationCount);
    final now = DateTime.now();
    const adhanDetails = NotificationDetails(
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        presentBanner: true,
        presentList: true,
        threadIdentifier: 'prayer-times',
        sound: 'adhan_notification.caf',
      ),
    );
    const iqamaDetails = NotificationDetails(
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        presentBanner: true,
        presentList: true,
        threadIdentifier: 'prayer-times',
        sound: 'iqama_notification.caf',
      ),
    );
    const reminderDetails = NotificationDetails(
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        presentBanner: true,
        presentList: true,
        threadIdentifier: 'prayer-times',
      ),
    );
    for (final day in days) {
      for (final prayer in PrayerName.values) {
        final adhan = day.timeFor(prayer);
        final iqama = adhan.add(
          iqamaDelays[prayer] ?? prayer.defaultIqamaDelay,
        );
        final reminder =
            adhan.subtract(Duration(minutes: preAdhanReminderMinutes));
        final friday = isApproximateFridayPrayer(prayer, adhan);
        if (preAdhanReminderMinutes > 0 &&
            reminder.isAfter(now) &&
            id < limit) {
          final text = friday
              ? fridayPrayerNotificationText(reminder: true, minutes: preAdhanReminderMinutes)
              : preAdhanReminderText(prayer, preAdhanReminderMinutes);
          await _schedule(
            id: id++,
            title: text.title,
            body: text.body,
            time: reminder,
            details: reminderDetails,
          );
        }
        if (adhan.isAfter(now) && id < limit) {
          final fridayText = friday ? fridayPrayerNotificationText(reminder: false) : null;
          await _schedule(
            id: id++,
            title: fridayText?.title ?? 'حان وقت صلاة ${prayer.arabicName}',
            body: fridayText?.body ?? adhanMessageFor(prayer, adhan),
            time: adhan,
            details: adhanDetails,
            payload: 'open_adhan',
          );
        }
        if (iqama.isAfter(now) &&
            id < limit) {
          final fridayText = friday ? fridayPrayerNotificationText(reminder: false, iqama: true) : null;
          await _schedule(
            id: id++,
            title: fridayText?.title ?? 'إقامة صلاة ${prayer.arabicName}',
            body: fridayText?.body ?? 'قد قامت الصلاة',
            time: iqama,
            details: iqamaDetails,
            payload: 'open_iqama',
          );
        }
      }
    }
    final prefs = await SharedPreferences.getInstance();
    var remaining = prayerNotificationBudget((await _plugin.pendingNotificationRequests()).map((item) => item.id));
    for (final kahf in [true, false]) {
      final minutes = prefs.getInt(kahf ? 'friday_kahf_minutes' : 'friday_salawat_minutes');
      if (minutes != null && remaining > 0) { await _scheduleFriday(kahf, minutes); remaining--; }
    }
  }

  Future<void> _schedule({
    required int id,
    required String title,
    required String body,
    required DateTime time,
    required NotificationDetails details,
    String? payload,
  }) =>
      _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime.from(time, tz.local),
        notificationDetails: details,
        payload: payload,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
}
