import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../core/theme/app_theme.dart';
import 'app_design_widgets.dart';

/// Asks for one thing, tells in short lines what it means, and gives a clear
/// yes and a clear no. Closing it without an answer is a no. Without [no] it
/// only leads on to the questions of the phone, and has the one button.
Future<bool> showAppAskSheet(
  BuildContext context, {
  IconData? icon,
  required String title,
  required String text,
  List<(IconData, String)> points = const [],
  List<Widget> rows = const [],
  required String yes,
  String? no,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      isDismissible: no != null,
      enableDrag: no != null,
      builder: (_) => PopScope(
        canPop: no != null,
        child: _AppAskSheet(icon, title, text, points, rows, yes, no),
      ),
    ) ??
    false;

class _AppAskSheet extends StatelessWidget {
  const _AppAskSheet(
    this.icon,
    this.title,
    this.text,
    this.points,
    this.rows,
    this.yes,
    this.no,
  );

  /// The logo of the app stands in its place when there is none.
  final IconData? icon;
  final String title, text, yes;
  final String? no;
  final List<Widget> rows;
  final List<(IconData, String)> points;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tall = MediaQuery.sizeOf(context).height >= 700;
    final ink = dark ? Colors.white : AppColors.forestGreen;
    const label = TextStyle(
      fontFamily: AppFonts.text,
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
                child: icon == null
                    ? const BrandMark(size: 80)
                    : DecoratedBox(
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
                fontFamily: AppFonts.title,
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
            ...rows,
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
            if (no case final no?) ...[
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
          ],
        ),
      ),
    );
  }
}
