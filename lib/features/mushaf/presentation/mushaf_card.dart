import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_colors.dart';
import '../data/mushaf_books.dart';
import '../data/mushaf_side_marks.dart';
import '../data/mushaf_tajweed.dart';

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
                fontFamily: AppFonts.title, fontSize: 20, height: 1.1,
                fontWeight: FontWeight.w700, color: Colors.white)),
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text('سورة $surah', maxLines: 1, overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(
                fontFamily: AppFonts.title, fontSize: 22, height: 1.4,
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
                  fontFamily: AppFonts.sacred, fontSize: 25, height: 1.6, fontWeight: FontWeight.w700,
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

/// What each colour of tajweed says: first the letters that are not
/// pronounced, then the colours of those that are.
class MushafTajweedCard extends StatelessWidget {
  const MushafTajweedCard({super.key, required this.darkPage, required this.onClose});

  /// The colours are shown as they are on the page behind the card.
  final bool darkPage;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final title = dark ? AppColors.softGold : AppColors.forestGreen;
    final small = theme.textTheme.bodyMedium?.copyWith(
        fontSize: 14, height: 1.4, color: theme.colorScheme.onSurface);
    Widget dot(MushafTajweedRule rule, double size) => Container(
        width: size, height: size,
        decoration: BoxDecoration(
            shape: BoxShape.circle, color: darkPage ? rule.onDark : rule.onLight));
    const silent = MushafTajweedRule.silent;
    return MushafCard(
      key: const ValueKey('mushaf-tajweed-card'),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const SizedBox(width: 6),
            Expanded(child: Text('معاني الألوان', style: TextStyle(
                fontFamily: AppFonts.title, fontSize: 21, height: 1.4,
                fontWeight: FontWeight.w700, color: title))),
            IconButton(
                tooltip: 'إغلاق',
                color: theme.hintColor,
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded)),
          ]),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: silent.onLight.withValues(alpha: .16),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: silent.onLight.withValues(alpha: .6)),
            ),
            child: Row(children: [
              dot(silent, 22),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(silent.label, style: TextStyle(
                    fontSize: 17, height: 1.4, fontWeight: FontWeight.w700, color: title)),
                Text('عند الوصل، أو يُدغم في الحرف الذي بعده', style: small),
              ])),
            ]),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text('وباقي الألوان تُنطق، ولكل لون حكمه:', style: small),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, box) => Wrap(runSpacing: 9, children: [
            for (final rule in MushafTajweedRule.values.skip(1))
              SizedBox(
                width: box.maxWidth / (box.maxWidth > 480 ? 4 : 2),
                child: Row(children: [
                  const SizedBox(width: 6),
                  dot(rule, 16),
                  const SizedBox(width: 9),
                  Expanded(child: Text(rule.label, style: small?.copyWith(fontSize: 15, height: 1.3))),
                ]),
              ),
          ])),
          const SizedBox(height: 4),
        ]),
      ),
    );
  }
}
