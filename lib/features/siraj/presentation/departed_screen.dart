import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_layout.dart';
import '../../ramadan/presentation/ramadan_page.dart' show ramadanBrown;
import '../data/dear.dart';
import '../data/dear_words.dart';
import 'dear_form.dart';
import 'gold_tree.dart';
import 'lamp.dart';
import 'siraj_keeper.dart';
import 'siraj_parts.dart';
import 'tree_screen.dart' show SirajDot;
import 'unseen_screen.dart' show SirajWordsCard, changeWords;

const departedTitle = 'قنديل الراحلين';

/// A lamp for each who has died. Its light reminds the reader, and says
/// nothing of them.
class DepartedScreen extends StatefulWidget {
  const DepartedScreen({super.key});

  @override
  State<DepartedScreen> createState() => _DepartedScreenState();
}

class _DepartedScreenState extends State<DepartedScreen> {
  @override
  void initState() {
    super.initState();
    sirajKeeper.load();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: sirajKeeper,
        builder: (context, siraj, _) {
          final gone = siraj.of(SirajSection.departed), short = sirajShort(context);
          return SirajPage(
            title: departedTitle,
            least: 400,
            button: SirajButton('أضف راحلًا', Icons.add_rounded, () => openDearForm(context, SirajSection.departed)),
            children: [
              Expanded(
                child: Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: NavyNight(
                    child: Column(children: [
                      Expanded(
                        child: gone.isEmpty
                            ? LayoutBuilder(builder: (_, box) => Column(children: [
                                HangingLamp(lit: true, width: math.min(130, (box.maxHeight - 60) / 1.5),
                                    rope: math.min(130, (box.maxHeight - 60) / 1.5) * .3),
                                Flexible(child: FittedBox(child: Text('أضئ قنديلًا لمن تحب',
                                    style: sirajTitle(20, sirajCream)))),
                              ]))
                            : _Lamps(gone),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(14, short ? 2 : 6, 14, 2),
                        child: Text('«إِذَا مَاتَ الْإِنْسَانُ انْقَطَعَ عَنْهُ عَمَلُهُ إِلَّا مِنْ ثَلَاثَةٍ: إِلَّا مِنْ صَدَقَةٍ جَارِيَةٍ، أَوْ عِلْمٍ يُنْتَفَعُ بِهِ، أَوْ وَلَدٍ صَالِحٍ يَدْعُو لَهُ»',
                            textAlign: TextAlign.center, style: sirajSacred(short ? 14.5 : 18, Colors.white)),
                      ),
                      const Text('رواه مسلم', style: TextStyle(
                          fontSize: AppText.small, fontWeight: FontWeight.w700, color: AppColors.softGold)),
                      SizedBox(height: short ? 7 : 14),
                    ]),
                  ),
                ),
              ),
              SizedBox(height: short ? 6 : 12),
              if (gone.isNotEmpty)
                const FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
                  SirajDot(Color(0xFFE2A93C), 'دعوت له قريبًا'),
                  SizedBox(width: 24),
                  SirajDot(Color(0xFF5B6682), 'ينتظر دعاءك'),
                ])),
              Text('ضوء القنديل تذكير لك أنت', textAlign: TextAlign.center, style: TextStyle(
                  fontSize: AppText.small, height: 1.5, color: ramadanBrown(context))),
            ],
          );
        },
      );
}

/// Three lamps in a row, on ropes of their own lengths.
class _Lamps extends StatelessWidget {
  const _Lamps(this.gone);
  final List<Dear> gone;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final rows = (gone.length / 3).ceil(), high = box.maxHeight / rows;
        // The name and its line stand below each lamp, within the rope's share.
        final wide = math.min(112.0, math.min(box.maxWidth / 3 - 6, (high - 46) / 1.35)).clamp(28.0, 112.0);
        final spare = math.max(0.0, high - wide * 1.2 - 46);
        return Column(children: [
          for (var row = 0; row < rows; row++)
            SizedBox(
              height: high,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final (index, dear) in gone.skip(row * 3).take(3).indexed)
                  Expanded(child: InkWell(
                    key: ValueKey('gone-${dear.slot}'),
                    onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => DepartedOneScreen(slot: dear.slot))),
                    child: Column(children: [
                      HangingLamp(lit: lampIsLit(dear, sirajNow), width: wide,
                          rope: math.min(spare, 130) * const [.25, .9, .5][index]),
                      Container(height: 25, padding: const EdgeInsets.symmetric(horizontal: 5), child: FittedBox(fit: BoxFit.scaleDown,
                          child: Text(dear.title, style: sirajTitle(18, sirajCream, height: 1.3)))),
                      SizedBox(height: 19, child: FittedBox(fit: BoxFit.scaleDown,
                          child: Text(dear.mercy, style: const TextStyle(
                              fontSize: AppText.small, height: 1.3, color: AppColors.softGold)))),
                    ]),
                  )),
              ]),
            ),
        ]);
      });
}

/// One who has died: the supplication, charity, and their friends.
class DepartedOneScreen extends StatefulWidget {
  const DepartedOneScreen({super.key, required this.slot});
  final int slot;

  @override
  State<DepartedOneScreen> createState() => _DepartedOneScreenState();
}

class _DepartedOneScreenState extends State<DepartedOneScreen> {
  bool _prayed = false;

  Future<void> _charity(Dear dear) async {
    final on = await showAppChoice<bool>(context, title: 'صدقة عن ${dear.title}', selected: dear.charity,
        options: const {true: 'ذكّرني كل شهر', false: 'بلا تذكير'});
    if (on != null && mounted) {
      await sirajKeeper.save(context, sirajKeeper.value.withDear(dear.copyWith(charity: on)), ask: on);
    }
  }

  Future<void> _friends(Dear dear) async {
    final names = await askSirajWords(context, title: 'أحباب ${dear.title}', hint: 'مثل: صديقه ناصر، وأخته نورة',
        words: dear.friends, lines: 3, longest: 120, without: 'امسح');
    if (names != null && mounted) {
      await sirajKeeper.save(context,
          sirajKeeper.value.withDear(dear.copyWith(friends: () => names.isEmpty ? null : names)));
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: sirajKeeper,
        builder: (context, siraj, _) {
          final dear = sirajKeeper.of(widget.slot);
          if (dear == null) return const Scaffold();
          final short = sirajShort(context), female = dear.bond.female, last = dear.last;
          if (_prayed) {
            return SirajPage(
              title: dear.title,
              least: 300,
              button: SirajButton('الحمد لله', Icons.check_rounded, () => Navigator.of(context).pop()),
              children: [
                Expanded(child: Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: NavyNight(child: LayoutBuilder(builder: (_, box) {
                    final wide = math.min(200.0, (box.maxHeight - 110) / 1.9).clamp(60.0, 200.0);
                    return Column(children: [
                      _Lighting(width: wide, rope: wide * .7),
                      const Spacer(),
                      FittedBox(child: Text(female ? 'غفر الله لها ورحمها' : 'غفر الله له ورحمه',
                          style: sirajTitle(28, sirajCream, height: 1.5))),
                      FittedBox(child: Text('أضاء قنديل ${dear.ofYours}', style: const TextStyle(
                          fontSize: AppText.body, color: AppColors.softGold))),
                      const SizedBox(height: 18),
                    ]);
                  })),
                )),
              ],
            );
          }
          return SirajPage(
            title: dear.title,
            actions: [
              IconButton(tooltip: 'تعديل', icon: const Icon(Icons.edit_outlined), onPressed: () async {
                final gone = await openDearForm(context, SirajSection.departed, dear: dear);
                if (gone && context.mounted) Navigator.of(context).pop();
              }),
            ],
            button: SirajButton(dear.prayed, Icons.check_rounded, () {
              sirajKeeper.save(context, siraj.withDear(dear.copyWith(last: () => sirajNow)));
              setState(() => _prayed = true);
            }),
            children: [
              Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: NavyNight(child: SizedBox(width: double.infinity, child: Column(children: [
                  HangingLamp(lit: lampIsLit(dear, sirajNow), width: short ? 50 : 84, rope: short ? 4 : 14),
                  FittedBox(child: Text('${dear.title} ${dear.mercy}', style: sirajTitle(short ? 20 : 24, sirajCream))),
                  Text(
                    last == null ? 'ابدأ بالدعاء ${female ? 'لها' : 'له'}'
                        : 'آخر دعاء ${female ? 'لها' : 'له'} ${agoWords(daysBetween(last, sirajNow))}',
                    style: const TextStyle(fontSize: AppText.body, color: AppColors.softGold),
                  ),
                  SizedBox(height: short ? 6 : 14),
                ]))),
              ),
              SirajLabel(female ? 'ادعُ لها' : 'ادعُ له'),
              GestureDetector(
                onTap: () => changeWords(context, dear),
                child: SirajWordsCard(dear.words == null
                    ? proposedWords(dear).first : (text: dear.words!, source: 'دعاء من كتابتك')),
              ),
              SirajLabel(female ? 'وتبرّها أيضًا' : 'وتبرّه أيضًا'),
              AppListCard(children: [
                AppListRow(icon: Icons.volunteer_activism_rounded, title: female ? 'صدقة عنها' : 'صدقة عنه',
                    subtitle: dear.charity ? 'نذكّرك كل شهر' : 'تذكير فقط، ولا دفع من التطبيق',
                    oneLine: true, height: short ? 56 : 64, onTap: () => _charity(dear)),
                AppListRow(icon: Icons.groups_rounded, color: AppColors.goldAccent,
                    title: female ? 'صِلْ أحبابها' : 'صِلْ أحبابه',
                    subtitle: dear.friends ?? 'اكتب أسماءهم لتتذكرهم',
                    oneLine: true, height: short ? 56 : 64, onTap: () => _friends(dear)),
              ]),
            ],
          );
        },
      );
}

/// A dim lamp that lights once it is shown.
class _Lighting extends StatefulWidget {
  const _Lighting({required this.width, required this.rope});
  final double width, rope;

  @override
  State<_Lighting> createState() => _LightingState();
}

class _LightingState extends State<_Lighting> {
  bool _lit = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _lit = true);
    });
  }

  @override
  Widget build(BuildContext context) => HangingLamp(lit: _lit, width: widget.width, rope: widget.rope);
}
