import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../core/constants/adhan_content.dart';
import '../../../core/services/prayer_notifications_service.dart';
import '../../prayer_times/presentation/prayer_times_screen.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  int _firstMinutes = 60;
  AdhanVoice _adhanVoice = AdhanVoice.muath;
  bool _voiceLoaded = false;
  bool _savingVoice = false;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) setState(() {
      _firstMinutes = prefs.getInt('friday_first_adhan_minutes') ?? 60;
      _adhanVoice = AdhanVoice.fromStored(prefs.getString(adhanVoicePreferenceKey));
      _voiceLoaded = true;
    });
  }
  Future<void> _changeAdhanVoice(AdhanVoice? value) async {
    if (value == null || value == _adhanVoice || _savingVoice) return;
    setState(() => _savingVoice = true);
    try {
      await prayerNotificationsService.setAdhanVoice(value);
      if (mounted) setState(() => _adhanVoice = value);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تغيير صوت الأذان. حاول مرة أخرى.')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingVoice = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('الإشعارات والتذكيرات')), body: ListView(padding: const EdgeInsets.all(20), children: [
    Card(margin: const EdgeInsets.only(bottom: 12), child: ListTile(leading: const Icon(Icons.notifications_outlined), title: const Text('إشعارات الصلاة والأذكار'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PrayerTimesScreen())))),
    Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        title: const Text('صوت الأذان'),
        trailing: DropdownButton<AdhanVoice>(
          value: _adhanVoice,
          items: const [
            DropdownMenuItem(value: AdhanVoice.muath, child: Text('معاذ السريحي')),
            DropdownMenuItem(value: AdhanVoice.nafis, child: Text('أحمد النفيس')),
          ],
          onChanged: _voiceLoaded && !_savingVoice ? _changeAdhanVoice : null,
        ),
      ),
    ),
    Card(margin: const EdgeInsets.only(bottom: 12), child: ListTile(title: const Text('وقت الأذان الأول'), trailing: DropdownButton<int>(value: [15, 30, 45, 60].contains(_firstMinutes) ? _firstMinutes : 60, items: [for (final value in [15, 30, 45, 60]) DropdownMenuItem(value: value, child: Text('$value دقيقة'))], onChanged: (value) async { if (value == null) return; final prefs = await SharedPreferences.getInstance(); await prefs.setInt('friday_first_adhan_minutes', value); if (!context.mounted) return; await context.read<PrayerTimesProvider>().refreshNotifications(); await _load(); }))),
  ]));
}
