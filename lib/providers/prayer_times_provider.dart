import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/saudi_cities.dart';
import '../core/constants/adhan_content.dart';
import '../core/services/hijri_announcements.dart';
import '../core/services/prayer_notifications_service.dart';
import '../core/services/prayer_times_service.dart';
import '../core/services/umm_al_qura.dart';
import '../features/khatma/data/khatma_store.dart';
import '../features/ramadan/data/ramadan_alerts.dart' show ramadan;

class PrayerTimesProvider extends ChangeNotifier {
  PrayerTimesProvider({
    PrayerTimesService? prayerTimesService,
    PrayerNotificationsService? notificationsService,
    HijriAnnouncements? announcements,
    @visibleForTesting DateTime Function()? clock,
  })  : _prayerTimesService = prayerTimesService ?? const PrayerTimesService(),
        _notificationsService =
            notificationsService ?? prayerNotificationsService,
        _announcements = announcements ?? HijriAnnouncements(),
        _clock = clock ?? DateTime.now;

  static const _alertsKey = 'prayer_alerts_enabled';
  static const _prayerAlertKeyPrefix = 'prayer_alert_';
  static const _latitudeKey = 'prayer_latitude';
  static const _longitudeKey = 'prayer_longitude';
  static const _locationLabelKey = 'prayer_location_label';
  static const _manualLocationKey = 'prayer_location_manual';
  /// Times that used to be downloaded and kept here.
  static const _oldCacheKey = 'prayer_times_cache_v1';
  static const noLocationMessage = 'اختر مدينتك أو اسمح بالموقع لعرض المواقيت.';
  static const _iqamaDelayKeyPrefix = 'prayer_iqama_delay_minutes_';
  static const _iqamaChosenKey = 'prayer_iqama_chosen_v1';
  static const _preAdhanReminderKey = 'prayer_pre_adhan_reminder_minutes';
  static const _widgetChannel = MethodChannel('com.faresaltaifi.muath_alsuraihi/prayer_widget');

  final PrayerTimesService _prayerTimesService;
  final PrayerNotificationsService _notificationsService;
  final HijriAnnouncements _announcements;
  HijriCalendar _calendar = const HijriCalendar();
  HijriCalendar get hijriCalendar => _calendar;
  bool _disposed = false;
  final DateTime Function() _clock;
  /// Days already worked out for the present place, by date. The app, the
  /// notifications and the widget all read these.
  final Map<DateTime, PrayerDay> _days = {};
  bool _isLoaded = false;
  bool _isRefreshing = false;
  bool _alertsEnabled = false;
  String? _locationLabel;
  double? _latitude, _longitude;
  bool _manualLocation = false;
  String? _error;
  DateTime? _testNotificationScheduledAt;
  Future<void> _alertScheduleQueue = Future<void>.value();
  int _preAdhanReminderMinutes = 0;
  bool _qiyamVerse = false;
  AdhanVoices _adhanVoices = const AdhanVoices();
  final _prayerAlerts = <PrayerName, List<PrayerAlert>>{};
  /// Only what the listener set for their own mosque; the others follow the day.
  final Map<PrayerName, Duration> _chosenIqama = {};

  /// Looked up by date, so an earlier day can never be shown as today.
  PrayerDay? get today => _dayAt(0);
  PrayerDay? get tomorrow => _dayAt(1);
  PrayerDay? get yesterday => _dayAt(-1);
  DateTime get now => _clock();

  /// From maghrib on Thursday, when the night of Friday begins, to the adhan of
  /// maghrib on Friday. Six o'clock stands for it until a city is known.
  bool get isKahfTime {
    final now = _clock();
    final maghrib = today?.timeFor(PrayerName.maghrib) ?? DateTime(now.year, now.month, now.day, 18);
    return switch (now.weekday) {
      DateTime.thursday => !now.isBefore(maghrib),
      DateTime.friday => now.isBefore(maghrib),
      _ => false,
    };
  }
  bool get hasLocation => _latitude != null && _longitude != null;
  ({double latitude, double longitude})? get place => switch ((_latitude, _longitude)) {
        (final latitude?, final longitude?) => (latitude: latitude, longitude: longitude),
        _ => null,
      };
  bool get usesManualCity => _manualLocation;
  bool get isLoaded => _isLoaded;
  bool get isRefreshing => _isRefreshing;
  bool get alertsEnabled => _alertsEnabled;
  AdhanVoices get adhanVoices => _adhanVoices;
  String get locationLabel => _locationLabel ?? (hasLocation ? 'موقعك الحالي' : 'لم تُحدَّد المدينة');
  String? get error => _error;
  DateTime? get testNotificationScheduledAt => _testNotificationScheduledAt;
  int get preAdhanReminderMinutes => _preAdhanReminderMinutes;
  bool get qiyamVerse => _qiyamVerse;
  int get scheduledDaysCount => Platform.isAndroid ? 7 : 6; // maximum candidate horizon, not guaranteed coverage

  int iqamaDelayMinutesFor(PrayerName prayer) =>
      iqamaDelayFor(prayer).inMinutes;

  /// The wait on [day], or today.
  Duration iqamaDelayFor(PrayerName prayer, [PrayerDay? day]) =>
      (day ?? today)?.iqamaWait(prayer, _chosenIqama) ??
      _chosenIqama[prayer] ?? prayer.defaultIqamaDelay;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    if (!preferences.containsKey('has_seen_welcome') && !preferences.containsKey('friday_defaults_initialized')) {
      await preferences.setBool('friday_new_install_defaults', true);
    }
    if (Platform.isIOS && preferences.getBool('azkar_reminder_migrated_v2') != true) {
      try {
        final legacy = await _notificationsService.legacyDhikrReminders();
        if (legacy.isNotEmpty) {
          if (!preferences.containsKey('azkar_reminder_morning')) await preferences.setBool('azkar_reminder_morning', legacy.contains(44000));
          if (!preferences.containsKey('azkar_reminder_evening')) await preferences.setBool('azkar_reminder_evening', legacy.contains(44001));
          await preferences.setBool('azkar_reminder_ever_enabled', true);
        }
        await preferences.setBool('azkar_reminder_migrated_v2', true);
      } catch (_) { /* Retry migration after notification initialization. */ }
    }
    final oldChoice = preferences.getBool(_alertsKey);
    final legacyReminder = preferences.getBool('azkar_reminder_morning') == true ||
        preferences.getBool('azkar_reminder_evening') == true ||
        preferences.containsKey('friday_kahf_minutes') ||
        preferences.containsKey('friday_salawat_minutes') ||
        preferences.containsKey('nafila_daily_bank_0') || preferences.containsKey('nafila_daily_bank_1');
    final migrated = preferences.getBool('unified_notifications_v255') ?? oldChoice ?? legacyReminder;
    await preferences.setBool('unified_notifications_v255', migrated);
    if (oldChoice == null && migrated) await preferences.setBool(_alertsKey, true);
    _alertsEnabled = migrated;
    _latitude = preferences.getDouble(_latitudeKey);
    _longitude = preferences.getDouble(_longitudeKey);
    _locationLabel = preferences.getString(_locationLabelKey);
    _manualLocation = preferences.getBool(_manualLocationKey) ?? false;
    _calendar = await _announcements.saved();
    _days.clear();
    await preferences.remove(_oldCacheKey);
    _qiyamVerse = preferences.getBool(qiyamVerseKey) ?? false;
    _preAdhanReminderMinutes =
        preferences.getInt(_preAdhanReminderKey) ?? _preAdhanReminderMinutes;
    // Saving one prayer used to save all five. Those left at the usual wait were
    // not chosen, and would keep Ramadan from changing them.
    if (preferences.getBool(_iqamaChosenKey) != true) {
      for (final prayer in PrayerName.values) {
        final key = '$_iqamaDelayKeyPrefix${prayer.name}';
        if (preferences.getInt(key) == prayer.defaultIqamaDelay.inMinutes) await preferences.remove(key);
      }
      await preferences.setBool(_iqamaChosenKey, true);
    }
    _chosenIqama.clear();
    for (final prayer in PrayerName.values) {
      final minutes = preferences.getInt('$_iqamaDelayKeyPrefix${prayer.name}');
      if (minutes != null) _chosenIqama[prayer] = Duration(minutes: minutes);
    }
    _adhanVoices = AdhanVoices.read(preferences);
    _prayerAlerts.clear();
    for (final prayer in PrayerName.values) {
      final names = preferences.getStringList('$_prayerAlertKeyPrefix${prayer.name}') ?? const [];
      final week = [for (final name in names) PrayerAlert.values.asNameMap()[name]].nonNulls.toList();
      if (week.length == 7) _prayerAlerts[prayer] = week;
    }
    _isLoaded = true;
    KhatmaStore.onProgress = _khatmaMoved;
    notifyListeners();
  }

  /// In Ramadan the phone is told how much of the portion is left.
  void _khatmaMoved() {
    if (_alertsEnabled && _calendar.dateOf(_clock())?.month == ramadan) _rescheduleAlertsInBackground();
  }

  /// How [prayer] is announced on each day of the week, from Monday. Until the
  /// person chooses otherwise, every prayer has its adhan every day.
  List<PrayerAlert> weekOf(PrayerName prayer) => [
    for (var day = 0; day < 7; day++)
      switch (_prayerAlerts[prayer]?[day] ?? PrayerAlert.adhan) {
        // The phone's own tone, chosen as the voice of every adhan.
        PrayerAlert.adhan when _adhanVoices.of(prayer) == AdhanVoice.system => PrayerAlert.alert,
        final alert => alert,
      },
  ];

  PrayerAlert alertFor(PrayerName prayer, DateTime day) => weekOf(prayer)[day.weekday - 1];

  /// Announces [prayers] as in [week], from Monday.
  Future<void> chooseAlerts(Iterable<PrayerName> prayers, List<PrayerAlert> week) async {
    if (week.length != 7) throw ArgumentError('A week has seven days');
    final changed = {for (final prayer in prayers) prayer: List.of(week)};
    // An adhan needs a voice. The prayers left on the phone's tone keep it.
    final silent = {
      if (week.contains(PrayerAlert.adhan))
        for (final prayer in changed.keys)
          if (_adhanVoices.of(prayer) == AdhanVoice.system) prayer == PrayerName.fajr,
    };
    if (silent.contains(false)) {
      for (final prayer in PrayerName.values) {
        if (prayer != PrayerName.fajr) changed[prayer] ??= weekOf(prayer);
      }
    }
    _prayerAlerts.addAll(changed);
    final preferences = await SharedPreferences.getInstance();
    for (final MapEntry(key: prayer, value: week) in changed.entries) {
      await preferences.setStringList('$_prayerAlertKeyPrefix${prayer.name}', [for (final alert in week) alert.name]);
    }
    if (silent.isNotEmpty) {
      await _saveAdhanVoices(_adhanVoices.copyWith(
        fajr: silent.contains(true) ? const AdhanVoices().fajr : null,
        others: silent.contains(false) ? const AdhanVoices().others : null,
      ));
    }
    notifyListeners();
    if (_alertsEnabled) _rescheduleAlertsInBackground();
  }

  Future<void> setAdhanVoices(AdhanVoices voices) async {
    await _saveAdhanVoices(voices);
    notifyListeners();
    // A prayer that had the phone's own tone is planned as a plain alert.
    if (_alertsEnabled) _rescheduleAlertsInBackground();
  }

  Future<void> _saveAdhanVoices(AdhanVoices voices) async {
    await _notificationsService.setAdhanVoices(voices);
    _adhanVoices = voices;
  }

  DateTime _dateAt(int offset) {
    final now = _clock();
    return DateTime(now.year, now.month, now.day + offset);
  }

  PrayerDay? _dayAt(int offset) => hasLocation
      ? _days.putIfAbsent(_dateAt(offset), () => _prayerTimesService.dayFor(
          _dateAt(offset), latitude: _latitude!, longitude: _longitude!,
          city: _locationLabel, calendar: _calendar))
      : null;

  /// Brings the widget and the notifications up to the present day and place.
  /// [force] is the listener's own request, which also looks for a new place.
  Future<void> refreshPrayerTimes({bool force = false}) async {
    _error = null;
    if (!hasLocation) {
      if (_isLoaded) _error = noLocationMessage;
      notifyListeners();
      return;
    }
    _isRefreshing = true;
    notifyListeners();
    try {
      if (force) await refreshAuthorizedLocation();
      await _updatePrayerWidget();
      try {
        await _scheduleUpcomingAlerts();
      } catch (_) {
        _error ??= 'تعذر تحديث التنبيهات الآن. حاول مرة أخرى.';
      }
    } finally {
      _isRefreshing = false;
      notifyListeners();
    }
    unawaited(_followAnnouncements());
  }

  /// Corrects the Hijri date, and the wait for Isha in Ramadan, once a month is
  /// announced on another day than the printed calendar has it.
  Future<void> _followAnnouncements() async {
    try {
      final corrected = await _announcements.refresh(_calendar, _clock());
      if (corrected == null || _disposed) return;
      _calendar = corrected;
      _days.clear();
      notifyListeners();
      await _updatePrayerWidget();
      await _scheduleUpcomingAlerts();
    } catch (_) { /* The next opening of the app tries again. */ }
  }

  @override
  void dispose() {
    _disposed = true;
    if (KhatmaStore.onProgress == _khatmaMoved) KhatmaStore.onProgress = null;
    super.dispose();
  }

  /// Uses a city the listener picked, without any location permission.
  Future<void> useCity(PrayerCity city) async {
    await _saveLocation(city.latitude, city.longitude, city.name, manual: true);
    await refreshPrayerTimes();
  }

  Future<void> _saveLocation(double latitude, double longitude, String label, {required bool manual}) async {
    _latitude = latitude;
    _longitude = longitude;
    _locationLabel = label;
    _manualLocation = manual;
    _days.clear();
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setDouble(_latitudeKey, latitude);
    await preferences.setDouble(_longitudeKey, longitude);
    await preferences.setString(_locationLabelKey, label);
    await preferences.setBool(_manualLocationKey, manual);
  }

  Future<void> useCurrentLocation() async {
    _isRefreshing = true;
    _error = null;
    notifyListeners();
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw StateError('خدمة الموقع غير مفعلة على الجهاز.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw StateError('لم يتم السماح بالوصول إلى الموقع.');
      }
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.medium,
                timeLimit: Duration(seconds: 15)));
      } catch (_) {
        // Indoors a new fix can fail. The last one is near enough for the times.
        position = await Geolocator.getLastKnownPosition();
        if (position == null) rethrow;
      }
      await _saveLocation(position.latitude, position.longitude,
          await _cityNameFor(position) ?? 'موقعك الحالي', manual: false);
      await refreshPrayerTimes();
    } on TimeoutException {
      _error = 'تعذر تحديد موقعك الآن. حاول مرة أخرى.';
    } on StateError catch (error) {
      _error = error.message;
    } catch (_) {
      _error = 'تعذر تحديد موقعك الآن. حاول مرة أخرى.';
    } finally {
      _isRefreshing = false;
      notifyListeners();
    }
  }

  /// Refresh only an already-authorized location; never prompt on resume.
  Future<void> refreshAuthorizedLocation() async {
    // A city the listener picked stays until they change it themselves.
    if (_manualLocation) return;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      final permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always && permission != LocationPermission.whileInUse) return;
      // Allowed in the settings of the phone: the first place is looked for with
      // the patience of the button, for there are no times without it.
      if (!hasLocation) return await useCurrentLocation();
      final position = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 5)));
      if (!position.accuracy.isFinite || position.accuracy < 0 || position.accuracy > 10000) return;
      if (hasLocation && Geolocator.distanceBetween(_latitude!, _longitude!, position.latitude, position.longitude) < 1000) return;
      final label = await _cityNameFor(position) ?? 'موقعك الحالي';
      if (_manualLocation) return;
      await _saveLocation(position.latitude, position.longitude, label, manual: false);
    } catch (_) { /* Retain the saved location if the update fails. */ }
  }

  Future<void> setAlertsEnabled(bool enabled, {bool requestLocation = true, bool permissionGranted = false}) async {
    _error = null;
    if (!enabled) {
      _alertsEnabled = false;
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_alertsKey, false);
      await preferences.setBool('unified_notifications_v255', false);
      await _notificationsService.cancelPrayerNotifications();
      notifyListeners();
      // Freeing prayer slots must not disable independent reminders.
      try { await _scheduleUpcomingAlerts(); } catch (_) { /* Retry on resume. */ }
      return;
    }

    // Turning on prayer alerts is the clear user action that asks to use GPS.
    // If location is declined, the saved city stays in use. Without any city
    // the listener is asked to choose one instead of assuming it.
    final granted = permissionGranted || await _notificationsService.notificationsAreEnabled() || await _notificationsService.requestPermission();
    if (!granted) {
      _error = 'يلزم السماح بالإشعارات لتفعيل تنبيهات الصلاة.';
      notifyListeners();
      return;
    }
    _alertsEnabled = true;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_alertsKey, true);
    await preferences.setBool('unified_notifications_v255', true);
    if (requestLocation && !_manualLocation) await useCurrentLocation();
    if (today == null) {
      await refreshPrayerTimes();
    } else {
      await _scheduleUpcomingAlerts();
    }
    notifyListeners();
  }

  /// Whether the alerts were ever turned on or off by the person.
  Future<bool> alertsWereChosen() async =>
      (await SharedPreferences.getInstance()).containsKey(_alertsKey);

  /// Applies the initial permission choice without overriding a saved choice.
  Future<void> enableAlertsIfNotConfigured() async {
    final preferences = await SharedPreferences.getInstance();
    if (preferences.containsKey(_alertsKey)) return;
    _alertsEnabled = true;
    await preferences.setBool(_alertsKey, true);
    await preferences.setBool('unified_notifications_v255', true);
    notifyListeners();
    try {
      if (today == null) {
        await refreshPrayerTimes();
      } else {
        await _scheduleUpcomingAlerts();
      }
    } catch (_) {
      _error = 'تعذر تحديث التنبيهات الآن. حاول مرة أخرى.';
      notifyListeners();
    }
  }

  /// Saves mosque-specific iqama offsets in minutes. Only a wait that differs
  /// from the one shown is the listener's choice; the others follow the day.
  Future<void> setIqamaDelays(Map<PrayerName, int> delays) async {
    final changed = <PrayerName, int>{
      for (final MapEntry(key: prayer, value: minutes) in delays.entries)
        if (minutes.clamp(0, 120) != iqamaDelayMinutesFor(prayer)) prayer: minutes.clamp(0, 120),
    };
    for (final MapEntry(key: prayer, value: minutes) in changed.entries) {
      _chosenIqama[prayer] = Duration(minutes: minutes);
    }
    notifyListeners();

    final preferences = await SharedPreferences.getInstance();
    for (final MapEntry(key: prayer, value: minutes) in changed.entries) {
      await preferences.setInt('$_iqamaDelayKeyPrefix${prayer.name}', minutes);
    }
    await _updatePrayerWidget();
    if (_alertsEnabled) { _rescheduleAlertsInBackground(); } else { unawaited(rescheduleDhikrReminders()); }
  }

  /// The prayers and the sunrise, which ends the time of fajr. Without an adhan
  /// or an iqama of its own, the sunrise carries one time for both.
  @visibleForTesting
  static List<Map<String, Object>> widgetTimes(Iterable<PrayerDay> days, Duration Function(PrayerName, PrayerDay) iqamaDelay) {
    Map<String, Object> row(String name, DateTime at, Duration wait) => {
      'name': name,
      'adhan': at.millisecondsSinceEpoch / 1000,
      'iqama': at.add(wait).millisecondsSinceEpoch / 1000,
    };
    return [
      for (final day in days)
        for (final prayer in PrayerName.values) ...[
          row(prayer.arabicName, day.timeFor(prayer), iqamaDelay(prayer, day)),
          if (prayer == PrayerName.fajr && day.sunrise != null) row('الشروق', day.sunrise!, Duration.zero),
        ],
    ];
  }

  /// The day and the month of the Hijri calendar on the coming days, so that the
  /// widget of the date follows an announced month as the app does.
  @visibleForTesting
  static Map<String, List<int>> widgetDates(HijriCalendar calendar, DateTime from) {
    String two(int value) => '$value'.padLeft(2, '0');
    final dates = <String, List<int>>{};
    for (var offset = 0; offset < 60; offset++) {
      final day = DateTime(from.year, from.month, from.day + offset);
      final hijri = calendar.dateOf(day);
      if (hijri != null) dates['${day.year}-${two(day.month)}-${two(day.day)}'] = [hijri.day, hijri.month];
    }
    return dates;
  }

  Future<void> _updatePrayerWidget() async {
    if (!Platform.isIOS && !Platform.isAndroid) return;
    // A week keeps the widget correct without opening the app. An empty list
    // clears times that belong to another city.
    final days = [for (var offset = 0; offset < 7; offset++) _dayAt(offset)].nonNulls;
    try {
      await _widgetChannel.invokeMethod<void>('savePrayerSnapshot', {
        'prayers': widgetTimes(days, iqamaDelayFor),
        'dates': widgetDates(_calendar, _dateAt(0)),
      });
    } on PlatformException catch (_) {
      // The app remains usable if the widget extension is not installed.
    } on MissingPluginException catch (_) {}
  }

  Future<void> setPreAdhanReminderMinutes(int minutes) async {
    _preAdhanReminderMinutes = minutes.clamp(0, 15).toInt();
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt(_preAdhanReminderKey, _preAdhanReminderMinutes);
    if (_alertsEnabled) _rescheduleAlertsInBackground();
  }

  Future<void> setQiyamVerse(bool enabled) async {
    _qiyamVerse = enabled;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(qiyamVerseKey, enabled);
    if (_alertsEnabled) _rescheduleAlertsInBackground();
  }

  void _rescheduleAlertsInBackground() {
    unawaited(_rescheduleAlertsSafely());
  }

  Future<void> _rescheduleAlertsSafely() async {
    try {
      await _scheduleUpcomingAlerts();
    } catch (_) {
      _error = 'تعذر تحديث التنبيهات الآن. حاول مرة أخرى.';
      notifyListeners();
    }
  }

  Future<void> sendTestNotification() async {
    if (!_alertsEnabled) {
      _error = 'فعّل تنبيهات الأذان والإقامة أولًا.';
      notifyListeners();
      return;
    }
    try {
      _error = null;
      _testNotificationScheduledAt =
          await _notificationsService.scheduleTestNotification();
    } catch (_) {
      _testNotificationScheduledAt = null;
      _error =
          'تعذّر إرسال التنبيه التجريبي. تحقّق من أذونات الإشعارات في إعدادات ${Platform.isAndroid ? 'الجهاز' : 'iPhone'}.';
    }
    notifyListeners();
  }

  Future<void> openNotificationSettings() async {
    await _notificationsService.openNotificationSettings();
  }

  Future<void> _scheduleUpcomingAlerts() {
    final result = _alertScheduleQueue.then((_) => _performScheduleUpcomingAlerts());
    _alertScheduleQueue = result.catchError((Object _) {});
    return result;
  }

  /// All calendar-dependent categories share a single allocation.
  Future<void> refreshNotifications() => _scheduleUpcomingAlerts();

  Future<void> _performScheduleUpcomingAlerts() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('unified_notifications_v255') == false) {
      await _notificationsService.cancelPrayerNotifications();
      return;
    }
    if (!_alertsEnabled && !await _notificationsService.notificationsAreEnabled()) return;
    // Notifications wait until the listener has chosen where they are.
    if (!hasLocation) return;
    // Yesterday is needed for the last third of the night before today's Fajr.
    final days = [for (var offset = -1; offset < 8; offset++) _dayAt(offset)!];
    await _notificationsService.reconcileCalendar(
      prayerDays: days.skip(1).take(scheduledDaysCount).toList(),
      calendarDays: days,
      completeCalendar: true,
      alertsEnabled: _alertsEnabled,
      iqamaDelays: Map.of(_chosenIqama),
      preAdhanReminderMinutes: _preAdhanReminderMinutes,
      alertFor: alertFor,
    );
  }

  Future<void> rescheduleDhikrReminders() async {
    await _notificationsService.cancelDisabledDhikr();
    await _scheduleUpcomingAlerts();
  }

  Future<void> enableDailyNafila(int index) async {
    if (index != 0 && index != 1) throw ArgumentError('Invalid nafila');
    final prefs = await SharedPreferences.getInstance();
    // This is the user's persistent choice, not evidence of pending requests.
    await prefs.setInt('nafila_daily_bank_$index', 0);
    await _scheduleUpcomingAlerts();
  }

  PrayerName? get nextPrayer {
    final day = today;
    if (day == null) return null;
    final now = _clock();
    for (final prayer in PrayerName.values) {
      if (day.timeFor(prayer).isAfter(now)) return prayer;
    }
    return tomorrow == null ? null : PrayerName.fajr;
  }

  DateTime? get nextPrayerAt {
    final now = _clock();
    final day = today;
    if (day == null) return null;
    for (final prayer in PrayerName.values) {
      final time = day.timeFor(prayer);
      if (time.isAfter(now)) return time;
    }
    return tomorrow?.timeFor(PrayerName.fajr);
  }

  /// The sunrise, from the iqama of fajr until it comes: it ends the time of
  /// the prayer, so it is awaited before dhuhr. Null at every other time.
  DateTime? get awaitedSunrise {
    final sunrise = today?.sunrise;
    if (sunrise == null || currentIqamaPrayer != null ||
        nextPrayer != PrayerName.dhuhr || !_clock().isBefore(sunrise)) {
      return null;
    }
    return sunrise;
  }

  Duration? get timeUntilNextPrayer {
    final prayer = nextPrayer;
    if (prayer == null || today == null) return null;
    final todayHasUpcomingPrayer = PrayerName.values
        .any((item) => today!.timeFor(item).isAfter(_clock()));
    final day = todayHasUpcomingPrayer ? today : tomorrow;
    return day?.timeFor(prayer).difference(_clock());
  }

  PrayerName? get currentIqamaPrayer {
    final day = today;
    if (day == null) return null;
    final now = _clock();
    for (final prayer in PrayerName.values) {
      final adhan = day.timeFor(prayer);
      final iqama = adhan.add(iqamaDelayFor(prayer));
      if (!now.isBefore(adhan) && now.isBefore(iqama)) return prayer;
    }
    return null;
  }

  Duration? get timeUntilIqama {
    final prayer = currentIqamaPrayer;
    if (prayer == null || today == null) return null;
    return today!
        .timeFor(prayer)
        .add(iqamaDelayFor(prayer))
        .difference(_clock());
  }

  Future<String?> _cityNameFor(Position position) async {
    try {
      await geocoding.setLocaleIdentifier('ar_SA');
      final places = await geocoding.placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (places.isEmpty) return null;
      final place = places.first;
      for (final candidate in [
        place.locality,
        place.subAdministrativeArea,
        place.administrativeArea,
      ]) {
        final city = candidate?.trim() ?? '';
        if (city.isNotEmpty) return city;
      }
    } catch (_) {
      // A city label improves the experience, but must not block prayer times.
    }
    return null;
  }
}
