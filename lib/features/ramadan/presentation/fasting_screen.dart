import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_design_widgets.dart';
import '../data/fasting_rulings.dart';
import 'ramadan_page.dart';

const fastingTitle = 'صومك على بيّنة';

const _qaimi = 'الشيخ أحمد القعيمي', _khathlan = 'الدكتور سعد الخثلان',
    _sakakir = 'الدكتور عبد الله السكاكر';

/// The questions of today about fasting, by section or by a word of the question.
class FastingScreen extends StatefulWidget {
  const FastingScreen({super.key});

  @override
  State<FastingScreen> createState() => _FastingScreenState();
}

class _FastingScreenState extends State<FastingScreen> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context).height;
    final short = screen < 640;
    // Everything is seen at once on a small phone too.
    final tile = short ? 51.0 : screen < 740 ? 60.0 : 70.0, gap = short ? 7.0 : 11.0;
    final found = findFastingRulings(_query.text);
    Widget section(FastingSection section) => _SectionTile(section, height: tile,
        onTap: () => _open(FastingSectionScreen(section)));
    return RamadanPage(
      title: fastingTitle,
      icon: Icons.question_mark_rounded,
      sky: short ? 100 : 122,
      head: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const RamadanHeadTitle('اسأل بكلمة واحدة'),
        SizedBox(height: short ? 2 : 7),
        SizedBox(
          height: 44,
          child: TextField(
            controller: _query,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            textAlignVertical: TextAlignVertical.center,
            style: const TextStyle(fontSize: AppText.row, color: AppColors.lightText),
            cursorColor: AppColors.emerald,
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              hintText: 'مثل: بخاخ',
              hintStyle: const TextStyle(fontSize: AppText.row, color: AppColors.lightMutedText),
              contentPadding: EdgeInsets.zero,
              prefixIcon: const Icon(Icons.search_rounded, size: 24, color: AppColors.emerald),
              suffixIcon: _query.text.isEmpty ? null : IconButton(
                tooltip: 'مسح',
                icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.lightMutedText),
                onPressed: () => setState(_query.clear),
              ),
              border: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(99)), borderSide: BorderSide.none),
              enabledBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(99)), borderSide: BorderSide.none),
              focusedBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(99)),
                  borderSide: BorderSide(color: AppColors.goldAccent, width: 1.5)),
            ),
          ),
        ),
      ]),
      foot: AppListCard(children: [
        AppListRow(
          icon: Icons.menu_book_rounded,
          title: 'المصادر',
          // On a narrow phone one line would be too small to read.
          subtitle: '$_qaimi، د. سعد الخثلان،${MediaQuery.sizeOf(context).width < 350 ? '\n' : ' '}د. عبد الله السكاكر',
          oneLine: true,
          height: short ? 58 : AppListRow.usualHeight,
          trailing: const AppChevron(),
          onTap: () => _open(const FastingSourcesScreen()),
        ),
      ]),
      children: [
        if (found.isNotEmpty)
          FastingRulingsCard(found)
        else if (_query.text.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text('لم نجد هذه الكلمة. جرّب كلمة أخرى، أو اختر الباب.',
                textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          ),
        Padding(
          padding: EdgeInsets.symmetric(vertical: short ? 1 : 7),
          child: GoldHeading('اختر الباب', style: Theme.of(context).textTheme.titleMedium),
        ),
        for (var i = 0; i < fastingSections.length; i += 2) ...[
          if (i > 0) SizedBox(height: gap),
          Row(children: [
            Expanded(child: section(fastingSections[i])),
            if (i + 1 < fastingSections.length) ...[
              SizedBox(width: gap),
              Expanded(child: section(fastingSections[i + 1])),
            ],
          ]),
        ],
      ],
    );
  }
}

class _SectionTile extends StatelessWidget {
  const _SectionTile(this.section, {required this.height, required this.onTap});
  final FastingSection section;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Stack(fit: StackFit.passthrough, children: [
              CornerStar(color: section.color, size: 84),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(children: [
                  TintedIconTile(icon: section.icon, color: section.color, size: height < 60 ? 34 : 42),
                  const SizedBox(width: 8),
                  Expanded(child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(section.title, style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontFamily: AppFonts.title, fontSize: 18, fontWeight: FontWeight.w700)),
                  )),
                ]),
              ),
            ]),
          ),
        ),
      );
}

/// The rulings of one section.
class FastingSectionScreen extends StatelessWidget {
  const FastingSectionScreen(this.section, {super.key});
  final FastingSection section;

  @override
  Widget build(BuildContext context) => RamadanPage(
        title: fastingTitle,
        icon: section.icon,
        head: RamadanPageHead(section.title, '${section.rulings.length} نوازل، اضغط على النازلة للتفاصيل'),
        children: [FastingRulingsCard(section.rulings)],
      );
}

/// Rulings in one card. Each opens to what the scholars said of it.
class FastingRulingsCard extends StatelessWidget {
  const FastingRulingsCard(this.rulings, {super.key});
  final List<FastingRuling> rulings;

  @override
  Widget build(BuildContext context) => AppListCard(children: [
        for (final ruling in rulings) _RulingRow(ruling, key: ValueKey(ruling.title)),
      ]);
}

class _RulingRow extends StatefulWidget {
  const _RulingRow(this.ruling, {super.key});
  final FastingRuling ruling;

  @override
  State<_RulingRow> createState() => _RulingRowState();
}

class _RulingRowState extends State<_RulingRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), ruling = widget.ruling;
    final words = [
      (_qaimi, ruling.qaimi),
      (_khathlan, ruling.khathlan),
      (_sakakir, ruling.sakakir),
    ].where((said) => said.$2 != null).toList();
    final said = !_open ? const SizedBox(width: double.infinity) : Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 11),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
      decoration: BoxDecoration(
        color: AppColors.emerald.withValues(alpha: .08), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, (scholar, saying)) in words.indexed) ...[
          if (i > 0) Divider(height: 18, color: AppColors.goldAccent.withValues(alpha: .4)),
          Row(children: [
            const Icon(Icons.menu_book_rounded, size: 15, color: AppColors.goldAccent),
            const SizedBox(width: 6),
            Expanded(child: Text(scholar, style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700, color: ramadanBrown(context)))),
          ]),
          const SizedBox(height: 2),
          Text(saying!, style: theme.textTheme.bodyLarge?.copyWith(fontSize: 14.5, height: 1.5)),
        ],
      ]),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
        button: true,
        expanded: _open,
        child: InkWell(
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(ruling.title, style: theme.textTheme.titleMedium?.copyWith(
                      fontFamily: AppFonts.title, fontSize: AppText.card, height: 1.3, fontWeight: FontWeight.w700)),
                )),
                const SizedBox(width: 6),
                _VerdictMark(ruling.verdict),
                const SizedBox(width: 4),
                Icon(_open ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    size: 24, color: AppColors.emerald),
              ]),
              const SizedBox(height: 2),
              Text(ruling.summary, style: theme.textTheme.bodyLarge?.copyWith(fontSize: 15, height: 1.4)),
            ]),
          ),
        ),
      ),
      // At once for whoever asked the phone for less motion.
      if (MediaQuery.disableAnimationsOf(context))
        said
      else
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: said,
        ),
    ]);
  }
}

class _VerdictMark extends StatelessWidget {
  const _VerdictMark(this.verdict);
  final FastingVerdict verdict;

  @override
  Widget build(BuildContext context) {
    if (verdict == FastingVerdict.advice) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final soft = AppColors.softGold.withValues(alpha: dark ? .16 : .6);
    final (word, icon, fill, color) = switch (verdict) {
      FastingVerdict.no => ('لا يفطّر', Icons.check_rounded,
          AppColors.emerald.withValues(alpha: dark ? .25 : .15), dark ? const Color(0xFF7FD3BD) : AppColors.emerald),
      FastingVerdict.yes => ('يفطّر', Icons.close_rounded, const Color(0xFF8A6414), Colors.white),
      FastingVerdict.disputed => ('فيها خلاف', Icons.balance_rounded, soft, ramadanBrown(context)),
      _ => ('حسب الحالة', Icons.call_split_rounded, soft, ramadanBrown(context)),
    };
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 3, 11, 3),
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(99)),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Text(word, style: TextStyle(fontSize: AppText.body, height: 1.45,
              fontWeight: FontWeight.w700, color: color)),
        ]),
      ),
    );
  }
}

/// Where the rulings were taken from.
class FastingSourcesScreen extends StatelessWidget {
  const FastingSourcesScreen({super.key});

  static int _count(String? Function(FastingRuling) said) =>
      [for (final section in fastingSections) ...section.rulings].where((r) => said(r) != null).length;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final strong = TextStyle(fontWeight: FontWeight.w700, color: ramadanBrown(context));
    return RamadanPage(
      title: fastingTitle,
      icon: Icons.menu_book_rounded,
      head: const RamadanPageHead('المصادر', 'ممن أُخذت هذه الأحكام'),
      foot: Text('الأحكام مختصرة، وليست بنصّ المصدر.\nوإذا كانت حالتك خاصة فاسأل أهل العلم.',
          textAlign: TextAlign.center, style: text.bodyLarge?.copyWith(fontSize: AppText.body)),
      children: [
        _source(context, _qaimi, '«تخريج المفطرات المعاصرة على مذهب الحنابلة»',
            'وهو المصدر الأساس، 22-8-1437هـ', _count((r) => r.qaimi)),
        _source(context, _khathlan, '«النوازل في الصيام»',
            'أستاذ الفقه بجامعة الإمام محمد بن سعود', _count((r) => r.khathlan)),
        _source(context, _sakakir, '«فقه نوازل الصيام»',
            'منشور في موقع الدرر السنية', _count((r) => r.sakakir)),
        AppListCard(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text.rich(TextSpan(
              style: text.bodyLarge?.copyWith(fontSize: 14.5, height: 1.5),
              children: [
                TextSpan(text: 'المذهب: ', style: strong),
                const TextSpan(text: 'مذهب الإمام أحمد بن حنبل.\n'),
                TextSpan(text: 'الشيخان: ', style: strong),
                const TextSpan(text: 'عبد العزيز بن باز، مفتي عام المملكة سابقًا، ومحمد بن صالح العثيمين، '
                    'عضو هيئة كبار العلماء، رحمهما الله.'),
              ],
            )),
          ),
        ]),
      ],
    );
  }

  Widget _source(BuildContext context, String scholar, String book, String about, int count) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppListCard(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 7),
          child: Row(children: [
            const TintedIconTile(icon: Icons.menu_book_rounded, color: AppColors.goldAccent, size: 44),
            const SizedBox(width: 11),
            Expanded(child: Text(scholar, style: text.titleMedium?.copyWith(
                fontFamily: AppFonts.title, fontSize: 20, height: 1.3, fontWeight: FontWeight.w700))),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 7, 14, 11),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(book, style: text.bodyLarge?.copyWith(
                  fontSize: AppText.row, fontWeight: FontWeight.w700)),
            ),
            Row(children: [
              Expanded(child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(about, style: text.bodyMedium),
              )),
              const SizedBox(width: 8),
              Text('$count نازلة', style: text.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700, color: ramadanBrown(context))),
            ]),
          ]),
        ),
      ]),
    );
  }
}
