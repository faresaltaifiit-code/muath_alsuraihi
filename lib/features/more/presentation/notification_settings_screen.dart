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
  Set<int>? _pendingFriday;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    Set<int>? pending;
    try { pending = await prayerNotificationsService.pendingFridayReminders(); } catch (_) { /* Keep saved settings visible if the plugin is unavailable. */ }
    if (!mounted) return;
    setState(() { _pendingFriday = pending; for (final kahf in [true, false]) { final value = prefs.getInt(kahf ? 'friday_kahf_minutes' : 'friday_salawat_minutes'); if (value == null) { _times.remove(kahf); } else { _times[kahf] = value; } _azkar[kahf] = prefs.getBool(kahf ? 'azkar_reminder_morning' : 'azkar_reminder_evening') ?? false; } _delay = prefs.getInt('azkar_reminder_delay') ?? 10; });
  }
  Future<void> _setAzkar(bool morning, bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    final key = morning ? 'azkar_reminder_morning' : 'azkar_reminder_evening';
    final previous = prefs.getBool(key) ?? false;
    try {
      if (enabled && !await prayerNotificationsService.requestPermission()) throw StateError('الإشعارات غير مفعّلة');
      if (!mounted) return;
      final prayers = context.read<PrayerTimesProvider>();
      await prefs.setBool(key, enabled);
      await prefs.setBool('azkar_reminder_ever_enabled', true);
      await prayers.rescheduleDhikrReminders();
      await _load();
    } catch (_) {
      await prefs.setBool(key, previous);
      if (mounted) { try { await context.read<PrayerTimesProvider>().rescheduleDhikrReminders(); } catch (_) {} }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر ضبط التذكير؛ تحقق من الإذن والمساحة المتاحة')));
    }
  }
  Future<void> _change(bool kahf, bool enabled) async {
    try {
      if (!enabled) { await prayerNotificationsService.setFridayReminder(kahf: kahf); }
      else {
        final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 9, minute: 0));
        if (time == null || !mounted) return;
        if (!await prayerNotificationsService.requestPermission()) throw StateError('يلزم السماح بالإشعارات');
        await prayerNotificationsService.setFridayReminder(kahf: kahf, hour: time.hour, minute: time.minute);
      }
      await _load();
    } catch (_) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر ضبط التذكير؛ تحقق من إذن الإشعارات والمساحة المتاحة'))); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('الإشعارات والتذكيرات')), body: ListView(padding: const EdgeInsets.all(20), children: [
    Card(child: ListTile(leading: const Icon(Icons.notifications_outlined), title: const Text('تنبيهات الصلاة والنوافل'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PrayerTimesScreen())))),
    for (final morning in [true, false]) Card(child: SwitchListTile(title: Text(morning ? 'تذكير أذكار الصباح' : 'تذكير أذكار المساء'), subtitle: Text('بعد الإقامة بـ $_delay دقائق'), value: _azkar[morning] ?? false, onChanged: (enabled) => _setAzkar(morning, enabled))),
    Card(child: ListTile(title: const Text('تأخير تذكيرات الأذكار'), subtitle: const Text('بعد إقامة الفجر أو العصر'), trailing: DropdownButton<int>(value: [5, 10, 15, 30].contains(_delay) ? _delay : 10, items: [for (final d in [5, 10, 15, 30]) DropdownMenuItem(value: d, child: Text('$d دقائق'))], onChanged: (value) async { if (value == null) return; final prefs = await SharedPreferences.getInstance(); await prefs.setInt('azkar_reminder_delay', value); if (!context.mounted) return; try { await context.read<PrayerTimesProvider>().rescheduleDhikrReminders(); } catch (_) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تحديث التذكيرات الآن'))); } await _load(); }))),
    for (final kahf in [true, false]) Card(child: SwitchListTile(title: Text(kahf ? 'سورة الكهف يوم الجمعة' : 'الصلاة على النبي ﷺ يوم الجمعة'), subtitle: Text(!_times.containsKey(kahf) ? 'متوقف' : _pendingFriday != null && !_pendingFriday!.contains(kahf ? 45000 : 45001) ? 'بانتظار توفر مساحة للتذكير' : 'كل جمعة · ${TimeOfDay(hour: _times[kahf]! ~/ 60, minute: _times[kahf]! % 60).format(context)}'), value: _times.containsKey(kahf), onChanged: (enabled) => _change(kahf, enabled), secondary: IconButton(tooltip: 'تغيير الوقت', icon: const Icon(Icons.schedule), onPressed: _times.containsKey(kahf) ? () => _change(kahf, true) : null))),
  ]));
}
