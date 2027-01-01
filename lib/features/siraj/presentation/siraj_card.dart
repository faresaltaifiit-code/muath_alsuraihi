import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import 'gold_tree.dart';
import 'siraj_screen.dart';

const sirajTitleWords = 'سِراج الودّ', sirajLine = 'نورٌ يصل من تحب، حاضراً وغائباً وراحلاً';

/// The way to «سِراج الودّ» from Home, under its golden tree.
class SirajCard extends StatelessWidget {
  const SirajCard({super.key, required this.height});

  /// The least height of the card.
  final double height;

  @override
  Widget build(BuildContext context) {
    final small = height < 74 || MediaQuery.sizeOf(context).width < 350;
    return Card(
      key: const ValueKey('siraj-card'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: NavyNight(
        child: InkWell(
          onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SirajScreen())),
          child: Container(
            constraints: BoxConstraints(minHeight: height, minWidth: double.infinity),
            padding: EdgeInsetsDirectional.only(
                start: small ? 10 : 11, end: small ? 10 : 16, top: 4, bottom: 4),
            child: Row(children: [
              GoldTreeView(size: small ? 52 : 68),
              SizedBox(width: small ? 9 : 11),
              Expanded(child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(sirajTitleWords, softWrap: false, style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontSize: small ? 21 : 24, height: small ? 1.35 : 1.45, color: sirajCream)),
                  Text(sirajLine, softWrap: false, style: TextStyle(
                      fontSize: small ? AppText.small : AppText.body, height: 1.35, color: AppColors.softGold)),
                ]),
              )),
            ]),
          ),
        ),
      ),
    );
  }
}
