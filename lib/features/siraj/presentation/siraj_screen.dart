import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../../widgets/app_signs.dart';
import 'departed_screen.dart';
import 'gold_tree.dart';
import 'lamp.dart';
import 'siraj_card.dart';
import 'siraj_parts.dart';
import 'tree_screen.dart';
import 'unseen_screen.dart';

/// «سِراج الودّ»: who is reached, who is prayed for in absence, and who has died.
class SirajScreen extends StatelessWidget {
  const SirajScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final short = sirajShort(context), dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    Widget part(Widget icon, Color color, String title, String line, Widget page) => Padding(
          padding: EdgeInsets.only(bottom: short ? 8 : 14),
          child: Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)),
              child: Stack(children: [
                CornerStar(color: color),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: short ? 9 : 19),
                  child: Row(children: [
                    Container(
                      width: 54, height: 54, alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: color.withValues(alpha: .17), borderRadius: BorderRadius.circular(16)),
                      child: icon,
                    ),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: text.titleMedium?.copyWith(fontSize: short ? 19 : 22, height: 1.4)),
                      Text(line, style: text.bodyMedium?.copyWith(fontSize: AppText.body)),
                    ])),
                    const AppChevron(),
                  ]),
                ),
              ]),
            ),
          ),
        );
    return SirajPage(title: sirajTitleWords, children: [
      Card(
        margin: EdgeInsets.only(bottom: short ? 10 : 20),
        clipBehavior: Clip.antiAlias,
        child: NavyNight(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: short ? 8 : 16, horizontal: 10),
            child: Column(children: [
              GoldTreeView(size: short ? 120 : 215),
              const SizedBox(height: 8),
              FittedBox(fit: BoxFit.scaleDown, child: Text(sirajLine, style: sirajTitle(20, sirajCream))),
            ]),
          ),
        ),
      ),
      part(const Icon(Icons.eco_rounded, color: AppColors.emerald, size: 30), AppColors.emerald,
          treeTitle, 'تصلهم', const TreeScreen()),
      part(const AppSignView(AppSign.hands, size: 34, color: AppColors.goldAccent), AppColors.goldAccent,
          unseenTitle, 'تدعو لهم ولا يعلمون', const UnseenScreen()),
      part(LampSign(color: dark ? AppColors.softGold : sirajNavy), dark ? AppColors.softGold : sirajNavy,
          departedTitle, 'لا ينقطع برّك بهم', const DepartedScreen()),
    ]);
  }
}
