import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/saudi_cities.dart';
import '../core/services/prayer_notifications_service.dart';
import '../core/services/prayer_times_service.dart';

class PrayerTimesProvider extends ChangeNotifier {
  PrayerTimesProvider({
    PrayerTimesService? prayerTimesService,
    PrayerNotificationsService? notificationsService,
    @visibleForTesting DateTime Function()? clock,
  })  : _prayerTimesService = prayerTimesService ?? PrayerTimesService(),
        _notificationsService =
            notificationsService ?? prayerNotificationsService,
        _clock = clock ?? DateTime.now;

  static const _alertsKey = 'prayer_alerts_enabled';
  static const _latitudeKey = 'prayer_latitude';
  static const _longitudeKey = 'prayer_longitude';
  static const _locationLabelKey = 'prayer_location_label';
  static const _manualLocationKey = 'prayer_location_manual';
  static const _cacheKey = 'prayer_times_cache_v1';
  /// Times saved before this used the Saudi calculation in every country.
  static const _cacheMethod = 'local';
  /// Saved times are used within this distance: the difference is under a minute.
  static const _cacheRangeMeters = 15000.0;
  static const _minimumSavedDays = 25;
  static const noLocationMessage = 'اختر مدينتك أو اسمح بالموقع لعرض المواقيت.';
  static const _iqamaDelayKeyPrefix = 'prayer_iqama_delay_minutes_';
  static const _preAdhanReminderKey = 'prayer_pre_adhan_reminder_minutes';
  static const _widgetChannel = MethodChannel('com.faresaltaifi.muath_alsuraihi/prayer_widget');

  final PrayerTimesService _prayerTimesService;
  final PrayerNotificationsService _notificationsService;
  final DateTime Function() _clock;
  /// Downloaded days by date. The app, notifications and widget all read these.
  Map<DateTime, PrayerDay> _days = const {};
  double? _cachedLatitude, _cachedLongitude;
  bool _savedWithOldMethod = false;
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
  final Map<PrayerName, int> _iqamaDelayMinutes = {
    for (final prayer in PrayerName.values)
      prayer: prayer.defaultIqamaDelay.inMinutes,
  };

  /// Looked up by date, so an earlier day can never be shown as today.
  PrayerDay? get today => _dayAt(0);
  PrayerDay? get tomorrow => _dayAt(1);
  PrayerDay? get yesterday => _dayAt(-1);
  bool get hasLocation => _latitude != null && _longitude != null;
  bool get usesManualCity => _manualLocation;
  bool get isLoaded => _isLoaded;
  bool get isRefreshing => _isRefreshing;
  bool get alertsEnabled => _alertsEnabled;
  String get locationLabel => _locationLabel ?? (hasLocation ? 'موقعك الحالي' : 'لم تُحدَّد المدينة');
  String? get error => _error;
  DateTime? get testNotificationScheduledAt => _testNotificationScheduledAt;
  int get preAdhanReminderMinutes => _preAdhanReminderMinutes;
  int get scheduledDaysCount => 6; // maximum candidate horizon, not guaranteed coverage

  int iqamaDelayMinutesFor(PrayerName prayer) =>
      _iqamaDelayMinutes[prayer] ?? prayer.defaultIqamaDelay.inMinutes;

  Duration iqamaDelayFor(PrayerName prayer) =>
      Duration(minutes: iqamaDelayMinutesFor(prayer));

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
    await _restoreSavedTimes(preferences);
    _preAdhanReminderMinutes =
        preferences.getInt(_preAdhanReminderKey) ?? _preAdhanReminderMinutes;
    for (final prayer in PrayerName.values) {
      _iqamaDelayMinutes[prayer] = preferences.getInt(
            '$_iqamaDelayKeyPrefix${prayer.name}',
          ) ??
          prayer.defaultIqamaDelay.inMinutes;
    }
    _isLoaded = true;
    notifyListeners();
  }

  DateTime _dateAt(int offset) {
    final now = _clock();
    return DateTime(now.year, now.month, now.day + offset);
  }

  PrayerDay? _dayAt(int offset) => _savedTimesApply ? _days[_dateAt(offset)] : null;

  double get _distanceFromSaved =>
      !hasLocation || _cachedLatitude == null || _cachedLongitude == null
          ? double.infinity
          : Geolocator.distanceBetween(_latitude!, _longitude!, _cachedLatitude!, _cachedLongitude!);

  bool get _savedTimesApply => _distanceFromSaved <= _cacheRangeMeters;

  bool _hasSavedDays(int count) {
    for (var offset = 0; offset < count; offset++) {
      if (_dayAt(offset) == null) return false;
    }
    return true;
  }

  Future<void> _restoreSavedTimes(SharedPreferences preferences) async {
    final value = preferences.getString(_cacheKey);
    if (value == null) return;
    try {
      final json = jsonDecode(value) as Map<String, dynamic>;
      final days = [
        for (final day in json['days'] as List)
          PrayerDay.fromJson(day as Map<String, dynamic>),
      ];
      _cachedLatitude = (json['latitude'] as num).toDouble();
      _cachedLongitude = (json['longitude'] as num).toDouble();
      _days = {for (final day in days) day.date: day};
      _savedWithOldMethod = json['method'] != _cacheMethod;
    } catch (_) {
      await preferences.remove(_cacheKey);
    }
  }

  /// Downloads this month and the next one for [latitude] and [longitude].
  Future<void> _downloadTimes(double latitude, double longitude) async {
    final yesterday = _dateAt(-1);
    final keepSaved = _savedTimesApply;
    final downloaded = <PrayerDay>[];
    for (final offset in [0, 1]) {
      final month = DateTime(_clock().year, _clock().month + offset);
      try {
        downloaded.addAll(await _prayerTimesService.fetchMonth(
          year: month.year, month: month.month,
          latitude: latitude, longitude: longitude,
        ));
      } catch (_) {
        // This month is still useful when only the next one is unavailable.
        if (offset == 0) rethrow;
      }
    }
    // The listener changed the city while this request was in flight.
    if (_latitude != latitude || _longitude != longitude) return;
    _days = {
      if (keepSaved)
        for (final entry in _days.entries)
          if (!entry.key.isBefore(yesterday)) entry.key: entry.value,
      for (final day in downloaded)
        if (!day.date.isBefore(yesterday)) day.date: day,
    };
    _cachedLatitude = latitude;
    _cachedLongitude = longitude;
    _savedWithOldMethod = false;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_cacheKey, jsonEncode({
      'latitude': latitude,
      'longitude': longitude,
      'method': _cacheMethod,
      'days': [for (final day in _days.values) day.toJson()],
    }));
  }

  /// Shows the saved times at once and downloads only when they run low.
  /// [force] is the listener's own refresh request.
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
      await _updatePrayerWidget();
      if (force || _savedWithOldMethod || !_hasSavedDays(_minimumSavedDays) || _distanceFromSaved > 2000) {
        try {
          await _downloadTimes(_latitude!, _longitude!);
        } catch (_) {
          if (today == null) {
            _error = 'تعذر تحديث المواقيت الآن. تحقق من اتصال الإنترنت.';
          } else if (force) {
            _error = 'تعذر التحديث الآن. تُعرض مواقيت اليوم المحفوظة على جهازك.';
          }
        }
        await _updatePrayerWidget();
      }
      if (today != null) {
        try {
          await _scheduleUpcomingAlerts();
        } catch (_) {
          _error ??= 'تعذر تحديث التنبيهات الآن. حاول مرة أخرى.';
        }
      }
    } finally {
      _isRefreshing = false;
      notifyListeners();
    }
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
      final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 15)));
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

  /// Saves mosque-specific iqama offsets in minutes. The approximate values
  /// remain the default for listeners who never change this setting.
  Future<void> setIqamaDelays(Map<PrayerName, int> delays) async {
    for (final prayer in PrayerName.values) {
      final minutes = (delays[prayer] ?? prayer.defaultIqamaDelay.inMinutes)
          .clamp(0, 120)
          .toInt();
      _iqamaDelayMinutes[prayer] = minutes;
    }
    notifyListeners();

    final preferences = await SharedPreferences.getInstance();
    for (final prayer in PrayerName.values) {
      await preferences.setInt(
        '$_iqamaDelayKeyPrefix${prayer.name}',
        iqamaDelayMinutesFor(prayer),
      );
    }
    await _updatePrayerWidget();
    if (_alertsEnabled) { _rescheduleAlertsInBackground(); } else { unawaited(rescheduleDhikrReminders()); }
  }

  Future<void> _updatePrayerWidget() async {
    if (!Platform.isIOS && !Platform.isAndroid) return;
    // A week keeps the widget correct without opening the app. An empty list
    // clears times that belong to another city.
    final days = [for (var offset = 0; offset < 7; offset++) _dayAt(offset)].nonNulls;
    final prayers = <Map<String, Object>>[];
    for (final day in days) {
      for (final prayer in PrayerName.values) {
        final adhan = day.timeFor(prayer);
        prayers.add({
          'name': prayer.arabicName,
          'adhan': adhan.millisecondsSinceEpoch / 1000,
          'iqama': adhan.add(iqamaDelayFor(prayer)).millisecondsSinceEpoch / 1000,
        });
      }
    }
    try {
      await _widgetChannel.invokeMethod<void>('savePrayerSnapshot', {'prayers': prayers});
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

  /// All calendar-dependent categories share a single fetch and allocation.
  /// Explicit cancellations are handled before attempting to fetch new times.
  Future<void> refreshNotifications() => _scheduleUpcomingAlerts();

  Future<void> _performScheduleUpcomingAlerts() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('unified_notifications_v255') == false) {
      await _notificationsService.cancelPrayerNotifications();
      return;
    }
    if (!_alertsEnabled && !await _notificationsService.notificationsAreEnabled()) return;
    final morning = prefs.getBool('azkar_reminder_morning') ?? false;
    final evening = prefs.getBool('azkar_reminder_evening') ?? false;
    final today = _dateAt(0);
    // Notifications wait until the listener has chosen where they are.
    if (!hasLocation) return;
    final latitude = _latitude, longitude = _longitude;
    if (!_hasSavedDays(8)) {
      try {
        await _downloadTimes(latitude!, longitude!);
      } catch (_) { /* Continue with the days already saved. */ }
    }
    final days = <PrayerDay>[];
    PrayerDay savedDay(DateTime date) {
      final day = _savedTimesApply ? _days[date] : null;
      if (day == null) throw StateError('المواقيت غير متاحة');
      return day;
    }
    // Yesterday is needed for the last third of the night before today's Fajr.
    // A failure here must not prevent today's valid prayer alerts.
    try {
      days.add(savedDay(_dateAt(-1)));
    } catch (_) { /* Optional preceding night. */ }
    var complete = true;
    final futureDays = <PrayerDay>[];
    for (var offset = 0; offset < 8; offset++) {
      final date = DateTime(today.year, today.month, today.day + offset);
      try {
        final day = savedDay(date);
        futureDays.add(day);
        days.add(day);
      } catch (_) {
        // Do not replace a known working core schedule with a partial one.
        if (_alertsEnabled && offset < (_preAdhanReminderMinutes > 0 ? 4 : 6)) rethrow;
        if (offset == 0 && (morning || evening)) rethrow;
        complete = false;
        break;
      }
    }
    // Never apply calculations for a location/date which changed in flight.
    if (_latitude != latitude || _longitude != longitude || _dateAt(0) != today) {
      throw StateError('تغير الموقع أو اليوم أثناء حساب المواقيت');
    }
    if (futureDays.isEmpty) throw StateError('المواقيت غير متاحة');
    await _notificationsService.reconcileCalendar(
      prayerDays: futureDays.take(scheduledDaysCount).toList(),
      calendarDays: days,
      completeCalendar: complete && futureDays.length == 8,
      alertsEnabled: _alertsEnabled,
      iqamaDelays: {for (final prayer in PrayerName.values) prayer: iqamaDelayFor(prayer)},
      preAdhanReminderMinutes: _preAdhanReminderMinutes,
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
