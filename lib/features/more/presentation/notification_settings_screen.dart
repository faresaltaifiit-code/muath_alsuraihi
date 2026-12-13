import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import '../../../core/services/prayer_notifications_service.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../prayer_times/presentation/prayer_times_screen.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  final Map<bool, int> _times = {};
  final Map<bool, bool> _azkar = {true: false, false: false};
  int _delay = 10;
  bool _firstEnabled = true, _lastHourEnabled = true;
  int _firstMinutes = 60;
  Set<int>? _pendingFriday;
  bool _firstPreAlert = false;
  Map<bool, bool>? _pendingAzkar;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    Set<int>? pending;
    var preAlert = false;
    Map<bool, bool>? azkar;
    try {
      pending = await prayerNotificationsService.pendingFridayReminders();
      preAlert = await prayerNotificationsService.hasFirstAdhanPreAlert();
      azkar = {for (final morning in [true, false]) morning: await prayerNotificationsService.pendingDhikrReminder(morning)};
    } catch (_) { /* Keep saved settings visible if the plugin is unavailable. */ }
    if (!mounted) return;
    setState(() { _pendingAzkar = azkar; _pendingFriday = pending; _firstPreAlert = preAlert; for (final kahf in [true, false]) { final value = prefs.getInt(kahf ? 'friday_kahf_minutes' : 'friday_salawat_minutes'); if (value == null) { _times.remove(kahf); } else { _times[kahf] = value; } _azkar[kahf] = prefs.getBool(kahf ? 'azkar_reminder_morning' : 'azkar_reminder_evening') ?? false; } _delay = prefs.getInt('azkar_reminder_delay') ?? 10; _firstEnabled = prefs.getBool('friday_first_enabled') ?? true; _lastHourEnabled = prefs.getBool('friday_last_hour_enabled') ?? true; _firstMinutes = prefs.getInt('friday_first_adhan_minutes') ?? 60; });
  }
  Future<void> _setAzkar(bool morning, bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    final key = morning ? 'azkar_reminder_morning' : 'azkar_reminder_evening';
    try {
      if (enabled && !await prayerNotificationsService.requestPermission()) throw StateError('الإشعارات غير مفعّلة');
      if (!mounted) return;
      final prayers = context.read<PrayerTimesProvider>();
      await prefs.setBool(key, enabled);
      await prefs.setBool('azkar_reminder_ever_enabled', true);
      await prayers.rescheduleDhikrReminders();
      await _load();
    } catch (_) {
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تحديث الجدولة الآن؛ راجع الإذن والمواقيت')));
    }
  }
  Future<void> _change(bool kahf, bool enabled) async {
    try {
      if (!enabled) { await prayerNotificationsService.setFridayReminder(kahf: kahf); }
      else if (!kahf) {
        if (!await prayerNotificationsService.requestPermission()) throw StateError('يلزم السماح بالإشعارات');
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('friday_salawat_minutes', 0);
        await prefs.setBool('friday_evening_enabled', true);
        if (!mounted) return;
      }
      else {
        final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 9, minute: 0));
        if (time == null || !mounted) return;
        if (!await prayerNotificationsService.requestPermission()) throw StateError('يلزم السماح بالإشعارات');
        await prayerNotificationsService.setFridayReminder(kahf: kahf, hour: time.hour, minute: time.minute);
      }
      if (mounted) await context.read<PrayerTimesProvider>().refreshNotifications();
      await _load();
    } catch (_) { await _load(); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر ضبط التذكير؛ تحقق من إذن الإشعارات والمواقيت'))); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('الإشعارات والتذكيرات')), body: ListView(padding: const EdgeInsets.all(20), children: [
    Card(margin: const EdgeInsets.only(bottom: 12), child: ListTile(leading: const Icon(Icons.notifications_outlined), title: const Text('تنبيهات الصلاة والنوافل'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PrayerTimesScreen())))),
    for (final morning in [true, false]) Card(margin: const EdgeInsets.only(bottom: 12), child: SwitchListTile(title: Text(morning ? 'تذكير أذكار الصباح' : 'تذكير أذكار المساء'), subtitle: Text((_azkar[morning] ?? false) && _pendingAzkar?[morning] == false ? 'مفعّل، غير مجدول حاليًا' : morning ? 'بعد الإقامة بـ $_delay دقائق' : 'قبل المغرب بـ60 دقيقة'), value: _azkar[morning] ?? false, onChanged: (enabled) => _setAzkar(morning, enabled))),
    Card(margin: const EdgeInsets.only(bottom: 12), child: ListTile(title: const Text('تأخير تذكير أذكار الصباح'), subtitle: const Text('بعد إقامة الفجر'), trailing: DropdownButton<int>(value: [5, 10, 15, 30].contains(_delay) ? _delay : 10, items: [for (final d in [5, 10, 15, 30]) DropdownMenuItem(value: d, child: Text('$d دقائق'))], onChanged: (value) async { if (value == null) return; final prefs = await SharedPreferences.getInstance(); await prefs.setInt('azkar_reminder_delay', value); if (!context.mounted) return; try { await context.read<PrayerTimesProvider>().rescheduleDhikrReminders(); } catch (_) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تحديث التذكيرات الآن'))); } await _load(); }))),
    Card(margin: const EdgeInsets.only(bottom: 12), child: SwitchListTile(title: const Text('الأذان الأول للجمعة'), subtitle: Text(_firstEnabled && _pendingFriday != null && !_pendingFriday!.contains(45100) && !_firstPreAlert ? 'مفعّل، لكن لا يوجد تذكير مجدول حاليًا' : 'موعد تقديري قبل الأذان الثاني'), value: _firstEnabled, onChanged: (value) async { final prefs = await SharedPreferences.getInstance(); await prefs.setBool('friday_first_enabled', value); if (!value) await prayerNotificationsService.cancelFridayCalendarReminder(45100); if (!context.mounted) return; await context.read<PrayerTimesProvider>().refreshNotifications(); await _load(); })),
    Card(margin: const EdgeInsets.only(bottom: 12), child: ListTile(title: const Text('وقت الأذان الأول'), trailing: DropdownButton<int>(value: [15, 30, 45, 60].contains(_firstMinutes) ? _firstMinutes : 60, items: [for (final value in [15, 30, 45, 60]) DropdownMenuItem(value: value, child: Text('$value دقيقة'))], onChanged: (value) async { if (value == null) return; final prefs = await SharedPreferences.getInstance(); await prefs.setInt('friday_first_adhan_minutes', value); if (!context.mounted) return; await context.read<PrayerTimesProvider>().refreshNotifications(); await _load(); }))),
    Card(margin: const EdgeInsets.only(bottom: 12), child: SwitchListTile(title: const Text('الدعاء آخر ساعة من الجمعة'), subtitle: _lastHourEnabled && _pendingFriday != null && !_pendingFriday!.contains(45102) ? const Text('مفعّل، لكن لا يوجد تذكير مجدول حاليًا') : null, value: _lastHourEnabled, onChanged: (value) async { final prefs = await SharedPreferences.getInstance(); await prefs.setBool('friday_last_hour_enabled', value); if (!value) await prayerNotificationsService.cancelFridayCalendarReminder(45102); if (!context.mounted) return; await context.read<PrayerTimesProvider>().refreshNotifications(); await _load(); })),
    for (final kahf in [true, false]) Card(margin: const EdgeInsets.only(bottom: 12), child: SwitchListTile(title: Text(kahf ? 'سورة الكهف يوم الجمعة' : 'الصلاة على النبي ﷺ ليلة الجمعة'), subtitle: Text(!_times.containsKey(kahf) ? 'متوقف' : _pendingFriday != null && !(kahf ? _pendingFriday!.contains(45000) : _pendingFriday!.contains(45001) || _pendingFriday!.contains(45101)) ? 'بانتظار توفر مساحة للتذكير' : kahf ? 'كل جمعة · ${TimeOfDay(hour: _times[kahf]! ~/ 60, minute: _times[kahf]! % 60).format(context)}' : 'الخميس بعد المغرب بنصف ساعة'), value: _times.containsKey(kahf), onChanged: (enabled) => _change(kahf, enabled), secondary: kahf ? IconButton(tooltip: 'تغيير الوقت', icon: const Icon(Icons.schedule), onPressed: _times.containsKey(kahf) ? () => _change(kahf, true) : null) : null)),
  ]));
}
