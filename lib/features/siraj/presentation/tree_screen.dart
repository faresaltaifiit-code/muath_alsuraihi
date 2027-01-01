import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/arabic_clock.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../ramadan/presentation/ramadan_page.dart' show ramadanBrown;
import '../data/dear.dart';
import 'dear_form.dart';
import 'kin_tree.dart';
import 'siraj_keeper.dart';
import 'siraj_parts.dart';

const treeTitle = 'شجرة الرحم';

class TreeScreen extends StatefulWidget {
  const TreeScreen({super.key});

  @override
  State<TreeScreen> createState() => _TreeScreenState();
}

class _TreeScreenState extends State<TreeScreen> {
  /// The one just reached, and how they were before it.
  Dear? _healed, _before;

  @override
  void initState() {
    super.initState();
    sirajKeeper.load();
  }

  Future<void> _open(Dear dear) async {
    final reached = await Navigator.of(context).push<Dear>(
        MaterialPageRoute(builder: (_) => KinScreen(slot: dear.slot)));
    if (reached != null && mounted) {
      setState(() {
        _healed = reached;
        _before = dear;
      });
    }
  }

  void _undo() {
    if (_before case final before?) sirajKeeper.save(context, sirajKeeper.value.withDear(before));
    setState(() => _healed = _before = null);
  }

  Future<void> _reminder(Siraj siraj) async {
    final choice = await showAppMenu<bool>(context, title: 'تذكير «صلة اليوم»', items: [
      (value: true, icon: Icons.schedule_rounded, color: AppColors.emerald, title: 'غيّر الوقت',
        subtitle: siraj.treeReminds
            ? 'الآن ${arabicClock(siraj.treeMinutes ~/ 60, siraj.treeMinutes % 60)}' : 'التذكير موقوف'),
      (value: false, icon: siraj.treeReminds ? Icons.notifications_off_outlined : Icons.notifications_active_outlined,
        color: AppColors.goldAccent, title: siraj.treeReminds ? 'أوقف التذكير' : 'شغّل التذكير', subtitle: null),
    ]);
    if (choice == null || !mounted) return;
    if (!choice) {
      await sirajKeeper.save(context, siraj.copyWith(treeReminds: !siraj.treeReminds), ask: !siraj.treeReminds);
      return;
    }
    final time = await showTimePicker(context: context,
        initialTime: TimeOfDay(hour: siraj.treeMinutes ~/ 60, minute: siraj.treeMinutes % 60));
    if (time != null && mounted) {
      await sirajKeeper.save(context,
          siraj.copyWith(treeMinutes: time.hour * 60 + time.minute, treeReminds: true), ask: true);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: sirajKeeper,
        builder: (context, siraj, _) {
          final kin = siraj.of(SirajSection.tree), now = sirajNow, today = kinOfDay(kin, now);
          final short = sirajShort(context), healed = _healed;
          final color = ramadanBrown(context);
          return SirajPage(
            title: treeTitle,
            least: 400,
            actions: [
              if (kin.isNotEmpty) ...[
                IconButton(tooltip: 'وقت التذكير', icon: const Icon(Icons.notifications_none_rounded),
                    onPressed: () => _reminder(siraj)),
                IconButton(tooltip: 'اغرس غصنًا', icon: const Icon(Icons.add_rounded),
                    onPressed: () => openDearForm(context, SirajSection.tree)),
              ],
            ],
            button: healed != null
                ? SirajButton('الحمد لله', Icons.check_rounded, () => setState(() => _healed = _before = null))
                : kin.isEmpty
                    ? SirajButton('اغرس أول غصن', Icons.eco_rounded, () => openDearForm(context, SirajSection.tree))
                    : today == null
                        ? SirajButton('اغرس غصنًا', Icons.add_rounded, () => openDearForm(context, SirajSection.tree))
                        : SirajButton('صلة اليوم: ${today.title}', Icons.eco_rounded, () => _open(today)),
            children: [
              if (healed == null)
                GreenBanner(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: short ? 5 : 9),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('«لَيْسَ الْوَاصِلُ بِالْمُكَافِئِ، وَلَكِنِ الْوَاصِلُ الَّذِي إِذَا قُطِعَتْ رَحِمُهُ وَصَلَهَا»',
                        textAlign: TextAlign.center, style: sirajSacred(short ? 15.5 : 18, Colors.white)),
                    const Text('رواه البخاري', textAlign: TextAlign.center, style: TextStyle(
                        fontSize: AppText.small, height: 1.3, fontWeight: FontWeight.w700, color: AppColors.softGold)),
                  ]),
                )
              else
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(14, short ? 6 : 12, 14, 2),
                    child: Column(children: [
                      FittedBox(child: Text(healed.bond.female ? 'وصلك الله كما وصلتها' : 'وصلك الله كما وصلته',
                          style: sirajTitle(23, sirajInk(context), height: 1.5))),
                      FittedBox(child: Text('اخضرّ غصن ${healed.ofYours}', style: TextStyle(
                          fontSize: AppText.body, fontWeight: FontWeight.w700, color: color))),
                      TextButton(onPressed: _undo, child: const Text('تراجع')),
                    ]),
                  ),
                ),
              Expanded(
                child: KinTree(kin: kin, now: now, onTap: _open, healed: healed?.slot),
              ),
              SizedBox(height: short ? 5 : 10),
              if (kin.isEmpty)
                Text('ابدأ بخمسة من رحمك', textAlign: TextAlign.center,
                    style: sirajTitle(20, sirajInk(context)))
              else
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    for (final (index, leaves) in Leaves.values.reversed.indexed) ...[
                      if (index > 0) const SizedBox(width: 20),
                      SirajDot(leafTones[leaves]![1], leafWords(leaves)),
                    ],
                  ]),
                ),
            ],
          );
        },
      );
}

class SirajDot extends StatelessWidget {
  const SirajDot(this.color, this.label, {super.key});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 11, height: 11, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
      ]);
}

/// One relative: how to reach them, and «وصلتُه».
class KinScreen extends StatefulWidget {
  const KinScreen({super.key, required this.slot});
  final int slot;

  @override
  State<KinScreen> createState() => _KinScreenState();
}

class _KinScreenState extends State<KinScreen> {
  Reach? _by;

  Future<void> _reach(Dear dear, Reach by) async {
    setState(() => _by = by);
    if (by != Reach.call && by != Reach.message) return;
    final phone = [
      for (final sign in (dear.phone ?? '').characters)
        if ('٠١٢٣٤٥٦٧٨٩'.indexOf(sign) case final digit when digit >= 0) '$digit' else if ('0123456789+'.contains(sign)) sign,
    ].join();
    if (phone.isEmpty) {
      showAppMessage(context, 'لم تكتب رقمه بعد', action: 'أضف الرقم', onAction: () => _edit(dear), above: 70);
      return;
    }
    var opened = false;
    try {
      opened = await launchUrl(Uri(scheme: by == Reach.call ? 'tel' : 'sms', path: phone));
    } catch (_) {
      // Told of below: a tablet may have no telephone.
    }
    if (!opened && mounted) showAppMessage(context, 'تعذر فتح ${by.word} من هذا الجهاز', above: 70);
  }

  Future<void> _edit(Dear dear) async {
    final gone = await openDearForm(context, SirajSection.tree, dear: dear);
    if (gone && mounted) Navigator.of(context).pop();
  }

  void _reached(Dear dear) {
    final reached = dear.copyWith(last: () => sirajNow, reach: () => _by);
    sirajKeeper.save(context, sirajKeeper.value.withDear(reached));
    Navigator.of(context).pop(reached);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: sirajKeeper,
        builder: (context, _, _) {
          final dear = sirajKeeper.of(widget.slot);
          if (dear == null) return const Scaffold();
          final text = Theme.of(context).textTheme;
          final last = dear.last, by = dear.reach;
          return SirajPage(
            title: 'صلة الرحم',
            button: SirajButton(dear.bond.female ? 'وصلتُها' : 'وصلتُه', Icons.check_rounded, () => _reached(dear)),
            children: [
              GreenBanner(
                padding: EdgeInsets.symmetric(vertical: sirajShort(context) ? 12 : 20, horizontal: 14),
                child: SizedBox(width: double.infinity, child: Column(children: [
                  const Icon(Icons.eco_rounded, color: AppColors.softGold, size: 40),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(dear.title, style: sirajTitle(30, Colors.white, height: 1.5))),
                  Text(kinLine(dear, sirajNow), textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: AppText.body, height: 1.45, color: AppColors.softGold)),
                ])),
              ),
              SirajLabel(dear.bond.female ? 'كيف تصلها؟' : 'كيف تصله؟'),
              Row(children: [
                for (final (index, (by, icon)) in const [
                  (Reach.call, Icons.call_rounded), (Reach.message, Icons.chat_rounded),
                  (Reach.visit, Icons.home_rounded), (Reach.gift, Icons.card_giftcard_rounded),
                ].indexed) ...[
                  if (index > 0) const SizedBox(width: 8),
                  Expanded(child: Semantics(
                    button: true,
                    selected: _by == by,
                    child: Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      color: _by == by ? AppColors.forestGreen : null,
                      child: InkWell(
                        key: ValueKey(by),
                        onTap: () => _reach(dear, by),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                          child: Column(children: [
                            Icon(icon, size: 26, color: _by == by ? AppColors.softGold : AppColors.emerald),
                            const SizedBox(height: 4),
                            FittedBox(fit: BoxFit.scaleDown, child: Text(by.word, style: text.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700, color: _by == by ? AppColors.softGold : sirajInk(context)))),
                          ]),
                        ),
                      ),
                    ),
                  )),
                ],
              ]),
              const SirajLabel('موعده'),
              AppListCard(children: [
                AppListRow(sign: AppSign.clock, title: dear.every.word, oneLine: true,
                    subtitle: 'تختاره أنت، وليس حدًا شرعيًا', onTap: () => _edit(dear)),
                if (last != null)
                  AppListRow(icon: Icons.history_rounded, color: AppColors.goldAccent, oneLine: true, title: 'آخر صلة',
                      subtitle: [if (by != null) by.word, agoWords(daysBetween(last, sirajNow))].join('، ')),
              ]),
            ],
          );
        },
      );
}
