import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../data/mushaf_books.dart';
import '../data/mushaf_side_marks.dart';

/// The one card that rises over a page of the Mushaf.
class MushafCard extends StatelessWidget {
  const MushafCard({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(12, 8, 12, 12)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.softGold.withValues(alpha: dark ? .35 : 1), width: 1.2),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: .16), blurRadius: 20, offset: const Offset(0, 6)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// The number of the ayah, its surah, and the way out.
class MushafAyahHeader extends StatelessWidget {
  const MushafAyahHeader({super.key, required this.surah, required this.ayah, required this.onClose});
  final String surah;
  final int ayah;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(children: [
      Semantics(
        label: 'الآية $ayah',
        excludeSemantics: true,
        child: Container(
          width: 42,
          height: 42,
          padding: const EdgeInsets.all(6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(colors: [AppColors.emerald, AppColors.forestGreen]),
            border: Border.all(color: AppColors.softGold, width: 2),
          ),
          child: FittedBox(
            child: Text(arabicDigits(ayah), style: const TextStyle(
                fontFamily: 'Amiri', fontSize: 20, height: 1.1,
                fontWeight: FontWeight.w700, color: Colors.white)),
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text('سورة $surah', maxLines: 1, overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(
                fontFamily: 'Amiri', fontSize: 22, height: 1.4,
                fontWeight: FontWeight.w700, color: theme.colorScheme.onSurface)),
      ),
      IconButton(
          tooltip: 'إغلاق',
          color: theme.hintColor,
          onPressed: onClose,
          icon: const Icon(Icons.close_rounded)),
    ]);
  }
}

/// The meaning of the shaded word that was tapped.
class MushafMeaningCard extends StatelessWidget {
  const MushafMeaningCard({super.key, required this.word, required this.onClose});
  final MushafWordMeaning word;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return MushafCard(
      key: const ValueKey('mushaf-meaning-card'),
      padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 6, 14),
      child: Semantics(
        liveRegion: true,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.menu_book_rounded, size: 26, color: dark ? AppColors.softGold : AppColors.goldAccent),
            const SizedBox(width: 12),
            Expanded(child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(word.word, style: TextStyle(
                  fontFamily: 'Amiri', fontSize: 25, height: 1.6, fontWeight: FontWeight.w700,
                  color: dark ? AppColors.softGold : AppColors.forestGreen)),
            )),
            IconButton(
                tooltip: 'إغلاق',
                color: theme.hintColor,
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded)),
          ]),
          Flexible(child: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.only(end: 10),
            child: SizedBox(width: double.infinity, child: Text(word.meaning,
                style: theme.textTheme.bodyLarge?.copyWith(
                    fontSize: 18, height: 1.6, color: theme.colorScheme.onSurface))),
          )),
        ]),
      ),
    );
  }
}
