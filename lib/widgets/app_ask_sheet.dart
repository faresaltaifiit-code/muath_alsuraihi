import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../core/theme/app_theme.dart';
import 'app_design_widgets.dart';

/// Asks for one thing, tells in short lines what it means, and gives a clear
/// yes and a clear no. Closing it without an answer is a no.
Future<bool> showAppAskSheet(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String text,
  required List<(IconData, String)> points,
  required String yes,
  required String no,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (_) => _AppAskSheet(icon, title, text, points, yes, no),
    ) ??
    false;

class _AppAskSheet extends StatelessWidget {
  const _AppAskSheet(
    this.icon,
    this.title,
    this.text,
    this.points,
    this.yes,
    this.no,
  );

  final IconData icon;
  final String title, text, yes, no;
  final List<(IconData, String)> points;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tall = MediaQuery.sizeOf(context).height >= 700;
    final ink = dark ? Colors.white : AppColors.forestGreen;
    const label = TextStyle(
      fontFamily: 'Tajawal',
      fontSize: AppText.row,
      fontWeight: FontWeight.w700,
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, tall ? 28 : 16, 24, tall ? 20 : 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (tall) ...[
              Center(
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    color: AppColors.forestGreen,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(
                    dimension: 76,
                    child: Icon(icon, color: AppColors.softGold, size: 40),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: AppText.page,
                height: 1.5,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppText.row,
                height: 1.6,
                color: ink.withValues(alpha: .8),
              ),
            ),
            const SizedBox(height: 14),
            for (final (icon, text) in points)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    TintedIconTile(
                      icon: icon,
                      color: dark ? AppColors.softGold : AppColors.emerald,
                      size: 38,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        text,
                        style: TextStyle(
                          fontSize: AppText.row,
                          height: 1.4,
                          color: ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            SizedBox(height: tall ? 18 : 10),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.forestGreen,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 54),
                shape: const StadiumBorder(),
                textStyle: label,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(yes),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: ink,
                minimumSize: const Size(0, 54),
                shape: const StadiumBorder(),
                textStyle: label,
              ),
              onPressed: () => Navigator.pop(context, false),
              child: Text(no),
            ),
          ],
        ),
      ),
    );
  }
}
