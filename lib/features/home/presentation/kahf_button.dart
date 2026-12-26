import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

/// The way to Surah al-Kahf, from the eve of Friday to its maghrib.
class KahfButton extends StatelessWidget {
  const KahfButton({super.key, required this.height, required this.onTap});
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final small = height < 46;
    return Center(
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        shape: const StadiumBorder(side: BorderSide(color: Color(0xFFD9B765), width: 1.3)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 20, end: 16),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.menu_book_rounded, size: small ? 20 : 23, color: AppColors.goldAccent),
                const SizedBox(width: 10),
                Flexible(child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('سورة الكهف', softWrap: false, style: text.titleSmall?.copyWith(
                          fontSize: small ? 13.5 : 15, height: 1.25, fontWeight: FontWeight.w700)),
                      // Its source is in «المزيد» with the others.
                      Text('نورٌ لك ما بين الجمعتين', softWrap: false, style: text.bodySmall?.copyWith(
                          fontSize: small ? 11.5 : 12.5, height: 1.3)),
                    ],
                  ),
                )),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right_rounded, size: 19, color: AppColors.goldAccent),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
