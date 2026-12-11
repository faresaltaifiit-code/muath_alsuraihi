import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:crypto/crypto.dart';
import '../data/mushaf_marker_geometry.dart';
import '../data/mushaf_remote_manifest.dart';
import '../data/mushaf_review_marks.dart';

/// All paths are in PDF coordinates measured from the media box's top left.
/// Experimental paths that passed the geometric comparison, not final review.
class MushafReviewWordGeometry {
  const MushafReviewWordGeometry({required this.surah, required this.verse,
    required this.word, required this.path, required this.verified});
  final int surah, verse, word;
  final Path path;
  final bool verified;
  String get id => '$surah:$verse:$word';
}

class MushafReviewPageGeometry {
  const MushafReviewPageGeometry({required this.page, required this.sourceHash,
    required this.words});
  final int page;
  final String sourceHash;
  final List<MushafReviewWordGeometry> words;
}

Offset? reviewWordCenter(MushafMarkerPage marker, MushafReviewWordGeometry word,
    Size size, Rect? bounds) {
  for (final item in marker.markers) {
    final projected = marker.project(item, size, readingBounds: bounds);
    if (projected == null || item.pdfRect.width <= 0) continue;
    final scale = projected.width / item.pdfRect.width;
    final origin = Offset(projected.left - item.pdfRect.left * scale,
        projected.top - (marker.media.bottom - item.pdfRect.bottom) * scale);
    return origin + word.path.getBounds().center * scale;
  }
  return null;
}

Map<String, dynamic> _decodeReviewPage(Uint8List bytes) =>
    jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, dynamic>;

/// Loads only the requested page; all bundled words remain experimental.
class ExperimentalReviewGeometryStore {
  ExperimentalReviewGeometryStore._();
  static final instance = ExperimentalReviewGeometryStore._();
  final _cache = LinkedHashMap<int, MushafReviewPageGeometry>();
  final _pending = <int, Future<MushafReviewPageGeometry?>>{};
  Future<Map<String, dynamic>>? _hashes;

  Future<MushafReviewPageGeometry?> load(int page) {
    if (page < 1 || page > 604) return Future.value(null);
    final cached = _cache.remove(page);
    if (cached != null) { _cache[page] = cached; return Future.value(cached); }
    return _pending.putIfAbsent(page, () async {
      try {
        final bytes = await rootBundle.load('assets/mushaf-review-words/${page.toString().padLeft(3, '0')}.json.gz');
        final data = bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
        final hashes = await (_hashes ??= rootBundle.loadString('assets/data/mushaf-review-hashes.json')
            .then((value) => jsonDecode(value) as Map<String, dynamic>));
        final expected = hashes['files'];
        if (hashes['version'] != 1 || expected is! Map ||
            sha256.convert(data).toString() != expected[page.toString().padLeft(3, '0')]) return null;
        final json = await compute(_decodeReviewPage, data);
        if (json['version'] != 1 || json['status'] != 'experimental-unapproved' ||
            json['page'] != page || json['sourceHash'] != mushafRemotePages[page]?.$4 || json['words'] is! List) return null;
        final words = <MushafReviewWordGeometry>[];
        final ids = <String>{};
        for (final item in json['words'] as List) {
          if (item is! Map || item['key'] is! String || item['commands'] is! List) return null;
          final id = item['key'] as String;
          final parts = id.split(':').map(int.tryParse).toList();
          if (parts.length != 3 || parts.any((x) => x == null || x <= 0) || !ids.add(id)) return null;
          final path = Path()..fillType = PathFillType.evenOdd;
          for (final row in item['commands'] as List) {
            if (row is! List || row.isEmpty || row.first is! String ||
                row.skip(1).any((x) => x is! num || !x.isFinite)) return null;
            double n(int i) => (row[i] as num).toDouble();
            switch (row.first) {
              case 'm' when row.length == 3: path.moveTo(n(1), n(2));
              case 'l' when row.length == 3: path.lineTo(n(1), n(2));
              case 'c' when row.length == 7: path.cubicTo(n(1), n(2), n(3), n(4), n(5), n(6));
              case 'z' when row.length == 1: path.close();
              default: return null;
            }
          }
          if (path.getBounds().isEmpty) return null;
          words.add(MushafReviewWordGeometry(surah: parts[0]!, verse: parts[1]!, word: parts[2]!, path: path, verified: true));
        }
        final result = MushafReviewPageGeometry(page: page, sourceHash: json['sourceHash'] as String, words: words);
        _cache[page] = result;
        while (_cache.length > 2) { _cache.remove(_cache.keys.first); }
        return result;
      } catch (_) { return null; } finally { _pending.remove(page); }
    });
  }
}

class MushafReviewOverlay extends StatefulWidget {
  const MushafReviewOverlay({super.key, required this.child, required this.page,
    required this.markerPage, required this.geometry, required this.marks,
    required this.onWord, this.readingBounds, this.penEnabled = false,
    this.onStrokeStart, this.onStrokeEnd});
  final Widget child;
  final int page;
  final MushafMarkerPage? markerPage;
  final MushafReviewPageGeometry? geometry;
  final List<MushafReviewMark> marks;
  final Rect? readingBounds;
  final void Function(MushafReviewWordGeometry word, Offset globalPosition) onWord;
  final bool penEnabled;
  final VoidCallback? onStrokeStart, onStrokeEnd;

  @override
  State<MushafReviewOverlay> createState() => _MushafReviewOverlayState();
}

class _MushafReviewOverlayState extends State<MushafReviewOverlay> {
  final Set<int> pointers = {};
  bool stroke = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final marker = widget.markerPage;
    final data = widget.geometry;
    if (marker == null || data == null || data.page != widget.page ||
        marker.page != widget.page || marker.sha256 != data.sourceHash ||
        mushafRemotePages[widget.page]?.$4 != data.sourceHash ||
        !constraints.hasBoundedWidth || !constraints.hasBoundedHeight) return widget.child;
    final painter = _ReviewPainter(marker, data, widget.marks, constraints.biggest, widget.readingBounds);
    void apply(PointerEvent event) {
      if (!stroke || pointers.length != 1) return;
      final word = painter.hit(event.localPosition);
      if (word != null) widget.onWord(word, event.position);
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        pointers.add(event.pointer);
        if (!widget.penEnabled) return;
        if (pointers.length == 1) {
          stroke = true;
          widget.onStrokeStart?.call();
          apply(event);
        } else if (stroke) {
          stroke = false;
          widget.onStrokeEnd?.call();
        }
      },
      onPointerMove: (event) { if (widget.penEnabled) apply(event); },
      onPointerUp: (event) {
        pointers.remove(event.pointer);
        if (stroke) { stroke = false; widget.onStrokeEnd?.call(); }
      },
      onPointerCancel: (event) {
        pointers.remove(event.pointer);
        if (stroke) { stroke = false; widget.onStrokeEnd?.call(); }
      },
      child: Stack(fit: StackFit.expand, children: [
        widget.child, IgnorePointer(child: CustomPaint(painter: painter)),
      ]),
    );
  });
}

class _ReviewPainter extends CustomPainter {
  _ReviewPainter(this.marker, this.geometry, this.marks, this.size, this.bounds);
  final MushafMarkerPage marker;
  final MushafReviewPageGeometry geometry;
  final List<MushafReviewMark> marks;
  final Size size;
  final Rect? bounds;
  final Map<MushafReviewWordGeometry, Path> _projected = {};

  Matrix4? get transform {
    for (final item in marker.markers) {
      final projected = marker.project(item, size, readingBounds: bounds);
      if (projected == null || item.pdfRect.width <= 0) continue;
      final scale = projected.width / item.pdfRect.width;
      final x = projected.left - item.pdfRect.left * scale;
      final y = projected.top - (marker.media.bottom - item.pdfRect.bottom) * scale;
      return Matrix4.identity()..translateByDouble(x, y, 0, 1)..scaleByDouble(scale, scale, 1, 1);
    }
    return null;
  }

  MushafReviewWordGeometry? hit(Offset point) {
    final matrix = transform;
    if (matrix == null) return null;
    MushafReviewWordGeometry? found;
    for (final word in geometry.words.where((word) => word.verified)) {
      final path = _projected.putIfAbsent(word, () => word.path.transform(matrix.storage));
      if (path.getBounds().contains(point) && path.contains(point)) {
        if (found != null) return null;
        found = word;
      }
    }
    return found;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final matrix = transform;
    if (matrix == null) return;
    final colors = {for (final m in marks.where((m) => m.page == geometry.page)) m.id: m.color};
    if (colors.isEmpty) return;
    final projected = <Path>[
      for (final word in geometry.words.where((word) => word.verified))
        _projected.putIfAbsent(word, () => word.path.transform(matrix.storage)),
    ];
    for (final word in geometry.words.where((word) => word.verified)) {
      final color = switch (colors[word.id]) {
        MushafReviewColor.gold => const Color(0xffe8c34b),
        MushafReviewColor.green => const Color(0xffa8d5a2),
        MushafReviewColor.pink || MushafReviewColor.red => const Color(0xffe5a1a1),
        null => null,
      };
      if (color != null) {
        final path = _projected.putIfAbsent(word, () => word.path.transform(matrix.storage));
        final area = path.getBounds().inflate(1);
        canvas.saveLayer(area, Paint());
        canvas.drawRRect(RRect.fromRectAndRadius(area, const Radius.circular(3)),
            Paint()..color = color.withValues(alpha: .48));
        // Remove glyph ink from the overlay so the existing vector renderer
        // remains solely responsible for text and diacritic colors.
        final eraseInk = Paint()..blendMode = BlendMode.dstOut;
        for (final ink in projected) {
          if (ink.getBounds().overlaps(area)) canvas.drawPath(ink, eraseInk);
        }
        for (final verseMarker in marker.markers) {
          final rect = marker.project(verseMarker, size, readingBounds: bounds);
          if (rect != null && rect.overlaps(area)) canvas.drawRect(rect, eraseInk);
        }
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ReviewPainter old) =>
      old.geometry != geometry || old.marker != marker || old.marks != marks ||
      old.size != size || old.bounds != bounds;
}
