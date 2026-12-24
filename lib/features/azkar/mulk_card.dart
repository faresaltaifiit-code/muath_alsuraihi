import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/recitations_provider.dart';
import '../../widgets/app_design_widgets.dart';
import '../mushaf/data/surah_read_request.dart';
import '../player/presentation/player_screen.dart';

/// Reminds of surah al-Mulk above the adhkar of sleep, to read or to hear.
/// Its words are those of the hadith in Sunan Abi Dawud 1400.
class MulkCard extends StatelessWidget {
  const MulkCard({super.key});

  static const surah = 67, page = 562;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final narrow = MediaQuery.sizeOf(context).width < 350;
    final recitation = context.watch<RecitationsProvider?>()?.surahs
        .where((item) => item.number == surah && item.available).firstOrNull;

    Widget line(String text, TextStyle? style) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(text, softWrap: false, style: style));
    Widget button(String text, VoidCallback onTap) => Padding(
      padding: const EdgeInsetsDirectional.only(start: 6),
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.softGold,
          foregroundColor: AppColors.forestGreen,
          minimumSize: const Size(52, 38),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: const StadiumBorder()),
        onPressed: onTap,
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700))));

    // Large text stays readable here without squeezing the buttons.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: GreenBanner(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 10, 4),
        child: Row(children: [
          if (!narrow) ...[
            const TintedIconTile(icon: Icons.nights_stay_rounded, color: AppColors.softGold, size: 38),
            const SizedBox(width: 10),
          ],
          Expanded(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              line('سورة الملك قبل النوم', theme.titleMedium?.copyWith(
                  fontSize: 18, height: 1.4, color: Colors.white)),
              line('تشفع لصاحبها حتى يُغفر له', theme.bodyMedium?.copyWith(
                  fontSize: AppText.small, color: AppColors.softGold)),
            ])),
          button('اقرأ', () => surahReadRequest.value = page),
          if (recitation != null)
            button('استمع', () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PlayerScreen(surah: recitation)))),
        ])),
    );
  }
}
