import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../prayer_times/presentation/prayer_settings_screen.dart' show setPrayerAlerts;
import '../data/ramadan_alerts.dart';
import 'ramadan_marks.dart';
import 'ramadan_page.dart';

const ramadanAlertsTitle = 'ذكّرني';

/// The reminders of Ramadan, under three switches.
class RamadanAlertsScreen extends StatefulWidget {
  const RamadanAlertsScreen({super.key});

  @override
  State<RamadanAlertsScreen> createState() => _RamadanAlertsScreenState();
}

class _RamadanAlertsScreenState extends State<RamadanAlertsScreen> {
  SharedPreferences? _prefs;
  RamadanAlerts _alerts = const RamadanAlerts();

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() { _prefs = prefs; _alerts = RamadanAlerts.read(prefs); });
    });
  }

  Future<void> _set(RamadanAlerts alerts) async {
    final prefs = _prefs;
    if (prefs == null) return;
    final prayers = context.read<PrayerTimesProvider?>();
    setState(() => _alerts = alerts);
    await alerts.write(prefs);
    try {
      await prayers?.refreshNotifications();
    } catch (_) {
      if (mounted) showAppMessage(context, 'تعذر تحديث التنبيهات الآن. حاول مرة أخرى.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final prayers = context.watch<PrayerTimesProvider?>();
    final on = prayers?.alertsEnabled ?? true;
    final text = Theme.of(context).textTheme, short = MediaQuery.sizeOf(context).height < 640;
    Widget group(IconData icon, Color color, String title, bool value,
            RamadanAlerts Function(bool) change, List<(String, String)> lines) =>
        Padding(
          padding: EdgeInsets.only(bottom: short ? 5 : 11),
          child: RamadanCard(
            padding: EdgeInsets.fromLTRB(13, short ? 2 : 7, 13, short ? 5 : 9),
            child: Column(children: [
              Row(children: [
                TintedIconTile(icon: icon, color: color, size: short ? 32 : 44),
                const SizedBox(width: 11),
                Expanded(child: Text(title, style: text.titleMedium?.copyWith(height: 1.35))),
                Switch(key: ValueKey('ramadan-$title'), value: value && on,
                    onChanged: on && _prefs != null ? (value) => _set(change(value)) : null),
              ]),
              Divider(height: short ? 5 : 13),
              for (final (what, time) in lines)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: short ? .5 : 2.5),
                  child: Row(children: [
                    Text(what, style: text.bodyLarge?.copyWith(fontSize: 15, height: 1.4)),
                    const SizedBox(width: 10),
                    Expanded(child: FittedBox(fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text(time, style: text.bodyMedium?.copyWith(fontSize: AppText.body)))),
                  ]),
                ),
            ]),
          ),
        );
    return RamadanPage(
      title: ramadanAlertsTitle,
      icon: Icons.notifications_rounded,
      sky: short ? 80 : 112,
      head: const RamadanPageHead('ثلاثة مفاتيح فقط', 'وبحد أقصى أربعة تنبيهات في اليوم'),
      foot: on && short ? null : on
          ? RamadanCard(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: short ? 6 : 11),
              child: Row(children: [
                const Icon(Icons.calendar_month_rounded, color: AppColors.emerald),
                const SizedBox(width: 10),
                Expanded(child: Text('تبدأ وحدها أول رمضان، حسب إعلان السعودية',
                    style: text.bodyLarge?.copyWith(height: 1.4))),
              ]),
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('تنبيهات التطبيق مقفلة', textAlign: TextAlign.center, style: text.bodyLarge),
              const SizedBox(height: 6),
              FilledButton(style: mainButtonStyle,
                  onPressed: () => setPrayerAlerts(context, prayers!, true),
                  child: const Text('شغّل التنبيهات')),
            ]),
      children: [
        SizedBox(height: short ? 0 : 4),
        group(Icons.restaurant_rounded, AppColors.emerald, 'يومك في رمضان', _alerts.day,
            (value) => _alerts.copyWith(day: value), const [
          ('السحور', 'قبل الفجر بـ45 دقيقة'),
          ('دعوة قبل الإفطار', 'قبل المغرب بـ10 دقائق'),
          ('بقي من وردك', 'بعد العصر، إن لم تتمّه'),
        ]),
        group(Icons.auto_awesome_rounded, AppColors.goldAccent, 'ليالي العشر', _alerts.nights,
            (value) => _alerts.copyWith(nights: value), const [
          ('دخول العشر', 'يوم 20 قبل المغرب'),
          ('كل ليلة', 'مع تمييز ليالي الوتر'),
        ]),
        group(Icons.celebration_rounded, AppColors.emerald, 'الزكاة والعيد', _alerts.eid,
            (value) => _alerts.copyWith(eid: value), const [
          ('زكاة الفطر', 'حتى تضغط «أخرجتها»'),
          ('تكبير العيد وسننه', 'ليلة العيد وصباحه'),
          ('القضاء وست شوال', 'من 2 شوال'),
        ]),
      ],
    );
  }
}
