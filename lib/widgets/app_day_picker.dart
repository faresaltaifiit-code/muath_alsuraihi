import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../core/constants/app_colors.dart';
import '../core/services/umm_al_qura.dart';
import '../core/utils/arabic_date.dart';
import '../providers/prayer_times_provider.dart';
import 'app_layout.dart';

/// The Hijri calendar of the prayer times, with the months announced apart
/// from it.
HijriCalendar hijriCalendarOf(BuildContext context) =>
    context.watch<PrayerTimesProvider?>()?.hijriCalendar ??
    const HijriCalendar();

/// Asks for a day between [first] and [last], by either calendar. Each day
/// shows its date in both, and [note] follows the one chosen.
Future<DateTime?> showAppDayPicker(
  BuildContext context, {
  required String title,
  required DateTime initial,
  required DateTime first,
  required DateTime last,
  required (String, String) Function(DateTime day) note,
}) =>
    showModalBottomSheet<DateTime>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _DayPicker(
          title: title, initial: initial, first: first, last: last, note: note),
    );

class _DayPicker extends StatefulWidget {
  const _DayPicker({
    required this.title,
    required this.initial,
    required this.first,
    required this.last,
    required this.note,
  });
  final String title;
  final DateTime initial, first, last;
  final (String, String) Function(DateTime day) note;

  @override
  State<_DayPicker> createState() => _DayPickerState();
}

class _DayPickerState extends State<_DayPicker> {
  /// Kept from one opening to the next.
  static bool _hijri = true;

  late DateTime _chosen = widget.initial;

  /// Any day of the month on the screen.
  late DateTime _shown = widget.initial;

  static DateTime _add(DateTime day, int days) =>
      DateTime(day.year, day.month, day.day + days);

  /// The first day of the month of [day], and the first of the next one.
  (DateTime, DateTime) _month(HijriCalendar calendar, DateTime day) {
    final hijri = _hijri ? calendar.dateOf(day) : null;
    if (hijri == null) {
      return (DateTime(day.year, day.month), DateTime(day.year, day.month + 1));
    }
    final start = _add(day, 1 - hijri.day);
    final next = _add(start, 29);
    return (start, calendar.dateOf(next)?.day == 1 ? next : _add(start, 30));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final calendar = hijriCalendarOf(context);
    final (start, next) = _month(calendar, _shown);
    final end = _add(next, -1);
    final days = DateTime.utc(next.year, next.month, next.day)
        .difference(DateTime.utc(start.year, start.month, start.day))
        .inDays;
    final (heading, other) = _hijri
        ? (calendar.monthOf(start) ?? arabicMonthYear(start),
            _span(arabicMonthYear(start), arabicMonthYear(end)))
        : (arabicMonthYear(start),
            _span(calendar.monthOf(start) ?? '', calendar.monthOf(end) ?? ''));
    final (line, note) = widget.note(_chosen);
    final short = MediaQuery.sizeOf(context).height < 740;

    Widget arrow(IconData icon, String label, DateTime? to) => IconButton(
          tooltip: label,
          color: AppColors.emerald,
          onPressed: to == null ? null : () => setState(() => _shown = to),
          icon: Icon(icon, size: 28),
        );

    Widget cell(DateTime day) {
      final hijri = calendar.dateOf(day);
      final chosen = DateUtils.isSameDay(day, _chosen);
      final open = !day.isBefore(widget.first) && !day.isAfter(widget.last);
      final hijriDay = hijri == null ? '' : '${hijri.day}';
      final soft = chosen ? AppColors.softGold : null;
      return Semantics(
        button: true,
        enabled: open,
        selected: chosen,
        label: '${arabicDayMonth(day, weekday: true)}، ${calendar.dayMonthOf(day) ?? ''}',
        excludeSemantics: true,
        child: Opacity(
          opacity: open ? 1 : .35,
          child: Material(
            color: chosen ? AppColors.forestGreen : Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
              side: chosen
                  ? const BorderSide(color: AppColors.softGold, width: 1.3)
                  : BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: open ? () => setState(() => _chosen = day) : null,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  // The digits of the font sit high in their line.
                  const SizedBox(height: 4),
                  Text(_hijri ? hijriDay : '${day.day}',
                      style: text.bodyLarge?.copyWith(
                          fontSize: AppText.row,
                          height: 1.2,
                          fontWeight: FontWeight.w500,
                          color: chosen ? Colors.white : null)),
                  Text(_hijri ? '${day.day}' : hijriDay,
                      style: text.bodySmall
                          ?.copyWith(fontSize: 11, height: 1.2, color: soft)),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    // Weeks begin on Sunday.
    final blank = start.weekday % 7;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title,
                  textAlign: TextAlign.center, style: text.titleLarge),
              const SizedBox(height: 10),
              AppTabs<bool>(
                tabs: const {true: 'هجري', false: 'ميلادي'},
                selected: _hijri,
                onSelected: (value) => setState(() {
                  _hijri = value;
                  _shown = _chosen;
                }),
              ),
              const SizedBox(height: 10),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                  child: Column(children: [
                    Row(children: [
                      arrow(Icons.chevron_left_rounded, 'الشهر السابق',
                          start.isAfter(widget.first) ? _add(start, -1) : null),
                      Expanded(
                        child: Column(children: [
                          Text(heading,
                              textAlign: TextAlign.center,
                              style: text.titleMedium?.copyWith(height: 1.4)),
                          // One line, also for months of two years.
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(other, style: text.bodySmall),
                          ),
                        ]),
                      ),
                      arrow(Icons.chevron_right_rounded, 'الشهر التالي',
                          next.isAfter(widget.last) ? null : next),
                    ]),
                    Row(children: [
                      for (final name in const [
                        'أحد', 'اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت',
                      ])
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(name, style: text.bodySmall),
                          ),
                        ),
                    ]),
                    const SizedBox(height: 4),
                    // Always six weeks, so that the sheet keeps its height.
                    for (var week = 0; week < 6; week++)
                      SizedBox(
                        height: short ? 35 : 42,
                        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          for (var at = week * 7; at < week * 7 + 7; at++)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.all(1),
                                child: at < blank || at - blank >= days
                                    ? const SizedBox.expand()
                                    : cell(_add(start, at - blank)),
                              ),
                            ),
                        ]),
                      ),
                  ]),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: softFill(context),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(children: [
                  for (final (words, style) in [
                    (line, text.titleMedium),
                    (note, text.bodyMedium),
                  ])
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(words, style: style),
                    ),
                ]),
              ),
              const SizedBox(height: 10),
              FilledButton(
                key: const ValueKey('day_picker_done'),
                style: mainButtonStyle,
                onPressed: () => Navigator.of(context).pop(_chosen),
                child: const Text('اختر هذا اليوم'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _span(String from, String to) =>
      from == to ? from : '$from – $to';
}
