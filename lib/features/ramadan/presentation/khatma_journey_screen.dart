import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/arabic_count.dart';
import '../../../widgets/app_day_picker.dart' show hijriCalendarOf;
import '../../../widgets/app_design_widgets.dart';
import '../../khatma/data/khatma_reminder.dart';
import '../../khatma/data/khatma_store.dart';
import '../../khatma/presentation/khatma_options.dart';
import '../../khatma/presentation/khatma_resume.dart';
import '../../mushaf/data/mushaf_full_catalog.dart';
import '../../navigation/presentation/root_navigation_screen.dart';
import '../data/ramadan_alerts.dart' show ramadan;
import 'ramadan_marks.dart';
import 'ramadan_page.dart';

const khatmaJourneyTitle = 'رحلة الختمة';

/// The one Khatma of the app, day by day, and what to do with missed days.
class KhatmaJourneyScreen extends StatefulWidget {
  const KhatmaJourneyScreen({super.key, this.clock = DateTime.now});
  final DateTime Function() clock;

  @override
  State<KhatmaJourneyScreen> createState() => _KhatmaJourneyScreenState();
}

class _KhatmaJourneyScreenState extends State<KhatmaJourneyScreen> {
  KhatmaStore? _store;
  bool _inTwoDays = false, _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final store = await KhatmaStore.load(now: widget.clock);
    if (!mounted) return store.dispose();
    final old = _store;
    setState(() => _store = store);
    old?.dispose();
  }

  @override
  void dispose() {
    _store?.dispose();
    super.dispose();
  }

  Future<void> _do(Future<void> Function() action, String failed) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) showAppMessage(context, failed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _read(KhatmaStore store) => _do(() async {
        final page = await khatmaPageToRead(context, store);
        if (page == null || !mounted) return;
        await openKhatmaReader(context, page);
        if (mounted) await _load();
      }, 'تعذر فتح المصحف، حاول مرة أخرى.');

  Future<void> _choose(KhatmaStore store) => _do(() async {
        final plan = await askKhatmaPlan(context, store);
        if (plan == null) return;
        await saveKhatmaWithReminder(store, plan.reminder, () => store.start(plan.days,
            reminder: plan.reminder, from: plan.from, split: plan.split));
      }, 'تعذر حفظ الخطة، تحقق من إذن الإشعارات وحاول مجددًا.');

  @override
  Widget build(BuildContext context) {
    final store = _store, short = MediaQuery.sizeOf(context).height < 640;
    if (store == null) {
      return RamadanPage(title: khatmaJourneyTitle, icon: Icons.menu_book_rounded,
          sky: short ? 108 : 138, head: const SizedBox.shrink(), children: const []);
    }
    return store.isActive ? _journey(context, store, short) : _begin(context, store, short);
  }

  /// Before there is a plan.
  Widget _begin(BuildContext context, KhatmaStore store, bool short) {
    final calendar = hijriCalendarOf(context), now = widget.clock();
    final date = calendar.dateOf(now);
    final left = date?.month == ramadan ? calendar.lengthOf(date!.year, ramadan)! - date.day + 1 : null;
    final done = store.pagesRead == KhatmaStore.pageCount;
    final daily = left == null ? 0 : (KhatmaStore.pageCount / left).ceil();
    final text = Theme.of(context).textTheme;
    // At the very end of the month a whole Khatma is no plan any more.
    final quick = left != null && left >= 3;
    return RamadanPage(
      title: khatmaJourneyTitle,
      icon: Icons.menu_book_rounded,
      sky: short ? 108 : 138,
      head: done
          ? const RamadanPageHead('ختمت القرآن', 'تقبّل الله منك')
          : const RamadanPageHead('ختمة في رمضان', 'وردٌ كل يوم حتى تختم'),
      foot: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (quick) ...[
          FilledButton(
            key: const ValueKey('journey-start'),
            style: mainButtonStyle,
            onPressed: _busy ? null : () => _do(
                () => store.start(left), 'تعذر حفظ الخطة، حاول مرة أخرى.'),
            child: const Text('ابدأ رحلتك'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(style: secondButtonStyle(context),
              onPressed: _busy ? null : () => _choose(store), child: const Text('اختر خطة أخرى')),
        ] else
          FilledButton(style: mainButtonStyle,
              onPressed: _busy ? null : () => _choose(store),
              child: Text(done ? 'ابدأ ختمة جديدة' : 'ابدأ ختمة الآن')),
      ]),
      children: [
        const SizedBox(height: 8),
        RamadanCard(child: Row(children: [
          const TintedIconTile(icon: Icons.menu_book_rounded, color: AppColors.emerald),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(quick ? '${pagesCount(daily, two: 'صفحتان')} كل يوم' : '20 صفحة كل يوم',
                style: text.titleMedium?.copyWith(fontSize: AppText.card, height: 1.35)),
            Text(quick ? 'تختم بها مع نهاية الشهر' : 'تختم بها القرآن في رمضان',
                style: text.bodyLarge?.copyWith(height: 1.4)),
          ])),
        ])),
        const SizedBox(height: 10),
        RamadanCard(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          child: const Column(children: [
            RamadanPoint(leading: StarMark(color: AppColors.emerald), title: 'نجمة لكل يوم',
                line: 'تخضرّ إذا أتممت ورده.'),
            RamadanPoint(leading: StarMark(color: AppColors.goldAccent), title: 'وإن فاتك يوم',
                line: 'وزّعه على بقية الأيام، أو عوّضه في يومين.'),
          ]),
        ),
      ],
    );
  }

  Widget _journey(BuildContext context, KhatmaStore store, bool short) {
    final text = Theme.of(context).textTheme;
    final late = store.pagesLate;
    final choice = late > 0 && store.daysRemaining > 2;
    final finished = store.todayRead >= store.todayTarget;
    final heading = text.titleMedium?.copyWith(fontSize: 20);
    void change() => showKhatmaOptions(context, store, _do);
    final options = AppListRow(
      key: const ValueKey('journey-options'),
      icon: Icons.edit_calendar_rounded,
      title: 'تعديل الختمة',
      subtitle: 'عدّلها أو أعدها من البداية أو ألغها',
      oneLine: true,
      height: short ? 49 : AppListRow.usualHeight,
      trailing: const AppChevron(),
      onTap: _busy ? null : change,
    );
    return RamadanPage(
      title: khatmaJourneyTitle,
      icon: Icons.menu_book_rounded,
      sky: short ? 108 : 138,
      head: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          RamadanHeadTitle('الجزء ${fullMushafCatalog.page(store.nextPage)!.juz}'),
          _HeadLine('قرأت ${pagesCount(store.pagesRead)} من ${KhatmaStore.pageCount}'),
          const SizedBox(height: 7),
          ClipRRect(borderRadius: BorderRadius.circular(9), child: SizedBox(width: 190, child:
              LinearProgressIndicator(value: store.progress, minHeight: 8,
                  color: AppColors.softGold, backgroundColor: const Color(0x40FFFFFF)))),
          const SizedBox(height: 5),
          _HeadLine('بقي ${daysCount(store.daysRemaining)}'),
        ]),
      ),
      foot: choice
          ? Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                Expanded(flex: 5, child: FilledButton(
                  key: const ValueKey('journey-accept'),
                  style: mainButtonStyle,
                  onPressed: _busy ? null : () => _do(() async {
                    await store.makeUp(inTwoDays: _inTwoDays);
                    if (context.mounted) showAppMessage(context, 'تم، وتغيّر ورد اليوم', done: true);
                  }, 'تعذر حفظ الخطة، حاول مرة أخرى.'),
                  child: const FittedBox(fit: BoxFit.scaleDown, child: Text('اعتمد الخطة')),
                )),
                const SizedBox(width: 10),
                Expanded(flex: 4, child: OutlinedButton(
                  key: const ValueKey('journey-options'),
                  style: secondButtonStyle(context),
                  onPressed: _busy ? null : change,
                  child: const FittedBox(fit: BoxFit.scaleDown, child: Text('تعديل أو إلغاء')),
                )),
              ]),
            )
          : AppListCard(children: [
              options,
              AppListRow(
                icon: Icons.tune_rounded,
                color: AppColors.goldAccent,
                title: 'تفاصيل الختمة',
                subtitle: 'الخطة والتذكير والأجزاء',
                oneLine: true,
                height: short ? 49 : AppListRow.usualHeight,
                trailing: const AppChevron(),
                onTap: () => khatmaOpenRequest.value = true,
              ),
            ]),
      children: [
        GoldHeading('أيامك', style: heading),
        const SizedBox(height: 5),
        RamadanCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: _Days(store.days, today: store.daysElapsed, finished: finished),
        ),
        SizedBox(height: short ? 6 : 10),
        RamadanCard(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          child: Row(children: [
            TintedIconTile(icon: finished ? Icons.check_rounded : Icons.menu_book_rounded, color: AppColors.emerald),
            const SizedBox(width: 11),
            Expanded(child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(finished ? 'أتممت ورد اليوم' : 'ورد اليوم',
                    style: text.titleMedium?.copyWith(fontSize: AppText.card, height: 1.35)),
                Text(finished
                    ? 'تقبّل الله منك'
                    : store.todayStart == store.todayEnd
                        ? 'صفحة ${store.todayStart}'
                        : 'من صفحة ${store.todayStart} إلى ${store.todayEnd}',
                    style: text.bodyMedium?.copyWith(fontSize: AppText.body)),
              ]),
            )),
            const SizedBox(width: 8),
            FilledButton(
              key: const ValueKey('journey-read'),
              style: mainButtonStyle.copyWith(
                minimumSize: const WidgetStatePropertyAll(Size(84, 42)),
                shape: const WidgetStatePropertyAll(StadiumBorder())),
              onPressed: _busy ? null : () => _read(store),
              child: Text(finished ? 'زِد' : 'اقرأ'),
            ),
          ]),
        ),
        if (store.isRushing) ...[
          const SizedBox(height: 8),
          Text('وردك اليوم وغدًا أطول، لتعوّض ما فاتك.', textAlign: TextAlign.center,
              style: text.bodyLarge?.copyWith(color: ramadanBrown(context))),
        ],
        if (choice) ...[
          const SizedBox(height: 9),
          GoldHeading(store.daysLate == 0
              ? 'فاتك ${pagesCount(late)}'
              : 'فاتك ورد ${switch (store.daysLate) { 1 => 'يوم', final days => daysCount(days, two: 'يومين') }}: ${pagesCount(late)}',
              style: heading),
          const SizedBox(height: 7),
          AppListCard(children: [
            for (final (rush, icon, color, title, line) in [
              (false, Icons.calendar_month_rounded, AppColors.emerald, 'وزّعها على بقية الأيام',
                  'زيادة ${pagesCount((late / store.daysRemaining).ceil())} كل يوم'),
              (true, Icons.bolt_rounded, AppColors.goldAccent, 'عوّضها في يومين',
                  'زيادة ${pagesCount((late / 2).ceil())} اليوم ومثلها غدًا'),
            ])
              AppChoiceRow(
                leading: TintedIconTile(icon: icon, color: color, size: short ? 36 : 42),
                title: title,
                subtitle: line,
                selected: _inTwoDays == rush,
                onTap: () => setState(() => _inTwoDays = rush),
              ),
          ]),
        ],
        SizedBox(height: short ? 3 : 10),
      ],
    );
  }
}

class _HeadLine extends StatelessWidget {
  const _HeadLine(this.words);
  final String words;

  @override
  Widget build(BuildContext context) => Text(words, style: const TextStyle(
      fontSize: AppText.body, height: 1.45, color: Color(0xFFFFF0C9)));
}

/// The days of the plan as stars, thirty at a time.
class _Days extends StatelessWidget {
  const _Days(this.days, {required this.today, required this.finished});
  final List<KhatmaDay> days;
  final int today;
  final bool finished;

  @override
  Widget build(BuildContext context) {
    final first = (today.clamp(0, days.length - 1) ~/ 30) * 30;
    final shown = days.skip(first).take(30).toList();
    final missed = shown.where((day) => day == KhatmaDay.missed).length;
    return Semantics(
      label: 'اليوم ${today + 1} من ${days.length}${missed == 0 ? '' : '، فاتك $missed'}',
      child: CustomPaint(
        size: Size.fromHeight(((shown.length + 9) ~/ 10) * 34.0),
        painter: _DaysPainter(shown, first: first, finished: finished,
            quiet: quietStar(context), brown: ramadanBrown(context),
            muted: Theme.of(context).textTheme.bodyMedium!.color!),
      ),
    );
  }
}

class _DaysPainter extends CustomPainter {
  const _DaysPainter(this.days, {required this.first, required this.finished,
      required this.quiet, required this.brown, required this.muted});
  final List<KhatmaDay> days;
  final int first;
  final bool finished;
  final Color quiet, brown, muted;

  @override
  void paint(Canvas canvas, Size size) {
    final wide = size.width / 10;
    for (final (i, day) in days.indexed) {
      final center = Offset(size.width - (i % 10 + .5) * wide, (i ~/ 10 + .5) * 34);
      final star = eightStar(center, 14.5);
      final (fill, word) = switch (day) {
        KhatmaDay.done => (AppColors.emerald, Colors.white),
        KhatmaDay.today => (finished ? AppColors.emerald : AppColors.forestGreen, Colors.white),
        KhatmaDay.missed => (AppColors.goldAccent.withValues(alpha: .18), brown),
        KhatmaDay.ahead => (quiet, muted),
      };
      canvas.drawPath(star, Paint()..color = fill);
      if (day == KhatmaDay.missed || day == KhatmaDay.today) {
        canvas.drawPath(star, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = AppColors.goldAccent);
      }
      final number = first + i + 1;
      paintMark(canvas, center, '$number', number > 99 ? 10 : 12.5, word);
    }
  }

  @override
  bool shouldRepaint(_DaysPainter old) => true;
}
