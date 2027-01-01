import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/adhan_content.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/services/prayer_times_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/arabic_date.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../../widgets/app_signs.dart';
import 'prayer_adhan_settings.dart';
import 'prayer_settings_screen.dart';

Widget _sign(PrayerAlert alert, {required double size, required Color color}) => switch (alert) {
      // Finer than the bells, so a little larger.
      PrayerAlert.adhan => AppSignView(AppSign.adhan, size: size + 3, color: color, plain: true),
      PrayerAlert.alert => Icon(Icons.notifications_none_rounded, size: size, color: color),
      PrayerAlert.none => Icon(Icons.notifications_off_outlined, size: size, color: color),
    };

String _name(PrayerAlert alert) => switch (alert) {
      PrayerAlert.adhan => 'أذان',
      PrayerAlert.alert => 'تنبيه',
      PrayerAlert.none => 'بدون',
    };

/// How a prayer is announced on one day, in the table of the times. A tap
/// changes it.
class PrayerBell extends StatelessWidget {
  const PrayerBell({super.key, required this.prayer, required this.day, required this.height});

  static const width = 58.0;

  final PrayerName prayer;
  final DateTime day;
  final double height;

  @override
  Widget build(BuildContext context) {
    final prayers = context.watch<PrayerTimesProvider>();
    final alert = prayers.alertsEnabled ? prayers.alertFor(prayer, day) : PrayerAlert.none;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = switch (alert) {
      PrayerAlert.adhan => dark ? Colors.white : AppColors.forestGreen,
      PrayerAlert.alert => dark ? AppColors.softGold : const Color(0xFF8A6A24),
      PrayerAlert.none => dark ? const Color(0xFFB4BDB8) : const Color(0xFF6B746F),
    };
    return Semantics(
      button: true,
      label: 'تنبيه صلاة ${prayer.arabicName}: ${_name(alert)}',
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('prayer-bell-${prayer.name}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => _open(context, prayers),
        child: SizedBox(
          width: width,
          child: Center(
            child: Container(
              width: 50,
              height: height.clamp(36, 42),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: switch (alert) {
                  PrayerAlert.adhan => AppColors.emerald.withValues(alpha: dark ? .35 : .13),
                  PrayerAlert.alert => AppColors.goldAccent.withValues(alpha: dark ? .22 : .13),
                  PrayerAlert.none => null,
                },
                border: Border.all(color: color.withValues(alpha: .35)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  _sign(alert, size: 19, color: color),
                  Text(_name(alert),
                      style: TextStyle(fontFamily: AppFonts.text, fontSize: 12, height: 1.2,
                          color: color, fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context, PrayerTimesProvider prayers) async {
    // Nothing reaches the person while the notifications are off, so they are
    // turned on first.
    if (!prayers.alertsEnabled) {
      await setPrayerAlerts(context, prayers, true);
      if (!context.mounted || !prayers.alertsEnabled) return;
    }
    await showPrayerAlertSheet(context, prayers, prayer);
  }
}

/// The announcement of [prayer], for every day or for each day of the week.
Future<void> showPrayerAlertSheet(BuildContext context, PrayerTimesProvider prayers, PrayerName prayer) async {
  final before = prayers.weekOf(prayer);
  final week = List.of(before);
  final all = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PrayerAlertSheet(prayer: prayer, week: week, voice: prayers.adhanVoices.of(prayer)),
  );
  if (all != true && Iterable<int>.generate(7).every((day) => week[day] == before[day])) return;
  try {
    await prayers.chooseAlerts(all == true ? PrayerName.values : [prayer], week);
    if (all == true && context.mounted) showAppMessage(context, 'طُبّق على كل الصلوات');
  } catch (_) {
    if (context.mounted) showAppMessage(context, 'تعذر حفظ التنبيه. حاول مرة أخرى.');
  }
}

/// Writes the choices into [week], which is saved once the sheet is closed.
class _PrayerAlertSheet extends StatefulWidget {
  const _PrayerAlertSheet({required this.prayer, required this.week, required this.voice});
  final PrayerName prayer;
  final List<PrayerAlert> week;
  final AdhanVoice voice;

  @override
  State<_PrayerAlertSheet> createState() => _PrayerAlertSheetState();
}

class _PrayerAlertSheetState extends State<_PrayerAlertSheet> {
  static const _days = [
    DateTime.sunday, DateTime.monday, DateTime.tuesday, DateTime.wednesday,
    DateTime.thursday, DateTime.friday, DateTime.saturday,
  ];

  late bool _byDay = widget.week.toSet().length > 1;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final short = MediaQuery.sizeOf(context).height < 640;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 10, 20, short ? 10 : 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(
                color: AppColors.trackOf(context), borderRadius: BorderRadius.circular(9)))),
            const SizedBox(height: 6),
            Text('تنبيه صلاة ${widget.prayer.arabicName}',
                textAlign: TextAlign.center, style: text.titleLarge),
            const SizedBox(height: 6),
            AppTabs<bool>(
              tabs: const {false: 'كل يوم', true: 'حسب اليوم'},
              selected: _byDay,
              onSelected: (value) => setState(() => _byDay = value),
            ),
            const SizedBox(height: 8),
            _byDay ? _week(text) : _everyDay(text),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('طبّقه على كل الصلوات'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _everyDay(TextTheme text) {
    // Nothing is marked while the days differ.
    final chosen = widget.week.toSet().length == 1 ? widget.week.first : null;
    // Choosing the adhan brings back a voice.
    final voice = widget.voice == AdhanVoice.system ? const AdhanVoices().of(widget.prayer) : widget.voice;
    return AppListCard(children: [
      for (final (alert, title, note) in [
        (PrayerAlert.adhan, 'بصوت الأذان', adhanVoiceLabel(voice)),
        (PrayerAlert.alert, 'تنبيه بدون أذان', 'بنغمة جوالك العادية'),
        (PrayerAlert.none, 'بدون تنبيه', 'لا يصلك شيء لهذه الصلاة'),
      ])
        ListTile(
          key: ValueKey('every-day-${alert.name}'),
          leading: _sign(alert, size: 24, color: alert == PrayerAlert.alert
              ? AppColors.goldAccent : Theme.of(context).colorScheme.primary),
          title: Text(title, style: text.bodyLarge?.copyWith(
              fontSize: AppText.row, fontWeight: FontWeight.w700)),
          subtitle: Text(note, style: text.bodyMedium),
          trailing: Icon(
            chosen == alert ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
            color: chosen == alert ? AppColors.goldAccent : null,
          ),
          selected: chosen == alert,
          selectedColor: text.bodyLarge?.color,
          onTap: () => setState(() => widget.week.fillRange(0, 7, alert)),
        ),
    ]);
  }

  Widget _week(TextTheme text) => AppListCard(children: [
        Container(
          color: AppColors.goldAccent.withValues(alpha: .07),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          child: Row(children: [
            Expanded(child: Text('اليوم', style: text.bodyMedium)),
            for (final alert in PrayerAlert.values)
              SizedBox(width: 58, child: FittedBox(fit: BoxFit.scaleDown,
                  child: Text(_name(alert), style: text.bodyMedium))),
          ]),
        ),
        for (final day in _days)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Expanded(child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(arabicWeekdays[day - 1], style: text.bodyLarge?.copyWith(
                    fontSize: AppText.row, fontWeight: FontWeight.w700)),
              )),
              for (final alert in PrayerAlert.values) _choice(day, alert),
            ]),
          ),
      ]);

  Widget _choice(int day, PrayerAlert alert) {
    final chosen = widget.week[day - 1] == alert;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      selected: chosen,
      label: '${arabicWeekdays[day - 1]}: ${_name(alert)}',
      child: InkWell(
        key: ValueKey('day-$day-${alert.name}'),
        borderRadius: BorderRadius.circular(11),
        onTap: () => setState(() => widget.week[day - 1] = alert),
        child: SizedBox(
          width: 58,
          height: 42,
          child: Center(
            child: Container(
              width: 46,
              height: 34,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                color: !chosen ? null : switch (alert) {
                  PrayerAlert.adhan => dark ? AppColors.emerald : AppColors.forestGreen,
                  PrayerAlert.alert => AppColors.goldAccent,
                  PrayerAlert.none => const Color(0xFF6B746F),
                },
              ),
              child: _sign(alert, size: 20, color: chosen
                  ? Colors.white
                  : dark ? const Color(0xFF9DA8A2) : const Color(0xFF8B948F)),
            ),
          ),
        ),
      ),
    );
  }
}
