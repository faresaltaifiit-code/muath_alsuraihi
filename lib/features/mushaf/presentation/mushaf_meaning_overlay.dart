import 'package:flutter/material.dart';
import 'package:mushaf_vector_view/mushaf_vector_view.dart';

import '../data/mushaf_books.dart';
import '../data/mushaf_marker_geometry.dart';
import '../data/mushaf_remote_manifest.dart';
import 'mushaf_review_overlay.dart';

/// Shades the unusual words of a page, and tells which one was tapped.
class MushafMeaningOverlay extends StatefulWidget {
  const MushafMeaningOverlay({
    super.key,
    required this.page,
    required this.markerPage,
    required this.words,
    required this.child,
    this.readingBounds,
    this.opened,
    this.onTap,
    this.dark = false,
    this.cutInk,
    this.inkLoader,
  });

  final int page;
  final MushafMarkerPage? markerPage;

  /// None while the meanings are switched off.
  final List<MushafWordMeaning> words;
  final Rect? readingBounds;

  /// The word whose meaning is on the screen.
  final MushafWordMeaning? opened;

  /// The word, and where it is on the screen.
  final void Function(MushafWordMeaning word, Rect place)? onTap;
  final bool dark;
  final Widget child;

  /// Whether the letters are cut out of the colour. By itself this follows how
  /// the pages are drawn.
  @visibleForTesting
  final bool? cutInk;
  @visibleForTesting
  final Future<MushafReviewPageGeometry?> Function(int page)? inkLoader;

  @override
  State<MushafMeaningOverlay> createState() => _MushafMeaningOverlayState();
}

class _MushafMeaningOverlayState extends State<MushafMeaningOverlay> {
  /// An iPhone that cannot make pictures of the pages has them drawn by the
  /// system, below everything of the app. A colour cannot pass behind their
  /// letters then, so the letters are cut out of it instead.
  bool get _cutsInk => widget.cutInk ?? MushafVectorView.belowApp;

  bool _asked = false, _answered = false;
  MushafReviewPageGeometry? _ink;

  void _loadInk() {
    if (!_cutsInk || _asked || widget.words.isEmpty) return;
    _asked = true;
    final load = widget.inkLoader ?? ExperimentalReviewGeometryStore.instance.load;
    load(widget.page).then((ink) {
      if (!mounted) return;
      setState(() {
        _answered = true;
        if (ink?.sourceHash == mushafRemotePages[widget.page]?.$4) _ink = ink;
      });
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
        _loadInk();
        final marker = widget.markerPage;
        // The colour waits for the letters, or they would change before the eye.
        final ready = marker != null && widget.words.isNotEmpty &&
            constraints.hasBoundedWidth && constraints.hasBoundedHeight &&
            (!_cutsInk || _answered);
        final painter = !ready ? null : _MeaningPainter(marker, widget.words, constraints.biggest,
            widget.readingBounds, widget.opened, widget.dark, _ink);
        // The page keeps its place in the tree. Moving it would draw it again.
        return Stack(fit: StackFit.expand, children: [
          widget.child,
          if (painter != null) Positioned.fill(child: GestureDetector(
            behavior: HitTestBehavior.deferToChild,
            onTapUp: widget.onTap == null ? null : (event) {
              final word = painter.at(event.localPosition);
              final box = context.findRenderObject();
              if (word == null || box is! RenderBox) return;
              final place = painter.placeOf(word)
                  .reduce((all, part) => all.expandToInclude(part));
              widget.onTap!(word, box.localToGlobal(place.topLeft) & place.size);
            },
            child: CustomPaint(painter: painter),
          )),
        ]);
      });
}

class _MeaningPainter extends CustomPainter {
  _MeaningPainter(this.marker, this.words, this.size, this.bounds, this.opened, this.dark, this.ink);
  final MushafMarkerPage marker;
  final List<MushafWordMeaning> words;
  final Size size;
  final Rect? bounds;
  final MushafWordMeaning? opened;
  final bool dark;
  final MushafReviewPageGeometry? ink;

  late final MushafPlacement? _place = marker.placement(size, readingBounds: bounds);

  late final Map<MushafWordMeaning, List<Rect>> _places = {
    if (_place case final place?)
      for (final word in words)
        word: [
          for (final box in word.boxes)
            (place.origin + box.topLeft * place.scale & box.size * place.scale)
                .translate(0, place.shiftAt(box.center))
                .inflate(1),
        ],
  };

  List<Rect> placeOf(MushafWordMeaning word) => _places[word]!;

  /// The word under the finger, which is wider than a short word.
  MushafWordMeaning? at(Offset point) {
    MushafWordMeaning? found;
    var nearest = 6.0;
    for (final MapEntry(key: word, value: parts) in _places.entries) {
      for (final part in parts) {
        final away = (point - Offset(point.dx.clamp(part.left, part.right),
            point.dy.clamp(part.top, part.bottom))).distance;
        if (away < nearest) {
          nearest = away;
          found = word;
        }
      }
    }
    return found;
  }

  @override
  bool? hitTest(Offset position) => at(position) != null;

  @override
  void paint(Canvas canvas, Size _) {
    final shades = [
      for (final MapEntry(key: word, value: parts) in _places.entries)
        for (final part in parts) (part, identical(word, opened)),
    ];
    if (shades.isEmpty) return;
    final all = shades.map((shade) => shade.$1).reduce((a, b) => a.expandToInclude(b));
    final letters = ink;
    if (letters != null) canvas.saveLayer(all, Paint());
    // One shape for all, or two neighbours would be darker where they meet.
    for (final open in const [false, true]) {
      final shape = Path();
      for (final (place, isOpen) in shades) {
        if (isOpen == open) shape.addRRect(RRect.fromRectAndRadius(place, const Radius.circular(6)));
      }
      canvas.drawPath(
          shape,
          Paint()
            ..color = open
                ? Color.fromRGBO(238, 178, 39, dark ? .5 : .6)
                : Color.fromRGBO(243, 195, 76, dark ? .3 : .42)
            ..blendMode = dark ? BlendMode.screen : BlendMode.multiply);
    }
    if (letters == null) return;
    final place = _place!;
    final erase = Paint()..blendMode = BlendMode.dstOut;
    for (final word in letters.words) {
      final box = word.path.getBounds();
      final origin = place.origin.translate(0, place.shiftAt(box.center));
      final drawn = origin + box.topLeft * place.scale & box.size * place.scale;
      if (!shades.any((shade) => shade.$1.overlaps(drawn))) continue;
      canvas.save();
      canvas.translate(origin.dx, origin.dy);
      canvas.scale(place.scale);
      canvas.drawPath(word.path, erase);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MeaningPainter old) =>
      old.marker != marker || !identical(old.words, words) || old.size != size ||
      old.bounds != bounds || old.opened != opened || old.dark != dark || old.ink != ink;
}
