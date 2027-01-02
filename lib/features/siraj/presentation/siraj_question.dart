import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/arabic_clock.dart';
import '../../../widgets/app_layout.dart';
import '../../../widgets/app_signs.dart';
import '../data/dear.dart';
import '../data/dear_words.dart';
import 'departed_screen.dart';
import 'gold_tree.dart';
import 'lamp.dart';
import 'siraj_keeper.dart';
import 'siraj_parts.dart';
import 'tree_screen.dart';
import 'unseen_screen.dart';

/// Opens the telephone or the messages of the phone for [dear].
Future<void> reachByPhone(BuildContext context, Dear dear, Reach by) async {
  var opened = false;
  try {
    opened = await launchUrl(Uri(scheme: by == Reach.call ? 'tel' : 'sms', path: dear.dialled));
  } catch (_) {
    // Told of below: a tablet may have no telephone.
  }
  if (!opened && context.mounted) showAppMessage(context, 'تعذر فتح ${by.word} من هذا الجهاز', above: 70);
}

/// Asks over Home whether the one at [slot] was reached or prayed for. [again]
/// is the second time of the day, after which the reader is left alone.
Future<void> askOfSiraj(BuildContext home, int slot, {bool again = false}) async {
  await sirajKeeper.load();
  // Whoever was deleted since is not asked about.
  if (!home.mounted || sirajKeeper.of(slot) == null) return;
  final answer = await showDialog<_Answer>(context: home, builder: (_) => _Question(slot, again));
  final dear = sirajKeeper.of(slot);
  if (answer == null || dear == null || !home.mounted) return;
  if (answer == _Answer.open) {
    await Navigator.of(home).push(MaterialPageRoute<void>(builder: (_) => switch (dear.section) {
          SirajSection.tree => const TreeScreen(),
          SirajSection.unseen => const UnseenScreen(),
          SirajSection.departed => const DepartedScreen(),
        }));
  } else if (!again) {
    final now = sirajNow, time = laterThan(now), siraj = sirajKeeper.value;
    sirajKeeper.save(home, siraj.copyWith(later: {...siraj.later, slot: time}));
    final day = daysBetween(now, time) == 0 ? 'الساعة' : 'غدًا';
    showAppMessage(home, 'نذكّرك $day ${arabicClock(time.hour, time.minute)}', done: true);
  }
}

enum _Answer { later, open }

class _Question extends StatefulWidget {
  const _Question(this.slot, this.again);
  final int slot;
  final bool again;

  @override
  State<_Question> createState() => _QuestionState();
}

class _QuestionState extends State<_Question> {
  late final Dear _dear = sirajKeeper.of(widget.slot)!;
  late bool _done = _dear.last != null && daysBetween(_dear.last!, sirajNow) == 0;
  Reach? _by;

  void _yes() {
    sirajKeeper.save(context, sirajKeeper.value.withDear(_dear.section == SirajSection.tree
        ? _dear.copyWith(last: () => sirajNow, reach: () => _by)
        : _dear.copyWith(last: () => sirajNow)));
    setState(() => _done = true);
  }

  Widget _round(Widget child, Color color) => Center(child: Container(
      width: 74, height: 74, alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle), child: child));

  @override
  Widget build(BuildContext context) {
    final dear = _dear, female = dear.bond.female, ink = sirajInk(context), short = sirajShort(context);
    final tree = dear.section == SirajSection.tree;
    const done = Icon(Icons.check_rounded, size: 40, color: AppColors.softGold);
    final sign = switch (dear.section) {
      SirajSection.departed => Material(
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(18),
          child: NavyNight(child: Container(
            width: double.infinity,
            alignment: Alignment.center,
            padding: const EdgeInsets.only(bottom: 8),
            child: HangingLamp(lit: _done, width: short ? 56 : 84, rope: 8),
          )),
        ),
      SirajSection.tree => _round(_done ? done
          : const Icon(Icons.eco_rounded, size: 40, color: AppColors.softGold), AppColors.forestGreen),
      SirajSection.unseen => _done ? _round(done, AppColors.forestGreen)
          : _round(const AppSignView(AppSign.hands, size: 46, color: AppColors.goldAccent),
              AppColors.softGold.withValues(alpha: .4)),
    };
    final (title, line) = switch ((_done, dear.section)) {
      (false, SirajSection.tree) => ('هل وصلت ${dear.reachedYours}؟', kinLine(dear, sirajNow)),
      (false, _) => ('هل دعوت ${dear.forYours}؟', 'ادعُ ${switch (dear) {
          Dear(parents: true) => 'لهما ',
          Dear(section: SirajSection.unseen) => '',
          _ => female ? 'لها ' : 'له ',
        }}الآن بهذا الدعاء'),
      (true, SirajSection.tree) => (female ? 'وصلك الله كما وصلتها' : 'وصلك الله كما وصلته', 'اخضرّ غصن ${dear.ofYours}'),
      (true, SirajSection.unseen) => ('تقبّل الله منك',
          dear.parents ? 'سجّلنا دعاءك لوالديك اليوم' : 'سجّلنا دعاءك اليوم'),
      (true, SirajSection.departed) => (female ? 'غفر الله لها ورحمها' : 'غفر الله له ورحمه', 'أضاء قنديل ${dear.ofYours}'),
    };
    final card = Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, short ? 12 : 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Flexible(child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          sign,
          const SizedBox(height: 10),
          Semantics(liveRegion: true, child: FittedBox(fit: BoxFit.scaleDown,
              child: Text(title, style: sirajTitle(25, ink)))),
          FittedBox(fit: BoxFit.scaleDown, child: Text(line, style: TextStyle(
              fontSize: AppText.body, height: 1.5, color: ink.withValues(alpha: .8)))),
          if (!_done && !tree)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                  color: AppColors.softGold.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? .1 : .28),
                  borderRadius: BorderRadius.circular(16)),
              child: Text(reminderWords(dear), textAlign: TextAlign.center,
                  style: sirajSacred(short ? 17 : 19.5, ink)),
            ),
          if (!_done && tree && dear.dialled.isNotEmpty) ...[
            const SizedBox(height: 14),
            Row(children: [
              for (final (index, (by, icon, words)) in const [
                (Reach.call, Icons.call_rounded, 'اتصل الآن'), (Reach.message, Icons.chat_rounded, 'أرسل رسالة'),
              ].indexed) ...[
                if (index > 0) const SizedBox(width: 10),
                Expanded(child: Material(
                  color: AppColors.emerald.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      _by = by;
                      reachByPhone(context, dear, by);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                      child: Column(children: [
                        Icon(icon, size: 23, color: AppColors.emerald),
                        FittedBox(fit: BoxFit.scaleDown, child: Text(words, style: TextStyle(
                            fontSize: AppText.body, height: 1.35, fontWeight: FontWeight.w700, color: ink))),
                      ]),
                    ),
                  ),
                )),
              ],
            ]),
          ],
        ]))),
        SizedBox(height: short ? 12 : 16),
        if (_done) ...[
          SirajButton('الحمد لله', Icons.check_rounded, () => Navigator.pop(context)),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(0, 46)),
            onPressed: () => Navigator.pop(context, _Answer.open),
            child: Text('افتح ${switch (dear.section) {
              SirajSection.tree => treeTitle,
              SirajSection.unseen => unseenTitle,
              SirajSection.departed => departedTitle,
            }}'),
          ),
        ] else ...[
          SirajButton('نعم، ${tree ? female ? 'وصلتها' : 'وصلته' : dear.prayed}', Icons.check_rounded, _yes),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: secondButtonStyle(context),
            onPressed: () => Navigator.pop(context, _Answer.later),
            icon: const Icon(Icons.schedule_rounded, size: 20),
            label: FittedBox(fit: BoxFit.scaleDown,
                child: Text(widget.again ? 'ليس بعد' : 'ليس بعد، ذكّرني لاحقًا')),
          ),
        ],
      ]),
    );
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: Theme.of(context).brightness == Brightness.dark
            ? BorderSide(color: Theme.of(context).dividerColor) : BorderSide.none,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: MediaQuery.disableAnimationsOf(context) ? card : AnimatedSize(
            duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic, child: card),
      ),
    );
  }
}
