import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/arabic_count.dart';
import '../../../core/utils/arabic_date.dart';
import '../../../widgets/app_day_picker.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../mushaf/data/mushaf_full_catalog.dart';
import '../data/khatma_store.dart';
import 'khatma_plan_form.dart';

/// The whole Khatma at a glance: how much is read, and the day it ends.
class KhatmaProgressCard extends StatelessWidget {
  const KhatmaProgressCard({super.key, required this.store});
  final KhatmaStore store;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final gold = text.bodyMedium?.copyWith(color: AppColors.softGold);
    final late = store.pagesLate;
    final percent = store.progress * 100;
    final hijri = hijriCalendarOf(context).dayMonthOf(store.finishDate);
    final day = arabicDayMonth(store.finishDate);
    return GreenBanner(
      padding: const EdgeInsets.all(18),
      child: Row(children: [
        SizedBox.square(
          dimension: 96,
          child: Stack(fit: StackFit.expand, children: [
            CircularProgressIndicator(
              value: store.progress,
              color: AppColors.softGold,
              backgroundColor: Colors.white24,
              strokeWidth: 8,
              strokeCap: StrokeCap.round,
            ),
            Center(
              child: Text(
                '${percent > 0 && percent < 10 ? percent.toStringAsFixed(1) : percent.floor()}٪',
                style: text.titleLarge?.copyWith(
                    color: Colors.white,
                    fontFamily: AppFonts.text,
                    fontWeight: FontWeight.w700),
              ),
            ),
          ]),
        ),
        const SizedBox(width: 18),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('تختم ${arabicWeekdays[store.finishDate.weekday - 1]} ${hijri ?? day}',
                  style: text.titleMedium?.copyWith(color: Colors.white)),
              if (hijri != null && store.pagesRead > 0)
                Text('الموافق $day', style: gold),
              Text(
                  store.pagesRead == 0
                      ? '${hijri == null ? '' : 'الموافق $day · '}بقي ${pagesCount(KhatmaStore.pageCount)}'
                      : 'قرأت ${pagesCount(store.pagesRead)} · بقي ${KhatmaStore.pageCount - store.pagesRead}',
                  style: gold),
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                      late > 0
                          ? Icons.schedule_rounded
                          : Icons.check_circle_outline,
                      size: 18,
                      color: AppColors.softGold),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    late > 0
                        ? 'فاتتك ${pagesCount(late, two: 'صفحتان')}، ووزّعناها على أيامك الباقية'
                        : 'أنت ماشٍ على خطتك',
                    style: gold,
                  ),
                ),
              ]),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Today's pages, where they begin and end, and their share after each prayer.
class KhatmaTodayCard extends StatelessWidget {
  const KhatmaTodayCard({
    super.key,
    required this.store,
    required this.onRead,
    required this.onLog,
  });
  final KhatmaStore store;
  final VoidCallback? onRead, onLog;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final done = store.todayRead >= store.todayTarget;
    final start = store.todayStart, end = store.todayEnd;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(child: Text('ورد اليوم', style: text.titleMedium)),
              Text('${store.todayRead} من ${pagesCount(store.todayTarget)}',
                  style: text.bodyMedium),
            ]),
            const SizedBox(height: 4),
            if (done)
              Text('أتممت ورد اليوم، تقبّل الله منك',
                  style: text.bodyLarge?.copyWith(color: AppColors.emerald))
            else ...[
              Text('${khatmaPlace(start)} ← ${khatmaPlace(end, end: true)}',
                  style: text.bodyLarge?.copyWith(
                      fontSize: AppText.row, fontWeight: FontWeight.w700)),
              Text(
                  'الجزء ${fullMushafCatalog.page(start)!.juz} · صفحة $start'
                  '${start == end ? '' : ' إلى $end'}',
                  style: text.bodyMedium),
            ],
            const SizedBox(height: 12),
            if (store.splitByPrayers && store.todayTarget >= 5)
              _PrayerShares(read: store.todayRead, target: store.todayTarget)
            else
              TileProgressBar(
                  value: store.todayTarget == 0
                      ? 0
                      : store.todayRead / store.todayTarget,
                  color: AppColors.emerald),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                flex: 11,
                child: FilledButton(
                  key: const ValueKey('khatma_read'),
                  style: mainButtonStyle,
                  onPressed: onRead,
                  child: FittedBox(
                    child: Text(store.pagesRead == 0
                        ? 'ابدأ القراءة'
                        : 'أكمل من صفحة ${store.nextPage}'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 9,
                child: OutlinedButton(
                  key: const ValueKey('khatma_log'),
                  style: secondButtonStyle(context),
                  onPressed: onLog,
                  child: const FittedBox(child: Text('سجّل قراءتي')),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _PrayerShares extends StatelessWidget {
  const _PrayerShares({required this.read, required this.target});
  final int read, target;

  static const _prayers = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];

  /// The pages due by the end of share [index], the larger shares first.
  int _until(int index) =>
      (index + 1) * (target ~/ 5) + (index + 1).clamp(0, target % 5);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final current =
        [0, 1, 2, 3, 4].where((index) => read < _until(index)).firstOrNull;
    return Row(children: [
      for (var index = 0; index < 5; index++) ...[
        if (index > 0) const SizedBox(width: 6),
        Expanded(
          child: Container(
            height: 58,
            padding: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: read >= _until(index)
                  ? AppColors.emerald.withValues(alpha: .18)
                  : index == current
                      ? AppColors.forestGreen
                      : dark
                          ? AppColors.darkSecondarySurface
                          : AppColors.lightSecondarySurface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (read >= _until(index))
                    const Icon(Icons.check_rounded,
                        size: 20, color: AppColors.emerald)
                  else
                    Text('${_until(index) - (index == 0 ? 0 : _until(index - 1))}',
                        style: text.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: index == current ? Colors.white : null)),
                  Text(_prayers[index],
                      style: text.bodyMedium?.copyWith(
                          color: index == current ? AppColors.softGold : null)),
                ],
              ),
            ),
          ),
        ),
      ],
    ]);
  }
}

/// The thirty parts: read, being read, and still to come.
class KhatmaJuzGrid extends StatelessWidget {
  const KhatmaJuzGrid({super.key, required this.store});
  final KhatmaStore store;

  static final _starts = fullMushafCatalog.juzStartPages;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    double share(int juz) {
      final first = _starts[juz]!;
      final next = _starts[juz + 1] ?? KhatmaStore.pageCount + 1;
      var read = 0;
      for (var page = first; page < next; page++) {
        if (store.isPageRead(page)) read++;
      }
      return read / (next - first);
    }

    final shares = [for (var juz = 1; juz <= 30; juz++) share(juz)];
    final current = fullMushafCatalog.page(store.nextPage)!.juz;
    Widget cell(int juz) {
      final read = shares[juz - 1];
      final done = read == 1;
      return AspectRatio(
        aspectRatio: 1,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: theme.brightness == Brightness.dark
                ? AppColors.darkSecondarySurface
                : AppColors.lightSecondarySurface,
            borderRadius: BorderRadius.circular(9),
          ),
          foregroundDecoration: juz == current && !done
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: AppColors.goldAccent, width: 1.5),
                )
              : null,
          child: Stack(alignment: Alignment.center, children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                widthFactor: read,
                heightFactor: 1,
                child: ColoredBox(
                    color: done
                        ? AppColors.emerald
                        : AppColors.emerald.withValues(alpha: .35)),
              ),
            ),
            Text('$juz',
                textScaler: TextScaler.noScaling,
                style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: done ? Colors.white : null)),
          ]),
        ),
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text('الأجزاء', style: theme.textTheme.titleMedium)),
            Text('أتممت ${shares.where((read) => read == 1).length} من 30',
                style: theme.textTheme.bodyMedium),
          ]),
          const SizedBox(height: 10),
          for (var row = 0; row < 3; row++)
            Padding(
              padding: EdgeInsets.only(top: row == 0 ? 0 : 5),
              child: Row(children: [
                for (var column = 1; column <= 10; column++) ...[
                  if (column > 1) const SizedBox(width: 5),
                  Expanded(child: cell(row * 10 + column)),
                ],
              ]),
            ),
        ]),
      ),
    );
  }
}

/// A Khatma that has just been completed.
class KhatmaCompletedCard extends StatelessWidget {
  const KhatmaCompletedCard({super.key, required this.store});
  final KhatmaStore store;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget stat(String value, String label) => Expanded(
          child: Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(children: [
                Text(value,
                    style: text.bodyLarge
                        ?.copyWith(fontSize: AppText.card, fontWeight: FontWeight.w700)),
                Text(label, style: text.bodyMedium),
              ]),
            ),
          ),
        );
    final days = store.history.firstOrNull?.actualDays;
    return Column(children: [
      GreenBanner(
        padding: const EdgeInsets.all(24),
        child: SizedBox(width: double.infinity, child: Column(children: [
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.softGold, width: 6),
          ),
          child: const Icon(Icons.check_rounded,
              color: AppColors.softGold, size: 44),
        ),
        const SizedBox(height: 12),
        Text('أتممت ختمة القرآن',
            textAlign: TextAlign.center,
            style: text.titleLarge?.copyWith(color: Colors.white)),
        Text('تقبّل الله منك',
            style: text.bodyLarge?.copyWith(color: AppColors.softGold)),
        ])),
      ),
      const SizedBox(height: 10),
      Row(children: [
          stat('${KhatmaStore.pageCount}', 'صفحات'),
          const SizedBox(width: 8),
          if (days != null) ...[
            stat(
                '$days',
                arabicNoun(days,
                    one: 'يوم',
                    two: 'يومان',
                    few: 'أيام',
                    many: 'يومًا',
                    plain: 'يوم')),
            const SizedBox(width: 8),
          ],
          stat(
              '${store.history.length}',
              arabicNoun(store.history.length,
                  one: 'ختمة', two: 'ختمتان', few: 'ختمات', many: 'ختمة')),
      ]),
    ]);
  }
}

String khatmasCount(int count) => arabicCount(count,
    one: 'ختمة واحدة', two: 'ختمتان', few: 'ختمات', many: 'ختمة');

const _ordinals = [
  'الأولى', 'الثانية', 'الثالثة', 'الرابعة', 'الخامسة',
  'السادسة', 'السابعة', 'الثامنة', 'التاسعة', 'العاشرة',
];

/// The completed Khatmas, the latest first.
class KhatmaHistoryList extends StatelessWidget {
  const KhatmaHistoryList({super.key, required this.history});
  final List<KhatmaCompletion> history;

  @override
  Widget build(BuildContext context) {
    final calendar = hijriCalendarOf(context);
    String both(String Function(String? Function(DateTime)) line) => [
          if (calendar.dateOf(history.last.start) != null) line(calendar.dayMonthOf),
          line(arabicDayMonth),
        ].join('\n');
    return AppListCard(children: [
        for (final (index, entry) in history.indexed)
          AppListRow(
            icon: Icons.check_circle_outline,
            color: index.isEven ? AppColors.emerald : AppColors.goldAccent,
            title: switch (history.length - index) {
              final number when number <= 10 =>
                'الختمة ${_ordinals[number - 1]}',
              final number => 'الختمة $number',
            },
            subtitle: switch ((entry.completedAt, entry.actualDays)) {
              (final end?, final days?) =>
                '${both((date) => '${date(entry.start)} - ${date(end)}')} · ${daysCount(days)}',
              _ => both((date) => 'بدأت ${date(entry.start)}'),
            },
          ),
      ]);
  }
}
