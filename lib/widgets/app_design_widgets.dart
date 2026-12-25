import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../core/constants/app_colors.dart';

export 'app_layout.dart';

/// The same artwork used by the iOS home-screen icon.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 62});

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(size * .23),
        child: Image.asset(
          'assets/images/app-icon.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
}

class StarNumberBadge extends StatelessWidget {
  const StarNumberBadge({
    super.key,
    required this.number,
    this.size = 46,
    this.inverted = false,
    this.numberFontSize,
    this.numberFontFamily,
    this.child,
  });

  final int number;
  final double size;
  final bool inverted;
  final double? numberFontSize;
  final String? numberFontFamily;
  final Widget? child;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _EightPointStarPainter(
          color: inverted
              ? Colors.white.withValues(alpha: .18)
              : Theme.of(context).brightness == Brightness.dark
                  ? AppColors.darkSecondarySurface
                  : AppColors.lightSecondarySurface,
        ),
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child: child ??
                Text(
                  '$number',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: inverted
                            ? AppColors.softGold
                            : AppColors.goldAccent,
                        fontWeight: FontWeight.w700,
                        fontFamily: numberFontFamily ?? 'Amiri',
                        fontSize: numberFontSize ?? 15,
                      ),
                ),
          ),
        ),
      );
}

class TintedIconTile extends StatelessWidget {
  const TintedIconTile(
      {super.key,
      required this.icon,
      required this.color,
      this.size = 46,
      this.radius});

  final IconData icon;
  final Color color;
  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: .22),
          borderRadius:
              BorderRadius.circular(radius ?? (size == 46 ? 15 : size * .33)),
        ),
        child: Icon(icon, color: color, size: size * .56),
      );
}

class AppFilterChip extends StatelessWidget {
  const AppFilterChip(
      {super.key,
      required this.label,
      required this.selected,
      required this.onSelected,
      this.expanded = false});

  final String label;
  final bool selected;

  /// Takes the width it is given, with the label in the middle.
  final bool expanded;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onSelected,
          borderRadius: BorderRadius.circular(99),
          child: Container(
            padding: EdgeInsets.symmetric(
                horizontal: expanded ? 6 : 16, vertical: 8),
            alignment: expanded ? Alignment.center : null,
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.forestGreen
                  : Theme.of(context).colorScheme.surface,
              border: Border.all(
                  color: selected
                      ? AppColors.forestGreen
                      : Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: selected
                        ? AppColors.softGold
                        : Theme.of(context).textTheme.bodyMedium?.color,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  ),
            ),
          ),
        ),
      );
}

class _EightPointStarPainter extends CustomPainter {
  const _EightPointStarPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    const points = <Offset>[
      Offset(.50, .00),
      Offset(.62, .20),
      Offset(.85, .15),
      Offset(.80, .38),
      Offset(1.00, .50),
      Offset(.80, .62),
      Offset(.85, .85),
      Offset(.62, .80),
      Offset(.50, 1.00),
      Offset(.38, .80),
      Offset(.15, .85),
      Offset(.20, .62),
      Offset(.00, .50),
      Offset(.20, .38),
      Offset(.15, .15),
      Offset(.38, .20),
    ];
    for (var index = 0; index < points.length; index++) {
      final point =
          Offset(points[index].dx * size.width, points[index].dy * size.height);
      if (index == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_EightPointStarPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// The name of the app in Amiri with its damma resting just above the meem.
///
/// The font keeps every mark above the tallest letter, which leaves this one
/// far from its own. The word is drawn plain, and the mark alone is taken from
/// the vowelled word and drawn lower.
class AppNameText extends StatelessWidget {
  const AppNameText({super.key, required this.style, this.name = 'مُعين المسلم'});

  /// The name, or its first word alone inside a sentence.
  final String name;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final resolved = DefaultTextStyle.of(context).style.merge(style);
    final em = MediaQuery.textScalerOf(context).scale(resolved.fontSize ?? 25);
    Widget word(String text) => Text(text,
        style: style, maxLines: 1, softWrap: false,
        textDirection: TextDirection.rtl);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Stack(
        alignment: Alignment.topRight,
        clipBehavior: Clip.none,
        children: [
          ExcludeSemantics(child: word(name.replaceAll('\u064F', ''))),
          Transform.translate(
            offset: Offset(0, em * .34),
            child: ClipRect(clipper: _DammaClipper(em), child: word(name)),
          ),
        ],
      ),
    );
  }
}

class _DammaClipper extends CustomClipper<Rect> {
  const _DammaClipper(this.em);
  final double em;

  @override
  Rect getClip(Size size) {
    // Amiri reaches 1.124 em above the baseline and .634 em below it.
    final baseline = size.height * 1.124 / (1.124 + .634);
    return Rect.fromLTRB(
        size.width - em * .6, -em, size.width + em, baseline - em * .645);
  }

  @override
  bool shouldReclip(_DammaClipper oldClipper) => oldClipper.em != em;
}

/// A title that shrinks rather than being cut on a narrow phone.
class TileTitle extends StatelessWidget {
  const TileTitle(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          title,
          // Scaled down, never broken: a page measured beforehand would keep
          // room for a second line that is not there.
          softWrap: false,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: AppText.card),
        ),
      );
}

class TileProgressBar extends StatelessWidget {
  const TileProgressBar({super.key, required this.value, required this.color});
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: LinearProgressIndicator(
          value: value,
          minHeight: 5,
          color: color,
          backgroundColor: color.withValues(alpha: .12),
        ),
      );
}

/// The card every service of the app is opened from: its icon, and its words
/// beside it.
class SquareTile extends StatelessWidget {
  const SquareTile({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.progress,
    this.mihrab = false,
    this.low = false,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final double? progress;

  /// Draws the mihrab and its lantern, faint, in place of the corner star.
  final bool mihrab;

  /// No taller than its words, where the page gives it its height.
  final bool low;

  @override
  Widget build(BuildContext context) {
    // Half of the narrowest phone holds the words on two lines only.
    final narrow = MediaQuery.sizeOf(context).width < 350;
    final small = Theme.of(context)
        .textTheme
        .bodyMedium
        ?.copyWith(fontSize: AppText.small, height: 1.35);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            if (mihrab)
              PositionedDirectional(
                end: 8, bottom: -8, width: 44, height: 44,
                child: Opacity(
                    opacity: .32,
                    child: CustomPaint(painter: _MihrabPainter(color))),
              )
            else
              PositionedDirectional(
                  end: -30, bottom: -34, child: StarOrnament(color: color)),
            Container(
              constraints: BoxConstraints(
                  minHeight: low ? 66 : 80, minWidth: double.infinity),
              alignment: AlignmentDirectional.centerStart,
              padding: EdgeInsets.symmetric(
                  horizontal: narrow ? 10 : 12, vertical: low ? 5 : 10),
              child: Row(
                children: [
                  TintedIconTile(icon: icon, color: color, size: narrow ? 36 : 42),
                  SizedBox(width: narrow ? 8 : 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TileTitle(title),
                        if (narrow)
                          Text(subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: small)
                        else
                          // Drawn a little smaller to stay on its line; a
                          // name far too long is cut instead.
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                  maxWidth: MediaQuery.textScalerOf(context)
                                      .scale(150)),
                              child: Text(subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: small),
                            ),
                          ),
                        if (progress case final value?) ...[
                          const SizedBox(height: 7),
                          TileProgressBar(value: value, color: color),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Two squares side by side, or one above the other when the text is large.
class SquarePair extends StatelessWidget {
  const SquarePair(this.first, this.second, {super.key});
  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 280 ||
              MediaQuery.textScalerOf(context).scale(1) > 1.4) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [first, const SizedBox(height: 12), second],
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: first),
                const SizedBox(width: 12),
                Expanded(child: second),
              ],
            ),
          );
        },
      );
}

/// The green card that heads a page, with the star of the app behind it.
class GreenBanner extends StatelessWidget {
  const GreenBanner({super.key, required this.child, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  static const gradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [AppColors.emerald, AppColors.forestGreen],
  );

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: DecoratedBox(
          decoration: const BoxDecoration(gradient: gradient),
          child: Stack(
            children: [
              const PositionedDirectional(
                start: -60, top: -60,
                child: StarOrnament(color: Colors.white, size: 230),
              ),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      );
}

/// Three faint eight-point stars, one inside the other.
class StarOrnament extends StatelessWidget {
  const StarOrnament({super.key, required this.color, this.size = 96});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(
          size: Size.square(size),
          painter: _StarOrnamentPainter(color.withValues(alpha: .13)),
        ),
      );
}

class _StarOrnamentPainter extends CustomPainter {
  const _StarOrnamentPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * .012;
    final center = size.center(Offset.zero);
    for (final scale in const [.95, .6, .3]) {
      canvas.drawPath(
        Path()
          ..addPolygon([
            for (var i = 0; i < 16; i++)
              center +
                  Offset.fromDirection(i * math.pi / 8 - math.pi / 2,
                      size.width / 2 * scale * (i.isEven ? 1 : .74)),
          ], true),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_StarOrnamentPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// A mihrab with a hanging lantern, and the crescent beside it.
class _MihrabPainter extends CustomPainter {
  const _MihrabPainter(this.color);
  final Color color;

  Path _arch(double inset) {
    final left = 10 + inset, right = 110 - inset, top = 8 + inset * 1.25;
    final shoulder = 50 + inset * .3, curve = 36 + inset * .6;
    return Path()
      ..moveTo(left, 168)
      ..lineTo(left, 78)
      ..cubicTo(left, shoulder, 42 + inset * .25, curve, 60, top)
      ..cubicTo(78 - inset * .25, curve, right, shoulder, right, 78)
      ..lineTo(right, 168);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color;
    Paint line(double width, [double alpha = 1]) => Paint()
      ..color = color.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    canvas.save();
    canvas.scale(size.height / 170);
    final outer = _arch(0)..close();
    canvas.drawPath(outer, Paint()..color = color.withValues(alpha: .10));
    canvas.drawPath(outer, line(3.2));
    canvas.drawPath(_arch(9), line(1.8, .6));
    canvas.drawLine(const Offset(60, 20), const Offset(60, 64), line(2));
    canvas.drawPath(
        Path()
          ..addPolygon(const [
            Offset(52, 70), Offset(60, 62), Offset(68, 70),
            Offset(68, 88), Offset(60, 96), Offset(52, 88),
          ], true),
        fill);
    for (final star in const [
      Offset(36, 84), Offset(84, 78), Offset(80, 104), Offset(38, 110),
    ]) {
      canvas.drawCircle(star, 1.8, fill);
    }
    canvas.restore();
    final moon = Offset(size.width - 7, 9);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: moon, radius: 5.6)),
        Path()
          ..addOval(Rect.fromCircle(
              center: moon + const Offset(3.4, -2.4), radius: 4.6)),
      ),
      fill,
    );
  }

  @override
  bool shouldRepaint(_MihrabPainter oldDelegate) => oldDelegate.color != color;
}
