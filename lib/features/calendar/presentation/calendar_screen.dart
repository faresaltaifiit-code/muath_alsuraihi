import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/prayer_notifications_service.dart';
import '../../../core/services/umm_al_qura.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/arabic_count.dart';
import '../../../core/utils/arabic_date.dart';
import '../../../core/utils/ready_preferences.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../data/occasions.dart';

/// The Hijri month, with the civil day small under each of its days, and what
/// the reader wrote on them.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  /// The month on the page; null for the present one.
  ({int year, int month})? _month;
  List<Occasion> _occasions = readyPreferences == null ? [] : readOccasions(readyPreferences!);

  /// Waits for the day it is to be moved to.
  Occasion? _moving;

  @override
  void initState() {
    super.initState();
    if (readyPreferences == null) {
      SharedPreferences.getInstance().then((prefs) {
        if (mounted) setState(() => _occasions = readOccasions(prefs));
      });
    }
  }

  Future<void> _save(List<Occasion> occasions, {bool ask = false}) async {
    occasions.sort((a, b) => a.date.compareTo(b.date));
    setState(() => _occasions = occasions);
    final prayers = context.read<PrayerTimesProvider>();
    await writeOccasions(await SharedPreferences.getInstance(), occasions);
    var told = true;
    try {
      if (ask) told = await prayerNotificationsService.requestPermission();
      await prayerNotificationsService.setOccasions(
          occasionCandidates(occasions, prayers.hijriCalendar, DateTime.now()));
    } catch (_) {
      // It is written all the same, and scheduled when the times are next.
    }
    if (mounted && ask && !told) {
      showAppMessage(context, 'حُفظت. اسمح بالإشعارات ليصلك التذكير');
    }
  }

  Future<void> _open(DateTime date) async {
    if (_moving case final moving?) {
      setState(() => _moving = null);
      await _save([
        for (final item in _occasions)
          item.slot == moving.slot ? item.copyWith(date: date) : item,
      ], ask: true);
      if (mounted) showAppMessage(context, 'انتقلت المناسبة إلى ${arabicDayMonth(date, weekday: true)}', done: true);
      return;
    }
    final calendar = context.read<PrayerTimesProvider>().hijriCalendar;
    final change = await showModalBottomSheet<_Change>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _DaySheet(
        date: date,
        hijri: calendar.dateOf(date),
        label: calendar.monthOf(date) ?? '',
        occasions: [for (final item in _occasions) if (DateUtils.isSameDay(item.date, date)) item],
      ),
    );
    if (change == null || !mounted) return;
    switch (change) {
      case _Write(:final title, :final item):
        if (item != null) {
          return _save([
            for (final other in _occasions) other.slot == item.slot ? other.copyWith(title: title) : other,
          ]);
        }
        final slot = freeSlot(_occasions);
        if (slot == null) return showAppMessage(context, 'احذف مناسبة قديمة لتضيف جديدة');
        return _save([..._occasions, Occasion(slot: slot, title: title, date: date)], ask: true);
      case _Remove(:final item):
        return _save([for (final other in _occasions) if (other.slot != item.slot) other]);
      case _Move(:final item):
        setState(() => _moving = item);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (now, calendar) = context.select((PrayerTimesProvider prayers) =>
        (DateUtils.dateOnly(prayers.now), prayers.hijriCalendar));
    final theme = Theme.of(context);
    final today = calendar.dateOf(now);
    final month = _month ?? (today == null ? null : (year: today.year, month: today.month));
    final first = month == null ? null : calendar.startOf(month.year, month.month);
    if (month == null || first == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('التقويم الهجري')),
        body: const Center(child: Text('التقويم غير متاح الآن')),
      );
    }
    ({int year, int month}) at(int step) {
      final index = month.year * 12 + month.month - 1 + step;
      return (year: index ~/ 12, month: index % 12 + 1);
    }
    void go(int step) {
      final next = at(step);
      if (calendar.startOf(next.year, next.month) != null) setState(() => _month = next);
    }
    final present = today != null && today.year == month.year && today.month == month.month;
    final ahead = [for (final item in _occasions) if (!item.date.isBefore(now)) item];
    Widget arrow(IconData icon, String tip, int step) {
      final next = at(step);
      return IconButton(
        tooltip: tip,
        color: AppColors.softGold,
        disabledColor: AppColors.softGold.withValues(alpha: .3),
        iconSize: 30,
        onPressed: calendar.startOf(next.year, next.month) == null ? null : () => go(step),
        icon: Icon(icon),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('التقويم الهجري')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(18, 4, 18, 16 + MediaQuery.paddingOf(context).bottom),
        children: [
          GreenBanner(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Row(children: [
              arrow(Icons.chevron_left_rounded, 'الشهر السابق', -1),
              Expanded(
                child: Column(children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(calendar.monthOf(first)!, softWrap: false, style: const TextStyle(
                        fontFamily: AppFonts.title, fontSize: 27, height: 1.45,
                        fontWeight: FontWeight.w700, color: Colors.white)),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(_civil(first, calendar.lengthOf(month.year, month.month)!),
                        softWrap: false,
                        style: const TextStyle(fontSize: AppText.small, color: AppColors.softGold)),
                  ),
                ]),
              ),
              arrow(Icons.chevron_right_rounded, 'الشهر التالي', 1),
            ]),
          ),
          if (_moving case final moving?) ...[
            const SizedBox(height: 8),
            AppListCard(children: [
              AppListRow(
                icon: Icons.edit_calendar_rounded,
                color: AppColors.goldAccent,
                title: 'اختر اليوم الجديد',
                subtitle: moving.title,
                trailing: IconButton(
                  tooltip: 'إلغاء النقل',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(() => _moving = null),
                ),
              ),
            ]),
          ],
          const SizedBox(height: 10),
          GestureDetector(
            // The next month lies to the left, as the next page does.
            onHorizontalDragEnd: (drag) {
              final speed = drag.primaryVelocity ?? 0;
              if (speed.abs() > 200) go(speed > 0 ? 1 : -1);
            },
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
                child: Column(children: [
                  _MonthGrid(
                    first: first,
                    length: calendar.lengthOf(month.year, month.month)!,
                    month: month.month,
                    label: calendar.monthOf(first)!,
                    today: now,
                    marked: {for (final item in _occasions) item.date},
                    onTap: _open,
                  ),
                  SizedBox(
                    height: 34,
                    child: present
                        ? month.month == 9
                            ? null
                            : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                _Dot(AppColors.goldAccent.withValues(alpha: .35), 11),
                                const SizedBox(width: 6),
                                Text('الأيام البيض', style: theme.textTheme.bodyMedium
                                    ?.copyWith(fontSize: AppText.small)),
                              ])
                        : TextButton(
                            onPressed: () => setState(() => _month = null),
                            child: const Text('العودة إلى اليوم')),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _Ahead(now: now, calendar: calendar),
          const SizedBox(height: 10),
          AppListCard(children: [
            if (ahead.isEmpty)
              AppListRow(
                icon: Icons.touch_app_outlined,
                title: 'اضغط على أي يوم',
                subtitle: 'واكتب مناسبتك، ونذكّرك بها',
                height: 60,
                oneLine: true,
                trailing: const SizedBox.shrink(),
                onTap: () => _open(now),
              ),
            for (final item in ahead)
              AppListRow(
                icon: Icons.event_rounded,
                color: AppColors.goldAccent,
                title: item.title,
                subtitle: [
                  arabicWeekdays[item.date.weekday - 1],
                  ?calendar.dayMonthOf(item.date),
                  switch (_daysBetween(now, item.date)) {
                    0 => 'اليوم',
                    1 => 'غدًا',
                    final days => 'بقي ${daysCount(days)}',
                  },
                ].join(' · '),
                height: 60,
                oneLine: true,
                trailing: const AppChevron(),
                onTap: () => _open(item.date),
              ),
          ]),
        ],
      ),
    );
  }

  /// The civil months that a Hijri one lies in.
  static String _civil(DateTime first, int length) {
    final last = DateTime(first.year, first.month, first.day + length - 1);
    return first.month == last.month
        ? arabicMonthYear(first)
        : '${arabicMonthYear(first)} – ${arabicMonthYear(last)}';
  }
}

int _daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

class _Dot extends StatelessWidget {
  const _Dot(this.color, this.size);
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
      width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.first, required this.length, required this.month,
      required this.label, required this.today, required this.marked, required this.onTap});
  final DateTime first, today;
  final int length, month;
  final String label;
  final Set<DateTime> marked;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    // The week begins on Sunday.
    final lead = first.weekday % 7;
    return LayoutBuilder(builder: (context, box) {
      final short = MediaQuery.sizeOf(context).height < 700;
      final cell = (box.maxWidth / 7).clamp(36.0, short ? 42.0 : 49.0);
      return Column(children: [
        Row(children: [
          for (var day = 0; day < 7; day++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(arabicWeekdays[(day + 6) % 7], style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.goldAccent)),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 4),
        for (var week = 0; week * 7 < lead + length; week++)
          SizedBox(
            height: cell,
            child: Row(children: [
              for (var day = 0; day < 7; day++)
                Expanded(child: _day(context, week * 7 + day - lead + 1, cell)),
            ]),
          ),
      ]);
    });
  }

  Widget _day(BuildContext context, int number, double cell) {
    if (number < 1 || number > length) return const SizedBox.shrink();
    final theme = Theme.of(context), dark = theme.brightness == Brightness.dark;
    final date = DateTime(first.year, first.month, first.day + number - 1);
    final now = DateUtils.isSameDay(date, today), written = marked.contains(date);
    // No one fasts the thirteenth of Dhu al-Hijjah, and Ramadan is all fasted.
    final white = number >= 13 && number <= 15 && month != 9 && !(month == 12 && number == 13);
    return Semantics(
      button: true,
      selected: now,
      label: '${arabicWeekdays[date.weekday - 1]} $number $label، ${arabicDayMonth(date)}${written ? '، فيه مناسبة' : ''}',
      excludeSemantics: true,
      child: Center(
        child: InkResponse(
          key: ValueKey('day-$number'),
          onTap: () => onTap(date),
          radius: cell * .55,
          child: Container(
            width: cell - 3,
            height: cell - 3,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: now ? AppColors.forestGreen
                  : white ? AppColors.goldAccent.withValues(alpha: .16) : null,
              border: now && dark ? Border.all(color: AppColors.softGold) : null,
            ),
            child: Stack(alignment: Alignment.center, children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('$number', style: TextStyle(fontSize: 19, height: 1.12, fontWeight: FontWeight.w700,
                      color: now ? const Color(0xFFFFF0C9) : dark ? AppColors.softGold : AppColors.forestGreen)),
                  Text('${date.day}', style: TextStyle(fontSize: 11.5, height: 1.1,
                      color: now ? AppColors.softGold : theme.textTheme.bodyMedium?.color)),
                ]),
              ),
              if (written)
                const PositionedDirectional(top: 3, end: 5, child: _Dot(AppColors.goldAccent, 7)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// How long it is to what everyone waits for, the nearest first.
class _Ahead extends StatelessWidget {
  const _Ahead({required this.now, required this.calendar});
  final DateTime now;
  final HijriCalendar calendar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = [
      for (final (name, month, day) in const [('أول رمضان', 9, 1), ('عيد الفطر', 10, 1), ('يوم عرفة', 12, 9)])
        if (calendar.daysTo(now, month, day) case final left?) (name, left),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    if (days.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        child: Row(children: [
          for (final (name, left) in days)
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(children: [
                  Text(name, style: theme.textTheme.bodyMedium?.copyWith(fontSize: AppText.body)),
                  Text(left == 0 ? 'اليوم' : 'بقي ${daysCount(left)}', style: TextStyle(
                      fontSize: 15.5, height: 1.35, fontWeight: FontWeight.w700,
                      color: theme.brightness == Brightness.dark ? AppColors.softGold : AppColors.forestGreen)),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

sealed class _Change {
  const _Change();
}

class _Write extends _Change {
  const _Write(this.title, this.item);
  final String title;

  /// The one it rewrites, or null for a new one.
  final Occasion? item;
}

class _Remove extends _Change {
  const _Remove(this.item);
  final Occasion item;
}

class _Move extends _Change {
  const _Move(this.item);
  final Occasion item;
}

/// One day: what is written on it, and a line to write in.
class _DaySheet extends StatefulWidget {
  const _DaySheet({required this.date, required this.hijri, required this.label, required this.occasions});
  final DateTime date;
  final HijriDate? hijri;
  final String label;
  final List<Occasion> occasions;

  @override
  State<_DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<_DaySheet> {
  final _title = TextEditingController();
  Occasion? _editing;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _write() {
    final title = _title.text.trim();
    if (title.isNotEmpty) Navigator.pop(context, _Write(title, _editing));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${arabicWeekdays[widget.date.weekday - 1]}، ${widget.hijri?.day} ${widget.label}',
              textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          Text('${arabicDayMonth(widget.date)} ${widget.date.year} م',
              textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 14),
          if (widget.occasions.isNotEmpty && _editing == null) ...[
            AppListCard(children: [
              for (final item in widget.occasions)
                AppListRow(
                  icon: Icons.event_rounded,
                  color: AppColors.goldAccent,
                  title: item.title,
                  height: 58,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: 'نقل ${item.title} إلى يوم آخر',
                      icon: const Icon(Icons.edit_calendar_outlined),
                      onPressed: () => Navigator.pop(context, _Move(item)),
                    ),
                    IconButton(
                      tooltip: 'حذف ${item.title}',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () => Navigator.pop(context, _Remove(item)),
                    ),
                  ]),
                  onTap: () => setState(() {
                    _editing = item;
                    _title.text = item.title;
                  }),
                ),
            ]),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _title,
            maxLength: 60,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _write(),
            decoration: InputDecoration(
              hintText: 'اكتب مناسبتك، مثل: زواج أحمد',
              counterText: '',
              fillColor: theme.colorScheme.surface,
              prefixIcon: const Icon(Icons.edit_outlined, color: AppColors.emerald),
            ),
          ),
          const SizedBox(height: 10),
          Text('نذكّرك الليلة التي قبلها ويومها، الساعة 9',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(fontSize: AppText.small)),
          const SizedBox(height: 12),
          ValueListenableBuilder(
            valueListenable: _title,
            builder: (context, value, _) => FilledButton(
              onPressed: value.text.trim().isEmpty ? null : _write,
              child: Text(_editing == null ? 'احفظ المناسبة' : 'احفظ التعديل'),
            ),
          ),
        ]),
      ),
    );
  }
}
