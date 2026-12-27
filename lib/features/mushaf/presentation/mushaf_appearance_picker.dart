import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../data/mushaf_appearance.dart';

Future<MushafAppearance?> showMushafAppearancePicker(
        BuildContext context, MushafAppearance selected) =>
    showModalBottomSheet<MushafAppearance>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('لون المصحف', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 14),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final item in mushafAvailableAppearances)
                Expanded(child: _ColourChoice(
                  item: item,
                  selected: item == normalizeMushafAppearance(selected),
                  onTap: () => Navigator.pop(context, item),
                )),
            ]),
          ]),
        ),
      ),
    );

/// One colour of the page as a circle, with its name under it.
class _ColourChoice extends StatelessWidget {
  const _ColourChoice({required this.item, required this.selected, required this.onTap});
  final MushafAppearance item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = mushafNightPalettes[item];
    final (icon, name) = switch (item) {
      MushafAppearance.daytime => (Icons.menu_book_rounded, 'الأصلي'),
      MushafAppearance.ivory || MushafAppearance.white => (Icons.wb_sunny_rounded, 'النهاري'),
      MushafAppearance.emerald || MushafAppearance.black => (Icons.nightlight_round, 'الليلي'),
    };
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                    width: 3, color: selected ? AppColors.goldAccent : Colors.transparent),
              ),
              child: Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette?.background ?? const Color(0xfff2ede1),
                  border: Border.all(color: theme.dividerColor),
                ),
                child: Icon(icon, size: 32, color: palette?.ink ?? const Color(0xff102a20)),
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(name, style: theme.textTheme.bodyLarge?.copyWith(
                  fontSize: AppText.row, fontWeight: selected ? FontWeight.w700 : null)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Half a sun and half a moon: the button that changes the colour of the page.
class DayNightSign extends StatelessWidget {
  const DayNightSign({super.key, required this.ink});

  /// The colour of the moon, as that of the other buttons.
  final Color ink;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: const Size.square(26), painter: _DayNightPainter(ink));
}

class _DayNightPainter extends CustomPainter {
  const _DayNightPainter(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero), radius = size.width * .30;
    final sun = Paint()..color = AppColors.goldAccent;
    canvas.drawArc(Rect.fromCircle(center: centre, radius: radius), -math.pi / 2, math.pi, true, sun);
    sun
      ..strokeWidth = size.width * .068
      ..strokeCap = StrokeCap.round;
    for (final angle in const [-1.2, -.6, 0.0, .6, 1.2]) {
      final way = Offset.fromDirection(angle);
      canvas.drawLine(centre + way * (radius + size.width * .1),
          centre + way * (radius + size.width * .17), sun);
    }
    canvas.clipRect(Rect.fromLTRB(0, 0, centre.dx - size.width * .04, size.height));
    final edge = radius + size.width * .04;
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: centre, radius: edge)),
        Path()..addOval(Rect.fromCircle(
            center: centre + Offset(radius * .42, -radius * .28), radius: radius * .78)),
      ),
      Paint()..color = ink,
    );
  }

  @override
  bool shouldRepaint(_DayNightPainter old) => old.ink != ink;
}
