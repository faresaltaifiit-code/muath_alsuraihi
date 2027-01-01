import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/arabic_date.dart';
import '../../../core/utils/arabic_clock.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../ramadan/presentation/ramadan_page.dart' show ramadanBrown;
import '../data/dear.dart';
import '../data/dear_words.dart';
import 'dear_form.dart';
import 'siraj_keeper.dart';
import 'siraj_parts.dart';

const unseenTitle = 'بظهر الغيب';

/// Whether [dear] is to be prayed for today.
bool isDueToday(Dear dear, DateTime now) {
  if (dear.last != null && daysBetween(dear.last!, now) == 0) return false;
  return switch (dear.every) {
    Every.week => dear.weekday == now.weekday,
    final every => daysBetween(dear.since, now) % every.days == 0,
  };
}

String whenWords(Dear dear) => [
      if (dear.every == Every.week) 'كل ${arabicWeekdays[dear.weekday - 1]}' else dear.every.word,
      arabicClock(dear.minutes ~/ 60, dear.minutes % 60),
    ].join(' · ');

/// Those who are prayed for and do not know.
class UnseenScreen extends StatefulWidget {
  const UnseenScreen({super.key});

  @override
  State<UnseenScreen> createState() => _UnseenScreenState();
}

class _UnseenScreenState extends State<UnseenScreen> {
  @override
  void initState() {
    super.initState();
    sirajKeeper.load();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: sirajKeeper,
        builder: (context, siraj, _) {
          final people = siraj.of(SirajSection.unseen), short = sirajShort(context);
          return SirajPage(
            title: unseenTitle,
            button: SirajButton('أضف شخصًا', Icons.add_rounded, () => openDearForm(context, SirajSection.unseen)),
            children: [
              GreenBanner(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: short ? 7 : 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Text('عن أم الدرداء رضي الله عنها أن النبي ﷺ كان يقول:', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: AppText.small, color: AppColors.softGold)),
                  Text('«دَعْوَةُ الْمَرْءِ الْمُسْلِمِ لِأَخِيهِ بِظَهْرِ الْغَيْبِ مُسْتَجَابَةٌ، عِنْدَ رَأْسِهِ مَلَكٌ مُوَكَّلٌ، كُلَّمَا دَعَا لِأَخِيهِ بِخَيْرٍ قَالَ الْمَلَكُ الْمُوَكَّلُ بِهِ: آمِينَ، وَلَكَ بِمِثْلٍ»',
                      textAlign: TextAlign.center, style: sirajSacred(short ? 15.5 : 18.5, Colors.white)),
                  const Text('رواه مسلم', textAlign: TextAlign.center, style: TextStyle(
                      fontSize: AppText.small, fontWeight: FontWeight.w700, color: AppColors.softGold)),
                ]),
              ),
              const SirajLabel('من تدعو لهم'),
              if (people.isEmpty)
                AppListCard(children: [
                  AppListRow(icon: Icons.favorite_rounded, color: AppColors.goldAccent, title: 'ابدأ بوالديك',
                      subtitle: 'ونذكّرك بالدعاء في وقته', oneLine: true,
                      onTap: () => openDearForm(context, SirajSection.unseen)),
                ])
              else
                AppListCard(children: [
                  for (final dear in people)
                    AppListRow(
                      key: ValueKey('unseen-${dear.slot}'),
                      icon: switch (dear.wish) {
                        Wish.parents => Icons.favorite_rounded,
                        Wish.ill => Icons.healing_rounded,
                        Wish.any => Icons.person_rounded,
                      },
                      color: dear.wish == Wish.ill ? AppColors.emerald : AppColors.goldAccent,
                      title: dear.title,
                      subtitle: whenWords(dear),
                      oneLine: true,
                      height: short || people.length > 4 ? 58 : AppListRow.usualHeight,
                      trailing: isDueToday(dear, sirajNow) ? const _Today() : null,
                      onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => WishScreen(slot: dear.slot))),
                    ),
                ]),
              const SizedBox(height: 10),
              const SirajLock('الأسماء'),
            ],
          );
        },
      );
}

class _Today extends StatelessWidget {
  const _Today();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
        decoration: BoxDecoration(color: AppColors.softGold, borderRadius: BorderRadius.circular(99)),
        child: const Text('اليوم', style: TextStyle(
            fontSize: AppText.small, fontWeight: FontWeight.w700, color: AppColors.forestGreen)),
      );
}

/// A supplication and its source, on a card with the star.
class SirajWordsCard extends StatelessWidget {
  const SirajWordsCard(this.words, {super.key});
  final SirajWords words;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.only(bottom: sirajShort(context) ? 7 : 11),
        clipBehavior: Clip.antiAlias,
        child: Stack(children: [
          const CornerStar(color: AppColors.goldAccent),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: sirajShort(context) ? 6 : 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(words.text, textAlign: TextAlign.center,
                  style: sirajSacred(sirajShort(context) ? 18 : 21, sirajInk(context))),
              const SizedBox(height: 3),
              if (words.source.isNotEmpty)
                Text(words.source, textAlign: TextAlign.center, style: TextStyle(
                    fontSize: AppText.small, fontWeight: FontWeight.w700, color: ramadanBrown(context))),
            ]),
          ),
        ]),
      );
}

/// The supplication for one of them, and «دعوت».
class WishScreen extends StatelessWidget {
  const WishScreen({super.key, required this.slot});
  final int slot;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: sirajKeeper,
        builder: (context, siraj, _) {
          final dear = sirajKeeper.of(slot);
          if (dear == null) return const Scaffold();
          final own = dear.words;
          return SirajPage(
            title: dear.parents ? 'ادعُ لوالديك' : 'ادعُ لـ ${dear.title}',
            actions: [
              IconButton(tooltip: 'تعديل', icon: const Icon(Icons.edit_outlined), onPressed: () async {
                final gone = await openDearForm(context, SirajSection.unseen, dear: dear);
                if (gone && context.mounted) Navigator.of(context).pop();
              }),
            ],
            button: SirajButton(dear.prayed, Icons.check_rounded, () {
              sirajKeeper.save(context, siraj.withDear(dear.copyWith(last: () => sirajNow)));
              Navigator.of(context).pop();
              showAppMessage(context, 'تقبّل الله منك', done: true);
            }),
            children: [
              if (own != null) ...[
                const SirajLabel('دعاؤك'),
                SirajWordsCard((text: own, source: '')),
              ],
              SirajLabel(switch (dear.wish) {
                Wish.parents => 'دعاء من القرآن',
                Wish.ill => 'أدعية مقترحة للمريض',
                Wish.any => 'دعاء يشمله مع المؤمنين',
              }),
              for (final words in proposedWords(dear)) SirajWordsCard(words),
              AppListCard(children: [
                AppListRow(icon: Icons.edit_rounded, color: AppColors.goldAccent,
                    title: own == null ? 'دعاء من عندك' : 'غيّر دعاءك', oneLine: true,
                    subtitle: 'تكتبه، ويأتيك في التذكير', onTap: () => changeWords(context, dear)),
              ]),
            ],
          );
        },
      );
}

/// Lets the reader write another supplication for [dear], or go back.
Future<void> changeWords(BuildContext context, Dear dear) async {
  final words = await askSirajWords(context, title: 'دعاء من عندك', hint: 'اكتب دعاءك',
      words: dear.words, without: 'ارجع للمقترح');
  if (words != null && context.mounted) {
    await sirajKeeper.save(context,
        sirajKeeper.value.withDear(dear.copyWith(words: () => words.isEmpty ? null : words)));
  }
}
