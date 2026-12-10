import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../data/mushaf_ayah_geometry.dart';
import '../data/mushaf_marker_geometry.dart';
import '../data/mushaf_remote_manifest.dart';

/// Experimental candidate overlay. Readiness and semantic accuracy require iOS review.
class MushafAyahOverlay extends StatelessWidget {
  const MushafAyahOverlay({super.key, required this.page, required this.markers,
    required this.geometry, required this.ready, required this.child,
    this.readingBounds, this.surah, this.ayah, this.onSelect, this.dark = false});
  final int page;
  final Future<MushafMarkerGeometry> markers;
  final Future<MushafAyahGeometry> geometry;
  final bool ready;
  final Widget child;
  final Rect? readingBounds;
  final int? surah, ayah;
  final void Function(int surah, int ayah)? onSelect;
  final bool dark;

  @override
  Widget build(BuildContext context) => FutureBuilder<MushafMarkerGeometry>(
    future: markers,
    builder: (context, markerSnapshot) => FutureBuilder<MushafAyahGeometry>(
      future: geometry,
      builder: (context, verseSnapshot) => LayoutBuilder(builder: (context, constraints) {
        final markerPage = markerSnapshot.data?.pages[page];
        final versePage = verseSnapshot.data?.pages[page];
        final canRender = ready && constraints.hasBoundedWidth && constraints.hasBoundedHeight &&
            markerPage != null && versePage != null && markerPage.sha256 == versePage.sha256 &&
            mushafRemotePages[page]?.$4 == versePage.sha256 &&
            markerPage.media == versePage.media;
        if (!canRender) return child;
        final painter = _AyahPainter(markerPage, versePage, constraints.biggest,
            readingBounds, surah, ayah, dark);
        return Stack(fit: StackFit.expand, children: [
          child,
          if (onSelect != null)
            GestureDetector(
              behavior: HitTestBehavior.deferToChild,
              onTapUp: (event) {
                final selected = painter.hitVerse(event.localPosition);
                if (selected != null) onSelect!(selected.surah, selected.ayah);
              },
              child: CustomPaint(painter: painter),
            )
          else IgnorePointer(child: CustomPaint(painter: painter)),
        ]);
      }),
    ),
  );
}

class _AyahPainter extends CustomPainter {
  _AyahPainter(this.markers, this.page, this.size, this.readingBounds,
      this.surah, this.ayah, this.dark);
  final MushafMarkerPage markers;
  final MushafAyahPage page;
  final Size size;
  final Rect? readingBounds;
  final int? surah, ayah;
  final bool dark;

  late final ({double scale, Offset origin})? _transform = _makeTransform();
  late final Rect? _clip = _makeClip();
  final Map<MushafAyahShape, Path?> _paths = {};

  ({double scale, Offset origin})? _makeTransform() {
    for (final marker in markers.markers) {
      final projected = markers.project(marker, size, readingBounds: readingBounds);
      if (projected == null || marker.pdfRect.width <= 0) continue;
      final scale = projected.width / marker.pdfRect.width;
      return (scale: scale, origin: Offset(
        projected.left - marker.pdfRect.left * scale,
        projected.top - (markers.media.bottom - marker.pdfRect.bottom) * scale,
      ));
    }
    return null;
  }

  Path? _path(MushafAyahShape shape) => _paths.putIfAbsent(shape, () => _makePath(shape));

  Path? _makePath(MushafAyahShape shape) {
    final transform = _transform;
    if (transform == null) return null;
    final result = Path()..fillType = PathFillType.evenOdd;
    for (final polygon in shape.rings) {
      for (final ring in polygon) {
        for (var i = 0; i < ring.length; i++) {
          final p = transform.origin + ring[i] * transform.scale;
          if (i == 0) { result.moveTo(p.dx, p.dy); } else { result.lineTo(p.dx, p.dy); }
        }
        result.close();
      }
    }
    return result;
  }

  Rect? _makeClip() {
    final transform = _transform;
    if (transform == null) return null;
    final full = markers.art.inflate(2).intersect(markers.media);
    final requested = readingBounds?.intersect(full);
    final rect = readingBounds == null ? full :
      (markers.body ?? ((requested == null || requested.isEmpty) ? full : requested));
    if (rect.isEmpty) return null;
    final topLeft = transform.origin + Offset(rect.left, markers.media.bottom - rect.bottom) * transform.scale;
    return Rect.fromLTWH(topLeft.dx, topLeft.dy,
      math.max(0, rect.width * transform.scale), math.max(0, rect.height * transform.scale));
  }

  MushafAyahShape? _singleAt(Offset point) {
    final clip = _clip;
    if (clip == null || !clip.contains(point)) return null;
    MushafAyahShape? found;
    for (final verse in page.verses) {
      if (_path(verse)?.contains(point) ?? false) {
        if (found != null) return null;
        found = verse;
      }
    }
    return found;
  }

  MushafAyahShape? hitVerse(Offset point) {
    final center = _singleAt(point);
    if (center == null) return null;
    for (final delta in const [Offset(-.5, 0), Offset(.5, 0), Offset(0, -.5), Offset(0, .5)]) {
      if (!identical(center, _singleAt(point + delta))) return null;
    }
    return center;
  }

  @override
  bool? hitTest(Offset position) => hitVerse(position) != null;

  @override
  void paint(Canvas canvas, Size _) {
    final clip = _clip;
    if (clip == null) return;
    canvas.save();
    canvas.clipRect(clip);
    for (final verse in page.verses) {
      if (verse.surah != surah || verse.ayah != ayah) continue;
      final path = _path(verse);
      if (path != null) {
        canvas.drawPath(path, Paint()
          ..color = const Color(0xFFD9B859).withValues(alpha: .25)
          ..blendMode = dark ? BlendMode.screen : BlendMode.multiply);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AyahPainter old) =>
      old.markers != markers || old.page != page || old.size != size ||
      old.readingBounds != readingBounds || old.surah != surah ||
      old.ayah != ayah || old.dark != dark;
}
