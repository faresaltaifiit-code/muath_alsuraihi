import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../data/dear.dart';
import 'gold_tree.dart' show drawLeaf;

/// The colours of a branch that waits, whose time is near, and that is green.
const leafTones = {
  Leaves.waiting: [Color(0xFFD9CFA9), Color(0xFFC9BE93), Color(0xFFE4DBBB)],
  Leaves.soon: [Color(0xFF9DB58A), Color(0xFF86A377), Color(0xFFB4C79F)],
  Leaves.green: [AppColors.emerald, Color(0xFF1F6E59), Color(0xFF4FAE8F)],
};

/// Where a branch ends, the reach of its leaves for a tree 357 wide, and where
/// it leaves the trunk.
typedef _Place = ({double x, double y, double reach, double from});

const _few = <_Place>[
  (x: .30, y: .60, reach: 46, from: .66), (x: .71, y: .585, reach: 46, from: .62),
  (x: .16, y: .36, reach: 42, from: .50), (x: .85, y: .35, reach: 42, from: .47),
  (x: .505, y: .335, reach: 42, from: .44), (x: .32, y: .15, reach: 42, from: .34),
  (x: .69, y: .135, reach: 42, from: .33),
];
const _many = <_Place>[
  (x: .17, y: .67, reach: 32, from: .72), (x: .83, y: .66, reach: 32, from: .70),
  (x: .36, y: .55, reach: 32, from: .62), (x: .67, y: .53, reach: 32, from: .60),
  (x: .15, y: .43, reach: 32, from: .54), (x: .86, y: .41, reach: 32, from: .52),
  (x: .37, y: .31, reach: 32, from: .42), (x: .66, y: .29, reach: 32, from: .40),
  (x: .15, y: .19, reach: 32, from: .36), (x: .86, y: .17, reach: 32, from: .34),
  (x: .38, y: .085, reach: 32, from: .28), (x: .65, y: .07, reach: 32, from: .27),
];

/// The family as a tree: a branch for each, that greens when they are reached.
class KinTree extends StatelessWidget {
  const KinTree({super.key, required this.kin, required this.now, required this.onTap, this.healed});
  final List<Dear> kin;
  final DateTime now;
  final ValueChanged<Dear> onTap;

  /// The one just reached, in a light of its own.
  final int? healed;

  @override
  Widget build(BuildContext context) {
    final places = kin.length > _few.length ? _many : _few;
    return LayoutBuilder(builder: (context, box) {
      final size = box.biggest;
      final scale = math.min(size.width / 357, size.height / 470).clamp(.5, 1.25);
      return Stack(children: [
        Positioned.fill(child: RepaintBoundary(
          child: TweenAnimationBuilder<double>(
            key: ValueKey(healed),
            tween: Tween(begin: healed == null ? 1 : 0, end: 1),
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 1600),
            curve: Curves.easeInOut,
            builder: (_, grown, _) => CustomPaint(painter: _TreePainter(
              kin: kin, places: places, scale: scale, grown: grown, healed: healed,
              leaves: [for (final dear in kin) leavesOf(dear, now)],
              paper: Theme.of(context).colorScheme.surface,
              ink: Theme.of(context).brightness == Brightness.dark ? AppColors.softGold : AppColors.forestGreen,
              edge: Theme.of(context).dividerColor,
              font: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15).scale(13.5) * scale.clamp(.85, 1.1),
            )),
          ),
        )),
        for (final (index, dear) in kin.indexed)
          Positioned.fromRect(
            rect: Rect.fromCenter(
              center: Offset(size.width * places[index].x, size.height * places[index].y + places[index].reach * scale * .15),
              width: math.max(48, places[index].reach * scale * 2),
              height: math.max(48, places[index].reach * scale * 2),
            ),
            child: Semantics(
              button: true,
              label: '${dear.title}، ${leafWords(leavesOf(dear, now))}',
              child: GestureDetector(
                key: ValueKey('kin-${dear.slot}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(dear),
              ),
            ),
          ),
      ]);
    });
  }
}

String leafWords(Leaves leaves) => switch (leaves) {
      Leaves.green => 'موصول',
      Leaves.soon => 'قرب موعده',
      Leaves.waiting => 'ينتظرك',
    };

class _TreePainter extends CustomPainter {
  const _TreePainter({required this.kin, required this.places, required this.scale, required this.grown,
      required this.healed, required this.leaves, required this.paper, required this.ink, required this.edge, required this.font});
  final List<Dear> kin;
  final List<_Place> places;
  final List<Leaves> leaves;
  final double scale, grown, font;
  final int? healed;
  final Color paper, ink, edge;

  /// A limb that narrows from [thick] to [thin].
  static void _limb(Canvas canvas, Offset a, Offset b, Offset c, Offset d, double thick, double thin) {
    final bark = Paint()..color = const Color(0xFF7A5C38), light = Paint()..color = const Color(0x33E9D7B1);
    for (var i = 0; i <= 90; i++) {
      final t = i / 90, u = 1 - t;
      final at = a * (u * u * u) + b * (3 * u * u * t) + c * (3 * u * t * t) + d * (t * t * t);
      final half = (thick + (thin - thick) * math.pow(t, .8)) / 2;
      canvas
        ..drawCircle(at, half, bark)
        ..drawCircle(at + Offset(half * .3, -half * .1), half * .5, light);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, s = scale, foot = Offset(w * .5, h * .93);
    final glow = Rect.fromCircle(center: Offset(w / 2, h * .42), radius: w * .56);
    canvas.drawCircle(glow.center, w * .56, Paint()
      ..shader = const RadialGradient(colors: [Color(0x40E9D7B1), Color(0x00E9D7B1)]).createShader(glow));
    canvas.drawPath(
        Path()
          ..moveTo(0, h)
          ..lineTo(0, h * .95)
          ..quadraticBezierTo(w / 2, h * .87, w, h * .95)
          ..lineTo(w, h)
          ..close(),
        Paint()
          ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [AppColors.emerald, AppColors.forestGreen]).createShader(Rect.fromLTWH(0, h * .87, w, h * .13)));
    for (final side in const [-1.0, 1.0]) {
      _limb(canvas, foot + Offset(side * 4, -14) * s, foot + Offset(side * 14, -4) * s,
          foot + Offset(side * 24, 2) * s, foot + Offset(side * 42, 6) * s, 15 * s, 3 * s);
    }
    Offset trunk(double y) => Offset(w * (.5 + .012 * math.sin(y * 9)), h * y);
    // An empty tree has five pale branches, for whoever is planted first.
    final shown = places.take(kin.isEmpty ? 5 : kin.length);
    final top = math.min(.55, shown.map((place) => place.from).reduce(math.min) - .03);
    _limb(canvas, foot, trunk(.72), trunk(math.max(.55, top)), trunk(top), 31 * s, 7 * s);
    for (final place in shown) {
      final from = trunk(place.from), to = Offset(w * place.x, h * place.y);
      _limb(canvas, from, Offset(from.dx + (to.dx - from.dx) * .45, from.dy - (from.dy - to.dy) * .05),
          Offset(to.dx, to.dy + (from.dy - to.dy) * .35 + 10 * s), to + Offset(0, 8 * s),
          (place.y > .5 ? 11 : place.from < .4 ? 6 : 8) * s, 3 * s);
    }
    if (kin.isEmpty) {
      for (final (index, place) in shown.indexed) {
        _crown(canvas, Offset(w * place.x, h * place.y), place.reach * s, Leaves.waiting, index, count: 46);
      }
    }
    for (final (index, dear) in kin.indexed) {
      final place = places[index], reach = place.reach * s, state = leaves[index];
      final at = Offset(w * place.x, h * place.y), now = dear.slot == healed;
      if (now) {
        final light = Rect.fromCircle(center: at, radius: reach * 1.75);
        canvas.drawCircle(at, reach * 1.75, Paint()
          ..shader = RadialGradient(colors: [
            const Color(0xFFF3D58C).withValues(alpha: .53 * grown), const Color(0x00F3D58C),
          ]).createShader(light));
      }
      _crown(canvas, at, reach, state, index, greening: now ? grown : null);
      final name = TextPainter(
        textDirection: TextDirection.rtl,
        maxLines: 1,
        ellipsis: '…',
        text: TextSpan(text: dear.title, style: TextStyle(
            fontFamily: AppFonts.text, fontFamilyFallback: const [AppFonts.sacred],
            fontSize: font, height: 1.35, fontWeight: FontWeight.w700, color: ink)),
      )..layout(maxWidth: places.length > 7 ? w * .27 - 24 : w * .29);
      final half = (name.width + 20) / 2;
      final label = RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: Offset(at.dx.clamp(half + 2, w - half - 2), at.dy + reach * .62),
              width: half * 2, height: name.height + 6),
          const Radius.circular(99));
      canvas
        ..drawRRect(label, Paint()..color = paper)
        ..drawRRect(label, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = edge);
      name.paint(canvas, Offset(label.center.dx - name.width / 2, label.center.dy - name.height / 2));
      name.dispose();
    }
  }

  /// The leaves about [at]. [greening] is how far it has come from waiting.
  void _crown(Canvas canvas, Offset at, double reach, Leaves state, int seed, {double? greening, int? count}) {
    final random = math.Random(40 + seed), s = scale;
    final many = count ?? switch (state) { Leaves.waiting => 36, Leaves.soon => 58, Leaves.green => 78 };
    for (var leaf = 0; leaf < many; leaf++) {
      final way = random.nextDouble() * math.pi * 2, far = math.sqrt(random.nextDouble()) * reach * .8;
      final tone = random.nextInt(3);
      final spot = at + Offset(math.cos(way) * (far * 1.2 - 9 * s), math.sin(way) * (far * .95 - 9 * s));
      final turned = way + (random.nextDouble() - .5) * 1.1, long = (14 + random.nextDouble() * 8) * s;
      var color = leafTones[state]![tone];
      if (greening != null) {
        // Those it had are greened, and the rest grow.
        if (leaf >= 36 && greening < leaf / many) continue;
        color = Color.lerp(leafTones[Leaves.waiting]![tone], color, greening)!;
      }
      drawLeaf(canvas, spot, turned, long, color, veined: true);
    }
  }

  @override
  bool shouldRepaint(_TreePainter old) =>
      old.grown != grown || old.kin != kin || old.scale != scale || old.paper != paper || old.font != font || old.healed != healed;
}
