import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/services/prayer_times_service.dart';
import '../../../core/utils/arabic_count.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../prayer_times/presentation/prayer_settings_screen.dart' show setPrayerAlerts;
import '../data/ramadan_alerts.dart';
import 'ramadan_marks.dart';
import 'ramadan_page.dart';

const ramadanAlertsTitle = 'ذكّرني';

String _before(String what, int minutes) => 'قبل $what ${switch (minutes) {
      60 => 'بساعة',
      90 => 'بساعة ونصف',
      120 => 'بساعتين',
      _ => 'بـ${minutesCount(minutes)}',
    }}';

String _after(PrayerName prayer) =>
    prayer == PrayerName.isha ? 'بعد العشاء بساعتين' : 'بعد ${prayer.arabicName}';

/// What is told of, when, and the choice of another time where there is one.
typedef _Line = (String what, String time, VoidCallback? choose);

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

  /// Another time for [title], out of [choices].
  Future<void> _choose<T>(String title, List<T> choices, T selected, String Function(T) label,
      RamadanAlerts Function(T) change) async {
    final value = await showAppChoice<T>(context, title: title, selected: selected,
        options: {for (final choice in choices) choice: label(choice)});
    if (value != null && value != selected && mounted) await _set(change(value));
  }

  @override
  Widget build(BuildContext context) {
    final prayers = context.watch<PrayerTimesProvider?>();
    final on = prayers?.alertsEnabled ?? true;
    final text = Theme.of(context).textTheme, short = MediaQuery.sizeOf(context).height < 640;
    Widget group(IconData icon, Color color, String title, bool value,
            RamadanAlerts Function(bool) change, List<_Line> lines) =>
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
              for (final (what, time, choose) in lines)
                InkWell(
                  key: ValueKey('ramadan-time-$what'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: value && on && _prefs != null ? choose : null,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: choose == null ? (short ? .5 : 2.5) : short ? 1 : 3),
                    child: Row(children: [
                      Text(what, style: text.bodyLarge?.copyWith(fontSize: 15, height: 1.4)),
                      const SizedBox(width: 10),
                      Expanded(child: FittedBox(fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerEnd,
                          child: choose == null
                              ? Text(time, style: text.bodyMedium?.copyWith(fontSize: AppText.body))
                              : _TimeChip(time, enabled: value && on, short: short))),
                    ]),
                  ),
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
            (value) => _alerts.copyWith(day: value), [
          ('السحور', _before('الفجر', _alerts.beforeDawn),
              () => _choose('السحور', RamadanAlerts.dawnChoices, _alerts.beforeDawn,
                  (minutes) => _before('الفجر', minutes), (minutes) => _alerts.copyWith(beforeDawn: minutes))),
          ('دعوة قبل الإفطار', _before('المغرب', _alerts.beforeSunset),
              () => _choose('دعوة قبل الإفطار', RamadanAlerts.sunsetChoices, _alerts.beforeSunset,
                  (minutes) => _before('المغرب', minutes), (minutes) => _alerts.copyWith(beforeSunset: minutes))),
          ('بقي من وردك', _after(_alerts.portionAfter),
              () => _choose('بقي من وردك', RamadanAlerts.portionChoices, _alerts.portionAfter,
                  _after, (prayer) => _alerts.copyWith(portionAfter: prayer))),
        ]),
        group(Icons.auto_awesome_rounded, AppColors.goldAccent, 'ليالي العشر', _alerts.nights,
            (value) => _alerts.copyWith(nights: value), const [
          ('دخول العشر', 'يوم 20 قبل المغرب', null),
          ('كل ليلة', 'مع تمييز ليالي الوتر', null),
        ]),
        group(Icons.celebration_rounded, AppColors.emerald, 'الزكاة والعيد', _alerts.eid,
            (value) => _alerts.copyWith(eid: value), const [
          ('زكاة الفطر', 'حتى تضغط «أخرجتها»', null),
          ('تكبير العيد وسننه', 'ليلة العيد وصباحه', null),
          ('القضاء وست شوال', 'من 2 شوال', null),
        ]),
      ],
    );
  }
}

/// A time that may be changed.
class _TimeChip extends StatelessWidget {
  const _TimeChip(this.time, {required this.enabled, required this.short});
  final String time;
  final bool enabled, short;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).brightness == Brightness.dark
        ? AppColors.softGold : AppColors.forestGreen;
    return Opacity(
      opacity: enabled ? 1 : .5,
      child: Container(
        padding: EdgeInsetsDirectional.fromSTEB(12, short ? .5 : 4, 6, short ? .5 : 4),
        decoration: BoxDecoration(
          color: AppColors.emerald.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(time, style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: AppText.body, fontWeight: FontWeight.w700, color: color, height: 1.4)),
          const SizedBox(width: 2),
          Icon(Icons.expand_more_rounded, size: 20, color: color),
        ]),
      ),
    );
  }
}
