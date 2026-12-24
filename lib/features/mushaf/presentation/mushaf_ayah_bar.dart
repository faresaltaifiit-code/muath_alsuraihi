import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import 'mushaf_card.dart';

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
    this.tafsir,
    this.onTafsir,
  });

  final String surah;
  final int ayah;
  final VoidCallback onMark, onClose;
  final VoidCallback? onListen, onRepeat, onRecite, onTafsir;

  /// The explanation of the ayah. Its first lines are shown here.
  final String? tafsir;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = dark ? AppColors.softGold : AppColors.forestGreen;

    final more = dark ? AppColors.softGold : AppColors.goldAccent;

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

    final height = MediaQuery.sizeOf(context).height;

    return MushafCard(
      key: const ValueKey('mushaf-ayah-bar'),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        MushafAyahHeader(surah: surah, ayah: ayah, onClose: onClose),
        if (tafsir case final text?) ...[
          const SizedBox(height: 6),
          Material(
            color: dark ? AppColors.softGold.withValues(alpha: .1) : const Color(0xFFFBF5E6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: AppColors.softGold.withValues(alpha: dark ? .35 : 1)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTafsir,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (height >= 500)
                    Text('تفسير الآية', style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 15, fontWeight: FontWeight.w700, color: accent)),
                  Text(text,
                      maxLines: height < 500 ? 1 : height < 700 ? 2 : 4,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 15, height: 1.6, color: theme.colorScheme.onSurface)),
                  const SizedBox(height: 3),
                  Row(children: [
                    Flexible(child: Text('اقرأ التفسير كامل', style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 14, fontWeight: FontWeight.w700, color: more))),
                    Icon(Icons.chevron_right_rounded, size: 20, color: more),
                  ]),
                ]),
              ),
            ),
          ),
        ],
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
