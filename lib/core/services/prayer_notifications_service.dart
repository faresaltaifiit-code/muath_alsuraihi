import 'devotional_messages.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/arabic_count.dart';
import '../constants/adhan_content.dart';
import 'prayer_times_service.dart';
import 'adhan_messages.dart';
import 'friday_messages.dart';
import 'notification_plan.dart';
import 'notification_catalog.dart';
import 'phone_time_zone.dart';
import 'pending_notification_snapshot.dart';
import '../../features/calendar/data/occasions.dart';
import '../../features/khatma/data/khatma_store.dart';
import '../../features/ramadan/data/ramadan_alerts.dart';
import '../../features/siraj/data/dear.dart';
import '../../features/siraj/data/siraj_reminders.dart';
import '../../features/prayer_times/data/nafila_times.dart';
import 'hijri_announcements.dart';

enum PrayerNotificationAction { openMorningAzkar, openEveningAzkar, openSleepAzkar, openKahf, openPrayerTimes, openKhatma, openReading, openCalendar, openMishkat, openKinTree, openUnseen, openDeparted, askOfSiraj }

/// Off until the listener asks to hear it.
const qiyamVerseKey = 'qiyam_verse';
const qiyamVerseSound = 'istighfar_notification.caf';

const iqamaPayload = 'open_iqama_system';

/// An adhan with the phone's own tone for one prayer. It is no [AdhanVoice], so
/// that choosing another voice leaves it as it is.
const plainAdhanPayload = 'open_prayer_alert';

/// Changes only audible adhan requests; keeps IDs, timing and recurrence.
NotificationCandidate applyAdhanVoices(NotificationCandidate candidate, AdhanVoices voices) {
  final adhan = adhanOfPayload(candidate.payload);
  if (adhan == null) return candidate;
  final voice = adhan.fajr ? voices.fajr : voices.others;
  return NotificationCandidate(
    id: candidate.id, time: candidate.time, family: candidate.family,
    title: candidate.title, body: candidate.body,
    payload: voice.payload(fajr: adhan.fajr), sound: voice.sound(fajr: adhan.fajr),
    repeats: candidate.repeats, recurrence: candidate.recurrence,
    prayerKind: candidate.prayerKind,
  );
}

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
  return (
    title: 'بقي ${minutesCount(minutes)} على أذان ${prayer.arabicName}',
    body: switch (prayer) {
      PrayerName.fajr => 'استيقظ بهدوء، واستعد للصلاة.',
      PrayerName.dhuhr => 'رتّب شغلك، واستعد للصلاة.',
      PrayerName.asr => 'أنهِ ما بيدك، وتوضأ للصلاة.',
      PrayerName.maghrib => 'قرب الغروب، فاستعد للصلاة.',
      PrayerName.isha => 'توضأ، واستعد للصلاة.',
    },
  );
}

/// Friday's mosque time is not provided by the current calculation service.
/// The user has selected calculated Dhuhr as an explicitly approximate proxy.
bool isApproximateFridayPrayer(PrayerName prayer, DateTime adhan) =>
    prayer == PrayerName.dhuhr && adhan.weekday == DateTime.friday;

({String title, String body}) fridayPrayerNotificationText(
    {required bool reminder, int minutes = 0, bool iqama = false}) {
  if (reminder) {
    return (title: 'بقي ${minutesCount(minutes)} على صلاة الجمعة',
      body: 'توجّه إلى مسجدك بسكينة. الوقت تقريبي، وقد يختلف في مسجدك.');
  }
  if (iqama) {
    return (title: 'إقامة صلاة الجمعة',
      body: 'قد قامت الصلاة. الوقت تقريبي، وقد يختلف في مسجدك.');
  }
  return (title: 'الأذان الثاني لصلاة الجمعة',
    body: 'أنصت للخطبة، وأقبل على صلاتك. الوقت تقريبي، وقد يختلف في مسجدك.');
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
  static final _nativeEventIds = <String>{};
  static String? _lastPayload;
  static DateTime? _lastHandledAt;

  /// Who the last reminder of «سِراج الودّ» that was tapped asks about.
  static ({int slot, bool again})? sirajQuestion;

  static Stream<PrayerNotificationAction> get actions => _controller.stream;

  static PrayerNotificationAction? takePendingAction() {
    final action = _pendingAction;
    _pendingAction = null;
    return action;
  }

  static void handle(NotificationResponse response) {
    handlePayload(response.payload);
  }

  // The iOS bridge identifies an actual delivered notification, not just its
  // payload. Distinct notifications may legitimately share the same payload.
  static void handleNativeEvent(Object? raw) {
    if (raw is! Map<Object?, Object?>) return;
    final id = raw['eventId'];
    final payload = raw['payload'];
    if (id is! String || id.isEmpty || payload is! String) return;
    if (!_nativeEventIds.add(id)) return;
    if (_nativeEventIds.length > 128) _nativeEventIds.remove(_nativeEventIds.first);
    _dispatch(payload, deduplicateByPayload: false);
  }

  static void handlePayload(String? payload) =>
      _dispatch(payload, deduplicateByPayload: true);

  static void _dispatch(String? payload, {required bool deduplicateByPayload}) {
    final now = DateTime.now();
    if (deduplicateByPayload && payload == _lastPayload &&
        _lastHandledAt != null &&
        now.difference(_lastHandledAt!) < const Duration(seconds: 2)) {
      return;
    }
    final action = switch (payload) {
      'open_kahf' => PrayerNotificationAction.openKahf,
      // Taps on the phone's own widgets arrive the same way.
      'open_prayer_times' => PrayerNotificationAction.openPrayerTimes,
      'open_khatma' => PrayerNotificationAction.openKhatma,
      'open_reading' => PrayerNotificationAction.openReading,
      'open_calendar' => PrayerNotificationAction.openCalendar,
      'open_mishkat' => PrayerNotificationAction.openMishkat,
      _ when sirajQuestionOf(payload) != null => PrayerNotificationAction.askOfSiraj,
      'open_rahm' => PrayerNotificationAction.openKinTree,
      'open_ghayb' => PrayerNotificationAction.openUnseen,
      'open_qandil' => PrayerNotificationAction.openDeparted,
      _ when payload?.startsWith('open_azkar_morning|') == true => PrayerNotificationAction.openMorningAzkar,
      'open_azkar_sleep' => PrayerNotificationAction.openSleepAzkar,
      _ when payload?.startsWith('open_azkar_evening|') == true => PrayerNotificationAction.openEveningAzkar,
      _ => null,
    };
    if (action != null) {
      if (action == PrayerNotificationAction.askOfSiraj) sirajQuestion = sirajQuestionOf(payload);
      _lastPayload = payload;
      _lastHandledAt = now;
      if (_controller.hasListener) {
        _controller.add(action);
      } else {
        _pendingAction = action;
      }
    }
  }
}

/// The wait of the first of [days], for reminders that are told one wait.
Duration _waitOf(List<PrayerDay> days, PrayerName prayer, Map<PrayerName, Duration> chosen) =>
    days.isEmpty ? chosen[prayer] ?? prayer.defaultIqamaDelay : days.first.iqamaWait(prayer, chosen);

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
  PrayerAlert Function(PrayerName prayer, DateTime day)? alertFor,
}) {
  final result = <NotificationCandidate>[];
  var id = firstId;
  int candidateId(PrayerDay day, PrayerName prayer, int kind) => stableCalendarIds
      ? firstId + (day.date.weekday - 1) * 15 + prayer.index * 3 + kind
      : id++;
  for (final day in days) {
    for (final prayer in PrayerName.values) {
      final alert = alertFor?.call(prayer, day.date) ?? PrayerAlert.adhan;
      if (alert == PrayerAlert.none) continue;
      final adhan = day.timeFor(prayer);
      final iqama = adhan.add(day.iqamaWait(prayer, iqamaDelays));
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
        final voice = const AdhanVoices().of(prayer), fajr = prayer == PrayerName.fajr;
        result.add(NotificationCandidate(id: candidateId(day, prayer, 1), time: adhan, family: NotificationFamily.prayer,
          prayerKind: PrayerNotificationKind.adhan,
          title: text?.title ?? 'حان وقت صلاة ${prayer.arabicName}',
          body: text?.body ?? adhanMessageFor(prayer, adhan),
          sound: alert == PrayerAlert.adhan ? voice.sound(fajr: fajr) : null,
          payload: alert == PrayerAlert.adhan ? voice.payload(fajr: fajr) : plainAdhanPayload));
      }
      if (iqama.isAfter(now) && id < limit) {
        final text = friday ? fridayPrayerNotificationText(reminder: false, iqama: true) : null;
        result.add(NotificationCandidate(id: candidateId(day, prayer, 2), time: iqama, family: NotificationFamily.prayer,
          prayerKind: PrayerNotificationKind.iqama,
          title: text?.title ?? 'إقامة صلاة ${prayer.arabicName}',
          body: text?.body ?? 'قد قامت الصلاة. اترك ما بيدك، وأقبل على صلاتك.',
          // The phone's own tone; a tap only opens the app.
          payload: iqamaPayload));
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
      final message = devotionalMessage(isMorning ? Devotion.morning : Devotion.evening, day.date);
      result[isMorning ? 'dhikrMorning' : 'dhikrEvening']!.add(NotificationCandidate(
        id: 44000 + (stableCalendarIds ? day.date.weekday - 1 : i) * 2 + (isMorning ? 0 : 1),
        time: time, family: NotificationFamily.dhikr,
        title: message.title, body: message.body,
        payload: 'open_azkar_${isMorning ? 'morning' : 'evening'}|$key',
      ));
    }
  }
  return result;
}

Map<String, List<NotificationCandidate>> buildFridayCandidates({
  required List<PrayerDay> days, required int firstAdhanMinutes,
  required bool firstEnabled, required bool eveningEnabled, required bool lastHourEnabled,
  required DateTime now, bool plainFirst = false,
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
          body: fridayMessage(FridayMessageKind.firstAdhan, date),
          sound: plainFirst ? null : const AdhanVoices().others.sound(fajr: false),
          payload: plainFirst ? plainAdhanPayload : const AdhanVoices().others.payload(fajr: false)));
      }
      if (lastHourEnabled && last.isAfter(now) && result['fridayLast']!.isEmpty) {
        result['fridayLast']!.add(NotificationCandidate(id: 45102, time: last, family: NotificationFamily.friday,
          title: 'ساعة الإجابة يوم الجمعة', body: 'أقبلت آخر ساعة من يوم الجمعة، فأكثروا من الدعاء، واسألوا الله من فضله، ولا تنسوا والديكم وأحبتكم من صالح دعائكم.'));
      }
    } else if (date.weekday == DateTime.thursday) {
      final time = day.timeFor(PrayerName.maghrib).add(const Duration(minutes: 30));
      if (eveningEnabled && time.isAfter(now) && result['fridayEvening']!.isEmpty) {
        final message = devotionalMessage(Devotion.salawat, date);
        result['fridayEvening']!.add(NotificationCandidate(id: 45101, time: time, family: NotificationFamily.friday,
          title: message.title, body: message.body));
      }
    }
  }
  return result;
}

NotificationCandidate _nafilaCandidate(int index, int id, DateTime time, {bool daily = false, bool recited = false}) {
  final message = recited ? istighfarMessage : devotionalMessage(index == 0 ? Devotion.duha : Devotion.qiyam, time);
  return NotificationCandidate(id: id, time: time, family: NotificationFamily.nafila,
    title: index == 2 ? 'تذكير الوتر' : message.title,
    body: index == 2 ? 'حان وقت الصلاة' : message.body,
    sound: recited ? qiyamVerseSound : null,
    repeats: daily, recurrence: daily ? 'daily' : null);
}

/// With [verse], the reminder of every Friday night, the one that begins on
/// Thursday at maghrib, arrives with its verse recited.
List<NotificationCandidate> buildNafilaCandidates({required int index, required List<PrayerDay> days, required DateTime now, bool stableCalendarIds = false, bool verse = false}) {
  if (index != 0 && index != 1) throw ArgumentError('Invalid nafila');
  final result = <NotificationCandidate>[];
  for (var i = 0; i < days.length; i++) {
    final times = NafilaTimes.fromDays(days[i], i + 1 < days.length ? days[i + 1] : null);
    final time = index == 0 ? times.duhaStart : times.lastThird;
    if (time == null || !time.isAfter(now)) continue;
    final slot = stableCalendarIds ? days[i].date.weekday - 1 : result.length;
    result.add(_nafilaCandidate(index, 43200 + index * 20 + slot, time,
      recited: verse && index == 1 && days[i].date.weekday == DateTime.thursday));
    if (result.length == 7) break;
  }
  return result;
}

/// Every other day, a quarter of an hour after the Asr prayer.
List<NotificationCandidate> buildReadingCandidates({required List<PrayerDay> days, required Duration asrIqama, required DateTime now}) => [
  for (final day in days.take(7))
    if (readingMessage(day.date) case final message?)
      if (day.timeFor(PrayerName.asr).add(asrIqama + const Duration(minutes: 15)) case final time when time.isAfter(now))
        NotificationCandidate(id: 45300 + day.date.weekday - 1, time: time, family: NotificationFamily.reading,
          title: message.title, body: message.body, payload: 'open_reading'),
];

/// The same reminder, repeated by the phone itself at the hour it has now. Each
/// opening of the app sets the hour again from the prayer times.
NotificationCandidate _lasting(NotificationCandidate candidate, String recurrence, {int? id, String? payload}) =>
    NotificationCandidate(
      id: id ?? candidate.id, time: candidate.time, family: candidate.family,
      title: candidate.title, body: candidate.body, payload: payload ?? candidate.payload,
      sound: candidate.sound, repeats: true, recurrence: recurrence,
    );

class PrayerNotificationsService {
  PrayerNotificationsService({bool? useNativeTransactions, int? capacity})
      : _useNativeTransactions = useNativeTransactions ?? Platform.isIOS,
        _capacity = capacity ?? (Platform.isAndroid ? 200 : 64);

  /// iOS keeps no more than 64 requests. Android has room for a whole week.
  final int _capacity;
  final bool _useNativeTransactions;

  static const _notificationIdBase = 41000;
  static const _notificationCount = 64;

  /// How many requests of the occasions are with the phone at a time.
  static const _nearOccasions = 6;

  /// Two whole days of those of Ramadan, four a day at most.
  static const _nearRamadan = 8;

  /// Those of «سِراج الودّ». The prayers furthest away make room for them.
  static const _nearSiraj = 12;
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

  Future<void> initialize() => _initialization ??= _initializeOrForget();

  /// A failed start is not remembered, so that the next refresh tries again.
  Future<void> _initializeOrForget() async {
    try {
      await _initialize();
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  Future<void> _initialize() async {
    // Initializing the database before making a TZDateTime is required for
    // reliable iOS scheduling; without it tz.local falls back to UTC.
    tz_data.initializeTimeZones();
    tz.setLocalLocation(phoneTimeZone());
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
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
      onDidReceiveNotificationResponse: (response) {
        // Recognized iOS taps have one owner: AppDelegate's native bridge.
        if (!Platform.isIOS) PrayerNotificationEvents.handle(response);
      },
    );
    // These recordings are gone; their channels would stay in the phone's settings.
    for (final gone in ['iqama', 'adhan_takbeer', 'adhan_nafis_takbeer']) {
      await _android?.deleteNotificationChannel(channelId: gone);
    }
    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    final response = launchDetails?.notificationResponse;
    if (!Platform.isIOS && launchDetails?.didNotificationLaunchApp == true && response != null) {
      // Allow the widget tree to subscribe before sending the launch action.
      scheduleMicrotask(() => PrayerNotificationEvents.handle(response));
    }
  }

  /// Android fixes the sound of a channel when it is created, so each sound
  /// has its own channel. The files are in android/app/src/main/res/raw.
  static AndroidNotificationDetails _androidDetails(String? sound, String? payload, String body) {
    final name = sound?.replaceFirst('.caf', '');
    final (id, title) = switch (name) {
      'adhan_notification' => ('adhan', 'الأذان بصوت معاذ السريحي'),
      'adhan_nafis_notification' => ('adhan_nafis', 'الأذان بصوت أحمد النفيس'),
      'adhan_farouq_notification' => ('adhan_farouq', 'الأذان بصوت فاروق حضراوي'),
      'adhan_fajr_farouq_notification' => ('adhan_fajr_farouq', 'أذان الفجر · الصلاة خير من النوم'),
      'istighfar_notification' => ('istighfar', 'الاستغفار في آخر الليل'),
      _ when payload == iqamaPayload => ('iqama_system', 'الإقامة بنغمة الجوال'),
      _ when payload == plainAdhanPayload || adhanOfPayload(payload)?.voice == AdhanVoice.system => ('adhan_system', 'الأذان بنغمة الجوال'),
      _ => ('reminders', 'التذكيرات والأذكار'),
    };
    return AndroidNotificationDetails(
      id,
      title,
      importance: Importance.high,
      priority: Priority.high,
      color: const Color(0xff14503f),
      // Without it Android shows the first line only.
      styleInformation: BigTextStyleInformation(body),
      sound: name == null ? null : RawResourceAndroidNotificationSound(name),
      category: name == null || name == 'istighfar_notification'
          ? AndroidNotificationCategory.reminder
          : AndroidNotificationCategory.alarm,
      // Android shows no more than fifty of one app, then drops the new ones,
      // the adhan too. What is never cleared by hand leaves after half a day.
      timeoutAfter: const Duration(hours: 12).inMilliseconds,
    );
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  /// The adhan must sound on time. If the phone refuses exact alarms, the
  /// reminder is still sent, a few minutes late at worst.
  Future<AndroidScheduleMode> _androidMode() async =>
      await _android?.canScheduleExactNotifications() ?? false
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;

  /// Whether the phone still holds back the exact time of the adhan. Only
  /// Android 14 and later do, until the person allows it.
  Future<bool> needsExactPermission() async {
    try {
      return !(await _android?.canScheduleExactNotifications() ?? true);
    } catch (_) {
      return false;
    }
  }

  /// Opens the setting of the phone, then sets again at the exact time what
  /// was scheduled roughly before.
  Future<void> requestExactPermission() async {
    try {
      if (await _android?.requestExactAlarmsPermission() ?? false) {
        await reconcileNotifications({});
      }
    } catch (_) {
      // The next opening of the app schedules everything again.
    }
  }

  Future<bool> requestPermission() async {
    await initialize();
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    final existing = await ios?.checkPermissions();
    final granted = Platform.isAndroid
        ? await _android?.requestNotificationsPermission() ?? false
        : (existing?.isEnabled == true && existing?.isAlertEnabled == true) || (await ios?.requestPermissions(
            alert: true, badge: false, sound: true) ?? false);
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

  static String? _soundOf(String? payload) => switch (adhanOfPayload(payload)) {
        null => null,
        final adhan => adhan.voice.sound(fajr: adhan.fajr),
      };
  final _pendingBridge = const PendingNotificationBridge();

  Future<AdhanVoices> readAdhanVoices() async =>
      AdhanVoices.read(await SharedPreferences.getInstance());

  Future<void> setAdhanVoices(AdhanVoices voices) => _serialize(() async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    final previous = {
      for (final key in [adhanVoicePreferenceKey, fajrAdhanVoicePreferenceKey]) key: prefs.getString(key),
    };
    if (AdhanVoices.read(prefs) == voices) return;
    final oldRaw = prefs.getString(_catalogKey);
    final catalog = NotificationCatalog.decode(oldRaw);
    final now = DateTime.now();
    final oldById = {for (final c in catalog.future(now)) c.id: c};
    final changed = <NotificationCandidate>[];
    // An adhan whose voice is another one now.
    bool changes(String? payload) => switch (adhanOfPayload(payload)) {
      null => false,
      final adhan => (adhan.fajr ? voices.fajr : voices.others).payload(fajr: adhan.fajr) != payload,
    };
    if (_useNativeTransactions) {
      // Use actual pending times, not fresh calculations or a new allocation.
      for (final row in await _pendingBridge.read()) {
        if (!changes(row.payload)) continue;
        final id = int.tryParse(row.identifier);
        final next = row.next;
        if (id == null || next == null || row.triggerType != 'calendar') {
          throw StateError('Unrecognized pending adhan request');
        }
        if (!next.isAfter(now)) continue;
        final old = oldById[id];
        final candidate = NotificationCandidate(
          id: id, time: next,
          family: old?.family ?? (notificationScope(id) == 'firstAdhan'
              ? NotificationFamily.firstAdhan : NotificationFamily.prayer),
          title: row.title, body: row.body, payload: row.payload,
          sound: _soundOf(row.payload),
          repeats: row.repeats,
          recurrence: row.repeats
              ? (row.components.containsKey('weekday') ? 'weekly' : 'daily')
              : null,
          prayerKind: old?.prayerKind,
        );
        changed.add(applyAdhanVoices(candidate, voices));
      }
    } else {
      // This application targets iOS. Keep the non-native test path explicit:
      // unknown legacy times cannot be safely reconstructed by the plugin.
      for (final row in await _plugin.pendingNotificationRequests()) {
        if (!changes(row.payload)) continue;
        final candidate = oldById[row.id];
        if (candidate == null) throw StateError('Unknown pending adhan time');
        changed.add(applyAdhanVoices(candidate, voices));
      }
    }
    catalog.replace({
      for (final entry in catalog.scopes.entries)
        entry.key: entry.value.map((c) => applyAdhanVoices(c, voices)).toList(),
    });
    Future<void> update() async {
      for (final candidate in changed) {
        if (candidate.time.isAfter(DateTime.now())) {
          await _scheduleCandidate(candidate);
        }
      }
      if (_useNativeTransactions && changed.isNotEmpty) {
        final rows = {for (final row in await _pendingBridge.read()) row.identifier: row};
        for (final candidate in changed) {
          if (!candidate.time.isAfter(DateTime.now())) continue;
          final row = rows[candidate.id.toString()];
          if (row == null || !_matches(candidate, row)) {
            throw StateError('Adhan replacement verification failed');
          }
        }
      }
      if (!await prefs.setString(_catalogKey, catalog.encode()) ||
          !await prefs.setString(adhanVoicePreferenceKey, voices.others.name) ||
          !await prefs.setString(fajrAdhanVoicePreferenceKey, voices.fajr.name)) {
        throw StateError('Could not save adhan voice');
      }
    }
    try {
      if (changed.isEmpty) {
        await update();
      } else {
        await _withRollback(update, ids: changed.map((c) => c.id).toSet());
      }
    } catch (_) {
      if (oldRaw == null) {
        await prefs.remove(_catalogKey);
      } else {
        await prefs.setString(_catalogKey, oldRaw);
      }
      for (final MapEntry(:key, :value) in previous.entries) {
        if (value == null) {
          await prefs.remove(key);
        } else {
          await prefs.setString(key, value);
        }
      }
      rethrow;
    }
  });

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
    // A traveller may have landed in another zone since the app was opened.
    tz.setLocalLocation(phoneTimeZone());
    final prefs = await SharedPreferences.getInstance();
    final oldRaw = prefs.getString(_catalogKey);
    final catalog = NotificationCatalog.decode(oldRaw);
    final oldCandidates = {
      for (final c in catalog.future(DateTime.now())) c.id: c,
    };
    final previousRenewal = catalog.scopes['renewal']?.firstOrNull;
    catalog.replace(changes);
    final voices = AdhanVoices.read(prefs);
    catalog.replace({
      for (final entry in catalog.scopes.entries)
        entry.key: entry.value.map((c) => applyAdhanVoices(c, voices)).toList(),
    });
    final unifiedOn = prefs.getBool('unified_notifications_v255') == true;
    if (unifiedOn) catalog.replace({'renewal': []});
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
    // The daily portion of a Khatma already calls to the Quran.
    final hasKhatma = catalog.scopes['khatma']?.isNotEmpty ?? false;
    final wanted = catalog.future(now)
        .where((c) => !hasKhatma || c.family != NotificationFamily.reading).toList();
    // What the reader wrote comes before all the rest, the nearest first; the
    // others take its place as their time comes near.
    final occasions = (wanted.where((c) => c.family == NotificationFamily.occasion).toList()
      ..sort((a, b) => a.time.compareTo(b.time))).take(math.min(_nearOccasions, _capacity - external)).toList();
    final ramadan = (wanted.where((c) => c.family == NotificationFamily.ramadan).toList()
      ..sort((a, b) => a.time.compareTo(b.time))).take(math.min(_nearRamadan, _capacity - external - occasions.length)).toList();
    final siraj = nearestOfSiraj(wanted.where((c) => c.family == NotificationFamily.siraj),
        math.min(_nearSiraj, _capacity - external - occasions.length - ramadan.length));
    final near = [...occasions, ...ramadan, ...siraj];
    final desired = wanted.where((c) => !const {NotificationFamily.occasion, NotificationFamily.ramadan, NotificationFamily.siraj}.contains(c.family)).toList();
    final khatma = [...near, if (unifiedOn) ...desired.where((c) => c.family == NotificationFamily.khatma).take(_capacity - external - near.length)];
    final reserved = external + khatma.length;
    final reserveRenewal = unifiedOn && reserved < _capacity - 1 &&
        desired.any((c) => c.family == NotificationFamily.prayer);
    final plan = [...khatma, ...allocateNotificationPlan(
      candidates: desired.where((c) => !khatma.contains(c)), externalPending: reserved + (reserveRenewal ? 1 : 0), now: now,
      protectedPrayerCount: 40 - siraj.length, capacity: _capacity,
    )];
    if (reserveRenewal) {
      final last = plan.where((c) => c.family == NotificationFamily.prayer).last.time;
      final reminder = last.subtract(const Duration(hours: 24));
      final coverage = 'renewal:${last.millisecondsSinceEpoch}';
      final sameCoverage = previousRenewal?.payload == coverage;
      final renewal = NotificationCandidate(id: 45206,
        time: sameCoverage ? previousRenewal!.time : reminder.isAfter(now) ? reminder : now.add(const Duration(seconds: 5)),
        payload: coverage,
        family: NotificationFamily.prayer, title: 'كن على موعدٍ مع الطاعات',
        body: 'افتح التطبيق لتجديد إشعارات الصلاة والأذكار، حتى لا تفوتك مواقيت العبادات والتذكيرات اليومية.');
      if (renewal.time.isAfter(now)) plan.add(renewal);
      catalog.replace({'renewal': [renewal]});
    }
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
        if (afterIds.length > _capacity || !afterIds.containsAll(expected) || afterIds.any((raw) {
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
      notificationDetails: NotificationDetails(android: _androidDetails(candidate.sound, candidate.payload, candidate.body), iOS: DarwinNotificationDetails(
        presentAlert: true, presentSound: true, presentBanner: true, presentList: true,
        threadIdentifier: prayer ? 'prayer-times' : null, sound: candidate.sound,
      )),
      payload: candidate.payload,
      androidScheduleMode: await _androidMode(),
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

  Future<void> setOccasions(List<NotificationCandidate> candidates) =>
      _serialize(() => _reconcile({'occasions': candidates}));

  Future<void> setSiraj(List<NotificationCandidate> candidates) =>
      _serialize(() => _reconcile({'siraj': candidates}));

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
    if (!prefs.containsKey('unified_notifications_v255') && scopes.isNotEmpty) await _disableScopes(scopes);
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
      ...buildDhikrCandidates(days: dhikrDays, fajrIqama: _waitOf(dhikrDays, PrayerName.fajr, iqamaDelays), asrIqama: _waitOf(dhikrDays, PrayerName.asr, iqamaDelays), delayMinutes: delayMinutes, morning: morning, evening: evening, completed: completed, now: DateTime.now()),
    });
  });

  Future<bool> notificationsAreEnabled() async {
    await initialize();
    if (Platform.isAndroid) {
      return await _android?.areNotificationsEnabled() ?? false;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    final permissions = await ios?.checkPermissions();
    return permissions?.isEnabled == true &&
        permissions?.isAlertEnabled == true;
  }

  Future<void> openNotificationSettings() async {
    await initialize();
    if (Platform.isAndroid) {
      await _transactionChannel.invokeMethod<void>('openNotificationSettings');
      return;
    }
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
    PrayerAlert Function(PrayerName prayer, DateTime day)? alertFor,
  }) => _serialize(() async {
    await initialize();
    tz.setLocalLocation(phoneTimeZone());
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final catalog = NotificationCatalog.decode(prefs.getString(_catalogKey));
    final unified = prefs.getBool('unified_notifications_v255');
    final enabled = unified ?? prefs.getBool('prayer_alerts_enabled') ?? alertsEnabled;
    final offset = prefs.getInt('friday_first_adhan_minutes') ?? 60;
    final firstMinutes = [15, 30, 45, 60].contains(offset) ? offset : 60;
    // The first adhan of Friday goes with the prayer it calls to.
    final fridayAlert = alertFor?.call(PrayerName.dhuhr, _nextFixed(0, weekly: true)) ?? PrayerAlert.adhan;
    final firstEnabled = enabled && fridayAlert != PrayerAlert.none && (unified ?? prefs.getBool('friday_first_enabled') ?? true);
    final eveningEnabled = unified ?? prefs.getBool('friday_evening_enabled') ?? prefs.containsKey('friday_salawat_minutes');
    final lastEnabled = unified ?? prefs.getBool('friday_last_hour_enabled') ?? true;
    final days = calendarDays.where((d) => !DateTime(d.date.year, d.date.month, d.date.day).isBefore(DateTime(now.year, now.month, now.day))).toList();
    final friday = buildFridayCandidates(days: days, firstAdhanMinutes: firstMinutes,
      firstEnabled: firstEnabled, eveningEnabled: eveningEnabled, lastHourEnabled: lastEnabled, now: now, plainFirst: fridayAlert == PrayerAlert.alert);
    final firstTimes = {
      ...friday['firstAdhan']!.map((c) => c.time),
      if (firstEnabled && !completeCalendar && friday['firstAdhan']!.isEmpty)
        ...(catalog.scopes['firstAdhan'] ?? []).map((c) => c.time),
    };
    final prayer = enabled ? buildPrayerCandidates(days: prayerDays, iqamaDelays: iqamaDelays,
      preAdhanReminderMinutes: preAdhanReminderMinutes, firstOffset: firstMinutes,
      firstEnabled: false, firstId: 41100, limit: 41205, now: now, stableCalendarIds: true, alertFor: alertFor)
      .where((c) => c.family != NotificationFamily.preAdhan || !firstTimes.contains(c.time) || !c.title.contains('الجمعة')).toList()
      : <NotificationCandidate>[];
    final native = _useNativeTransactions ? await _pendingBridge.read() : <PendingNotificationSnapshot>[];
    final changes = <String, List<NotificationCandidate>>{'prayer': prayer};
    final occasions = readOccasions(prefs);
    if (occasions.isNotEmpty || catalog.scopes.containsKey('occasions')) {
      changes['occasions'] = occasionCandidates(occasions, await HijriAnnouncements().saved(), now);
    }
    final siraj = Siraj.read(prefs);
    if (siraj.people.isNotEmpty || catalog.scopes.containsKey('siraj')) {
      changes['siraj'] = sirajCandidates(siraj, await HijriAnnouncements().saved(), now);
    }
    final khatma = KhatmaStore.read(prefs);
    final wird = khatma.widgetDays(8);
    khatma.dispose();
    changes['ramadan'] = enabled ? ramadanCandidates(
      days: days,
      calendar: await HijriAnnouncements().saved(),
      alerts: RamadanAlerts.read(prefs),
      now: now,
      iqamaDelays: iqamaDelays,
      pagesLeft: [for (final day in wird) (day['target']! as int) - (day['read']! as int)],
    ) : [];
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
        sound: _soundOf(row.payload),
        repeats: row.repeats, recurrence: recurrence));
    }
    final pending = await _plugin.pendingNotificationRequests();
    bool hasOldScope(String scope) => catalog.scopes.containsKey(scope) || pending.any((r) => notificationScope(r.id) == scope);
    // If an optional extra day could not be fetched, do not discard a
    // previously valid future Friday event simply because it was outside
    // the partial response. Disabled events are always cleared.
    for (final entry in friday.entries) {
      final on = switch (entry.key) {'firstAdhan' => firstEnabled, 'fridayEvening' => eveningEnabled, _ => lastEnabled};
      if (!on || completeCalendar || entry.value.isNotEmpty || !hasOldScope(entry.key)) {
        changes[entry.key] = entry.key == 'firstAdhan' ? entry.value : [for (final c in entry.value) _lasting(c, 'weekly')];
      }
    }
    final kahf = unified == null ? prefs.getInt('friday_kahf_minutes') : enabled ? 540 : null;
    changes['kahf'] = kahf == null ? [] : [_kahf(kahf)];
    final morning = unified ?? prefs.getBool('azkar_reminder_morning') ?? false;
    final evening = unified ?? prefs.getBool('azkar_reminder_evening') ?? false;
    final completed = (prefs.getStringList('azkar_completed_v1') ?? []).toSet();
    final dhikrDelay = unified != null ? 60 : (prefs.getInt('azkar_reminder_delay') ?? 10).clamp(0, 120).toInt();
    final dhikr = buildDhikrCandidates(days: days, fajrIqama: _waitOf(days, PrayerName.fajr, iqamaDelays),
      asrIqama: _waitOf(days, PrayerName.asr, iqamaDelays),
      delayMinutes: dhikrDelay,
      morning: morning, evening: evening, completed: completed,
      now: now, stableCalendarIds: true);
    // One request that repeats keeps coming however long the app stays closed.
    // Only a day whose adhkar are done before their time needs dated ones.
    bool skipsToday(bool isMorning) => days.isNotEmpty &&
        days.first.date == DateTime(now.year, now.month, now.day) &&
        completed.contains('${_dateKey(now)}|${isMorning ? 'الصباح' : 'المساء'}') &&
        dhikrReminderTime(days.first, morning: isMorning,
          iqama: _waitOf(days, PrayerName.fajr, iqamaDelays),
          delayMinutes: dhikrDelay).isAfter(now);
    for (final entry in dhikr.entries) {
      final on = entry.key == 'dhikrMorning' ? morning : evening;
      if (!on || completeCalendar || !hasOldScope(entry.key)) {
        final isMorning = entry.key == 'dhikrMorning';
        changes[entry.key] = entry.value.isEmpty || skipsToday(isMorning) ? entry.value : [
          _lasting(entry.value.first, 'daily', id: isMorning ? 44000 : 44001,
            payload: 'open_azkar_${isMorning ? 'morning' : 'evening'}|daily'),
        ];
      }
    }
    // Migrate previously recurring fixed-hour nawafil to calculated times;
    // retain pending one-shot reminders and persist their exact dates.
    for (final index in [0, 1]) {
      final scope = 'nafila$index';
      final rows = native.where((r) => r.identifier == (43000 + index).toString()).toList();
      final oldDaily = rows.any((r) => r.repeats) && !catalog.scopes.containsKey(scope);
      if (unified == false) { changes[scope] = []; continue; }
      final daily = unified == true || prefs.containsKey('nafila_daily_bank_$index') || oldDaily;
      if (daily) {
        final requests = buildNafilaCandidates(index: index, days: calendarDays, now: now, stableCalendarIds: true,
          verse: prefs.getBool(qiyamVerseKey) ?? false);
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
    if (unified != null) {
      changes['reading'] = enabled
          ? buildReadingCandidates(days: days, now: now,
              asrIqama: _waitOf(days, PrayerName.asr, iqamaDelays))
          : [];
      changes['nafila2'] = [];
      final bedtime = _nextFixed(21 * 60 + 30);
      final sleepMessage = devotionalMessage(Devotion.sleep, bedtime);
      changes['bedtime'] = enabled ? [NotificationCandidate(id: 45200,
        time: bedtime, family: NotificationFamily.dhikr,
        title: sleepMessage.title, body: sleepMessage.body, repeats: true,
        recurrence: 'daily', payload: 'open_azkar_sleep')] : [];
      for (var slot = 1; slot <= 5; slot++) {
        final scope = 'salawat${45200 + slot}';
        if (!enabled) { changes[scope] = []; continue; }
        final weekday = slot == 1 ? DateTime.thursday : DateTime.friday;
        for (final day in days.where((d) => d.date.weekday == weekday)) {
          final time = switch (slot) {
            1 || 3 => tz.TZDateTime(tz.local, day.date.year, day.date.month, day.date.day, slot == 1 ? 22 : 10),
            2 => day.timeFor(PrayerName.fajr).add(day.iqamaWait(PrayerName.fajr, iqamaDelays)).add(const Duration(minutes: 30)),
            4 => day.timeFor(PrayerName.dhuhr).add(day.iqamaWait(PrayerName.dhuhr, iqamaDelays)).add(const Duration(hours: 1)),
            _ => day.timeFor(PrayerName.maghrib).subtract(const Duration(minutes: 30)),
          };
          if (!time.isAfter(now)) continue;
          final message = devotionalMessage(Devotion.salawat, day.date, fridaySlot: slot);
          changes[scope] = [NotificationCandidate(id: 45200 + slot, time: time,
            family: NotificationFamily.friday, title: message.title,
            body: message.body, repeats: true, recurrence: 'weekly')];
          break;
        }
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

  Future<void> cancelPrayerNotifications() => _serialize(() async {
    final prefs = await SharedPreferences.getInstance();
    await _disableScopes({'prayer', 'firstAdhan',
      if (prefs.containsKey('unified_notifications_v255')) ...{
        'fridayEvening','fridayLast','kahf','dhikrMorning','dhikrEvening','bedtime',
        'nafila0','nafila1','nafila2','renewal','reading','ramadan',for(var i=45201;i<=45205;i++) 'salawat$i',
      },
    });
  });

  Future<DateTime> scheduleTestNotification() => _serialize(() async {
    await initialize();
    if (!await notificationsAreEnabled()) {
      throw StateError('الإشعارات محجوبة من إعدادات ${Platform.isAndroid ? 'الجهاز' : 'iPhone'}.');
    }
    const testId = _notificationIdBase + _notificationCount;
    final pending = await _plugin.pendingNotificationRequests();
    if (!pending.any((item) => item.id == testId) && pending.length >= 64) {
      throw StateError('لا توجد مساحة لتنبيه تجريبي إضافي');
    }
    final scheduledAt =
        tz.TZDateTime.now(tz.local).add(const Duration(seconds: 10));
    final voice = (await readAdhanVoices()).others;
    const body = 'التنبيهات مفعّلة وستصلك عند الأذان والإقامة.';
    final details = NotificationDetails(
      android: _androidDetails(voice.sound(fajr: false), voice.payload(fajr: false), body),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        presentBanner: true,
        presentList: true,
        threadIdentifier: 'prayer-times',
        sound: voice.sound(fajr: false),
      ),
    );
    await _plugin.zonedSchedule(
      id: testId,
      title: 'تنبيه تجريبي لمواقيت الصلاة',
      body: body,
      scheduledDate: scheduledAt,
      notificationDetails: details,
      payload: voice.payload(fajr: false),
      androidScheduleMode: await _androidMode(),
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
