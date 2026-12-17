import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../data/mushaf_side_marks.dart';

/// What can be done with the ayah whose number was tapped.
class MushafAyahBar extends StatelessWidget {
  const MushafAyahBar({
    super.key,
    required this.surah,
    required this.ayah,
    required this.onMark,
    required this.onClose,
    this.onListen,
    this.onRepeat,
    this.onRecite,
  });

  final String surah;
  final int ayah;
  final VoidCallback onMark, onClose;
  final VoidCallback? onListen, onRepeat, onRecite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = dark ? AppColors.softGold : AppColors.forestGreen;

    Widget action(IconData icon, String label, VoidCallback onTap) => Expanded(
      child: Material(
        color: AppColors.emerald.withValues(alpha: dark ? .24 : .11),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 24, color: accent),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 14, fontWeight: FontWeight.w700, color: accent)),
              ),
            ]),
          ),
        ),
      ),
    );

    return Container(
      key: const ValueKey('mushaf-ayah-bar'),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.softGold.withValues(alpha: dark ? .35 : 1), width: 1.2),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: .16), blurRadius: 20, offset: const Offset(0, 6)),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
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
        ]),
        const SizedBox(height: 8),
        Row(children: [
          if (onListen case final listen?) ...[
            action(Icons.headphones_rounded, 'استمع من هنا', listen),
            const SizedBox(width: 8),
          ],
          if (onRecite case final recite?) ...[
            action(Icons.mic_none_rounded, 'سمّع من هنا', recite),
            const SizedBox(width: 8),
          ],
          if (onRepeat case final repeat?) ...[
            action(Icons.repeat_rounded, 'كرّر للحفظ', repeat),
            const SizedBox(width: 8),
          ],
          action(Icons.bookmark_add_outlined, 'ضع فاصل', onMark),
        ]),
      ]),
    );
  }
}
