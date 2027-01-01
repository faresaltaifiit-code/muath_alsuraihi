import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/services/umm_al_qura.dart';
import '../../../core/utils/arabic_clock.dart';
import '../../../core/utils/arabic_count.dart';
import '../../../core/utils/arabic_date.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_day_picker.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../mushaf/data/mushaf_full_catalog.dart';
import '../data/khatma_store.dart';

/// What the reader chose: [days] counts from today.
typedef KhatmaPlan = ({int days, int from, int? reminder, bool split});

enum _By { portion, days, date }

/// The plan of a new Khatma, or of the one that is running.
class KhatmaPlanScreen extends StatelessWidget {
  const KhatmaPlanScreen({super.key, required this.store});
  final KhatmaStore store;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(store.isActive ? 'خطة الختمة' : 'ختمة جديدة')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
          children: [
            KhatmaPlanForm(
              store: store,
              onSubmit: (plan) async => Navigator.of(context).pop(plan),
            ),
          ],
        ),
      );
}

class KhatmaPlanForm extends StatefulWidget {
  const KhatmaPlanForm({super.key, required this.store, required this.onSubmit});
  final KhatmaStore store;
  final Future<void> Function(KhatmaPlan plan) onSubmit;

  @override
  State<KhatmaPlanForm> createState() => _KhatmaPlanFormState();
}

class _KhatmaPlanFormState extends State<KhatmaPlanForm> {
  static const _evening = 20 * 60;

  /// The days that the whole Mushaf takes at each portion.
  static const _portions = [
    ('صفحتان', 302),
    ('حزب', 60),
    ('جزء', 30),
    ('جزآن', 15),
  ];

  late final bool _editing = widget.store.isActive;
  late _By _by = _editing ? _By.days : _By.portion;
  int _portion = 30;
  late int _days = _editing ? widget.store.daysRemaining : 30;
  late DateTime _date = _dayAfter(_days - 1);
  final _custom = TextEditingController();
  bool _resume = false;
  int _from = 1;
  late bool _split = widget.store.splitByPrayers;
  late bool _remind = _editing && widget.store.reminderMinutes != null;
  late int _reminder = widget.store.reminderMinutes ?? _evening;
  bool _saving = false;

  static DateTime _dayAfter(int days) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day + days);
  }

  int get _first => _resume ? _from : 1;
  int get _pages => _editing
      ? KhatmaStore.pageCount - widget.store.pagesRead
      : KhatmaStore.pageCount - _first + 1;
  int get _most => KhatmaStore.pageCount - widget.store.daysElapsed;

  int _daysFor(int whole) =>
      (_pages * whole / KhatmaStore.pageCount).ceil().clamp(1, _most);

  int get _chosenDays => switch (_by) {
        _By.portion => _daysFor(_portion),
        _By.days => _days,
        _By.date => DateTime.utc(_date.year, _date.month, _date.day)
                .difference(DateTime.utc(_dayAfter(0).year, _dayAfter(0).month,
                    _dayAfter(0).day))
                .inDays +
            1,
      };

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    try {
      await widget.onSubmit((
        days: _chosenDays,
        from: _first,
        reminder: _remind ? _reminder : null,
        split: _split,
      ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// The day the Khatma ends, by both calendars.
  static (String, String) _finish(HijriCalendar calendar, DateTime day) {
    final hijri = calendar.dayMonthOf(day), other = arabicDayMonth(day);
    return (
      'تختم ${arabicWeekdays[day.weekday - 1]} ${hijri ?? other}',
      hijri == null ? '' : 'الموافق $other',
    );
  }

  Future<void> _pickDate() async {
    final calendar = context.read<PrayerTimesProvider?>()?.hijriCalendar ??
        const HijriCalendar();
    final today = _dayAfter(0);
    final date = await showAppDayPicker(
      context,
      title: 'متى تريد أن تختم؟',
      initial: _date,
      first: today,
      last: _dayAfter(_most - 1),
      note: (day) {
        final (line, other) = _finish(calendar, day);
        final days = DateTime.utc(day.year, day.month, day.day)
                .difference(DateTime.utc(today.year, today.month, today.day))
                .inDays +
            1;
        return (line, [if (other.isNotEmpty) other, daysCount(days)].join(' · '));
      },
    );
    if (date != null && mounted) setState(() => _date = date);
  }

  Future<void> _pickPage() async {
    final page = await pickKhatmaPage(context, _from);
    if (page != null && mounted) setState(() => _from = page);
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _reminder ~/ 60, minute: _reminder % 60),
    );
    if (time != null && mounted) {
      setState(() => _reminder = time.hour * 60 + time.minute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final days = _chosenDays;
    final calendar = hijriCalendarOf(context);
    final (finish, other) = _finish(calendar, _dayAfter(days - 1));
    final daily = (_pages / days).round().clamp(1, KhatmaStore.pageCount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTabs<_By>(
          tabs: const {
            _By.portion: 'بالورد',
            _By.days: 'بالمدة',
            _By.date: 'بالتاريخ',
          },
          selected: _by,
          onSelected: (value) => setState(() => _by = value),
        ),
        AppSectionTitle(switch (_by) {
          _By.portion => 'كم تقرأ كل يوم؟',
          _By.days => 'في كم يوم تختم؟',
          _By.date => 'متى تريد أن تختم؟',
        }),
        switch (_by) {
          _By.portion => Column(children: [
              for (final row in const [0, 2])
                Padding(
                  padding: EdgeInsets.only(top: row == 0 ? 0 : 10),
                  child: Row(children: [
                    for (final (name, whole) in _portions.skip(row).take(2)) ...[
                      if (name != _portions[row].$1) const SizedBox(width: 10),
                      Expanded(
                        child: _PortionTile(
                          title: name,
                          days: daysCount(_daysFor(whole)),
                          selected: _portion == whole,
                          onTap: () => setState(() => _portion = whole),
                        ),
                      ),
                    ],
                  ]),
                ),
            ]),
          _By.days => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  for (final days in const [7, 15, 30, 60]) ...[
                    if (days != 7) const SizedBox(width: 8),
                    Expanded(
                      child: AppFilterChip(
                        label: daysCount(days),
                        expanded: true,
                        selected: _days == days,
                        onSelected: () {
                          _custom.clear();
                          setState(() => _days = days.clamp(1, _most));
                        },
                      ),
                    ),
                  ],
                ]),
                const SizedBox(height: 10),
                TextField(
                  controller: _custom,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(hintText: 'أو اكتب عدد الأيام'),
                  onChanged: (value) {
                    final days = parseArabicNumber(value);
                    if (days != null && days >= 1 && days <= _most) {
                      setState(() => _days = days);
                    }
                  },
                ),
              ],
            ),
          _By.date => AppListCard(children: [
              AppListRow(
                icon: Icons.event_outlined,
                title: [
                  '${arabicWeekdays[_date.weekday - 1]} '
                      '${calendar.dayMonthOf(_date) ?? arabicDayMonth(_date)}',
                  if (calendar.dateOf(_date) != null) arabicDayMonth(_date),
                ].join(' · '),
                subtitle: 'اضغط لتغيير التاريخ',
                onTap: _pickDate,
              ),
            ]),
        },
        if (!_editing) ...[
          const AppSectionTitle('من أين تبدأ؟'),
          AppListCard(children: [
            AppChoiceRow(
              title: 'من أول المصحف',
              selected: !_resume,
              onTap: () => setState(() => _resume = false),
            ),
            AppChoiceRow(
              title: 'من مكان وقفت عنده',
              subtitle: _resume
                  ? 'الجزء ${fullMushafCatalog.page(_from)?.juz ?? 1} · صفحة $_from'
                  : null,
              selected: _resume,
              onTap: () {
                setState(() => _resume = true);
                _pickPage();
              },
            ),
          ]),
        ],
        const SizedBox(height: 14),
        AppListCard(children: [
          AppListRow(
            icon: Icons.mosque_outlined,
            title: 'قسّم الورد على الصلوات',
            trailing: Switch(
              value: _split,
              onChanged: (value) => setState(() => _split = value),
            ),
          ),
          AppListRow(
            icon: Icons.notifications_none_rounded,
            color: AppColors.goldAccent,
            title: 'تذكير يومي',
            subtitle: arabicClock(_reminder ~/ 60, _reminder % 60),
            trailing: Switch(
              value: _remind,
              onChanged: (value) => setState(() => _remind = value),
            ),
            onTap: _pickTime,
          ),
        ]),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: softFill(context),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(children: [
            Text(
              finish,
              textAlign: TextAlign.center,
              style: text.titleMedium,
            ),
            if (other.isNotEmpty)
              Text(other, textAlign: TextAlign.center, style: text.bodyMedium),
            Text(
              'نحو ${pagesCount(daily)} كل يوم'
              '${_split && daily >= 5 ? ' · ${(daily / 5).round()} بعد كل صلاة' : ''}',
              textAlign: TextAlign.center,
              style: text.bodyMedium,
            ),
          ]),
        ),
        const SizedBox(height: 14),
        FilledButton(
          key: const ValueKey('khatma_start'),
          style: mainButtonStyle,
          onPressed: _saving ? null : _submit,
          child: Text(_editing ? 'حفظ الخطة' : 'ابدأ الختمة'),
        ),
      ],
    );
  }
}

class _PortionTile extends StatelessWidget {
  const _PortionTile({
    required this.title,
    required this.days,
    required this.selected,
    required this.onTap,
  });
  final String title, days;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: selected
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: const BorderSide(color: AppColors.emerald, width: 1.5),
              )
            : null,
        child: InkWell(
          onTap: onTap,
          child: Ink(
            color: selected ? AppColors.emerald.withValues(alpha: .18) : null,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            child: Column(children: [
              Text(title,
                  style: text.bodyLarge
                      ?.copyWith(fontSize: AppText.row, fontWeight: FontWeight.w700)),
              Text(days, style: text.bodyMedium),
            ]),
          ),
        ),
      ),
    );
  }
}

int? parseArabicNumber(String value) => int.tryParse(value.trim().replaceAllMapped(
    RegExp('[٠-٩۰-۹]'), (match) {
      final code = match[0]!.codeUnitAt(0);
      return '${code - (code >= 0x6f0 ? 0x6f0 : 0x660)}';
    }));

/// A page number between its two steps. Tapping the number writes it.
class PageStepper extends StatefulWidget {
  const PageStepper({
    super.key,
    required this.page,
    required this.first,
    required this.onChanged,
  });
  final int page, first;
  final ValueChanged<int> onChanged;

  @override
  State<PageStepper> createState() => _PageStepperState();
}

class _PageStepperState extends State<PageStepper> {
  late final _text = TextEditingController(text: '${widget.page}');

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _step(int page) {
    _text.text = '$page';
    widget.onChanged(page);
  }

  @override
  Widget build(BuildContext context) {
    Widget button(int by) {
      final next = widget.page + by;
      return IconButton(
        tooltip: by < 0 ? 'الصفحة السابقة' : 'الصفحة التالية',
        iconSize: 32,
        color: AppColors.emerald,
        onPressed: next < widget.first || next > KhatmaStore.pageCount
            ? null
            : () => _step(next),
        icon: Icon(by < 0
            ? Icons.remove_circle_outline
            : Icons.add_circle_outline),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(-1),
        SizedBox(
          width: 92,
          child: TextField(
            key: const ValueKey('khatma_page'),
            controller: _text,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            style: const TextStyle(
                fontFamily: AppFonts.text,
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: AppColors.goldAccent),
            decoration: const InputDecoration(
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 6, vertical: 10)),
            onChanged: (value) {
              final page = parseArabicNumber(value);
              if (page != null &&
                  page >= widget.first &&
                  page <= KhatmaStore.pageCount) {
                widget.onChanged(page);
              }
            },
          ),
        ),
        button(1),
      ],
    );
  }
}

/// «الأنفال 40»: where [page] ends, or where it begins.
String khatmaPlace(int page, {bool end = false}) {
  final ranges = fullMushafCatalog.page(page)!.ranges;
  return end
      ? '${ranges.last.name} ${ranges.last.lastVerse}'
      : '${ranges.first.name} ${ranges.first.firstVerse}';
}

Future<int?> pickKhatmaPage(BuildContext context, int page) =>
    showKhatmaPageSheet(
      context,
      title: 'من أي صفحة تبدأ؟',
      hint: 'ما قبلها يُحسب مقروءًا',
      page: page,
      action: 'اختر',
      label: 'أول صفحة',
      placeLabel: 'أول آية في الصفحة',
      summary: (page) => (
        'الجزء ${fullMushafCatalog.page(page)!.juz}',
        'تبدأ من صفحة $page',
      ),
    );

/// Asks for a page of the Mushaf, and says what choosing it means.
Future<int?> showKhatmaPageSheet(
  BuildContext context, {
  required String title,
  required String hint,
  required int page,
  required String action,
  required (String, String) Function(int page) summary,
  required String label,
  required String placeLabel,
  bool placeAtEnd = false,
  int first = 1,
}) {
  var chosen = page;
  return showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => StatefulBuilder(builder: (context, refresh) {
      final text = Theme.of(context).textTheme;
      final (heading, line) = summary(chosen);
      return SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, textAlign: TextAlign.center, style: text.titleLarge),
              Text(hint, textAlign: TextAlign.center, style: text.bodyMedium),
              const SizedBox(height: 16),
              AppListCard(children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 6, 8),
                  child: Row(children: [
                    Expanded(child: Text(label, style: text.bodyLarge)),
                    PageStepper(
                      page: chosen,
                      first: first,
                      onChanged: (page) => refresh(() => chosen = page),
                    ),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    Expanded(child: Text(placeLabel, style: text.bodyLarge)),
                    Text(khatmaPlace(chosen, end: placeAtEnd),
                        style: text.bodyMedium),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: softFill(context),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(children: [
                  Text(heading,
                      textAlign: TextAlign.center, style: text.titleMedium),
                  Text(line,
                      textAlign: TextAlign.center, style: text.bodyMedium),
                ]),
              ),
              const SizedBox(height: 14),
              FilledButton(
                key: const ValueKey('khatma_page_save'),
                style: mainButtonStyle,
                onPressed: () => Navigator.of(context).pop(chosen),
                child: Text(action),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('إلغاء'),
              ),
            ],
          ),
        ),
      );
    }),
  );
}
