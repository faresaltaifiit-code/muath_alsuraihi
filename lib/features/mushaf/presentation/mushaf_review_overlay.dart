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
  final place = marker.placement(size, readingBounds: bounds);
  if (place == null) return null;
  final center = word.path.getBounds().center;
  return (place.origin + center * place.scale).translate(0, place.shiftAt(center));
}

typedef _PackedPage = ({Map<String, dynamic> head, Uint8List commands,
    Float64List xs, Float64List ys});

/// Reads what tooling/mushaf_words.py packed; the layout is told there.
_PackedPage _decodeReviewPage(Uint8List bytes) {
  final data = Uint8List.fromList(gzip.decode(bytes));
  final view = ByteData.sublistView(data);
  var at = 0;
  Uint8List part() {
    final start = at + 4;
    at = start + view.getUint32(at, Endian.little);
    return Uint8List.sublistView(data, start, at);
  }
  final head = jsonDecode(utf8.decode(part())) as Map<String, dynamic>;
  final commands = part(), numbers = part();
  if (at != data.length || numbers.length % 6 != 0) throw const FormatException();
  final count = numbers.length ~/ 3;
  Float64List axis(int start) {
    final values = Float64List(count ~/ 2);
    var total = 0;
    for (var i = 0; i < values.length; i++) {
      final n = start + i;
      final step = numbers[n] << 16 | numbers[count + n] << 8 | numbers[2 * count + n];
      total += step.isOdd ? -((step + 1) >> 1) : step >> 1;
      values[i] = total / 1000;
    }
    return values;
  }
  return (head: head, commands: commands, xs: axis(0), ys: axis(count ~/ 2));
}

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
        final bytes = await rootBundle.load('assets/mushaf-review-words/${page.toString().padLeft(3, '0')}.words.gz');
        final data = bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
        final hashes = await (_hashes ??= rootBundle.loadString('assets/data/mushaf-review-hashes.json')
            .then((value) => jsonDecode(value) as Map<String, dynamic>));
        final expected = hashes['files'];
        if (hashes['version'] != 2 || expected is! Map ||
            sha256.convert(data).toString() != expected[page.toString().padLeft(3, '0')]) return null;
        final packed = await compute(_decodeReviewPage, data);
        final (head: json, :commands, :xs, :ys) = packed;
        if (json['version'] != 2 || json['status'] != 'experimental-unapproved' ||
            json['page'] != page || json['sourceHash'] != mushafRemotePages[page]?.$4 || json['words'] is! List) return null;
        final words = <MushafReviewWordGeometry>[];
        final ids = <String>{};
        var command = 0, point = 0;
        for (final id in json['words'] as List) {
          if (id is! String) return null;
          final parts = id.split(':').map(int.tryParse).toList();
          if (parts.length != 3 || parts.any((x) => x == null || x <= 0) || !ids.add(id)) return null;
          final path = Path()..fillType = PathFillType.evenOdd;
          // A page cut short runs past the end, and is left out whole.
          for (; commands[command] != 4; command++) {
            final p = point;
            switch (commands[command]) {
              case 0: path.moveTo(xs[p], ys[p]); point += 1;
              case 1: path.lineTo(xs[p], ys[p]); point += 1;
              case 2:
                path.cubicTo(xs[p], ys[p], xs[p + 1], ys[p + 1], xs[p + 2], ys[p + 2]);
                point += 3;
              case 3: path.close();
              default: return null;
            }
          }
          command++;
          if (path.getBounds().isEmpty) return null;
          words.add(MushafReviewWordGeometry(surah: parts[0]!, verse: parts[1]!, word: parts[2]!, path: path, verified: true));
        }
        if (command != commands.length || point != xs.length) return null;
        final result = MushafReviewPageGeometry(page: page, sourceHash: json['sourceHash'] as String, words: words);
        _cache[page] = result;
        while (_cache.length > 6) { _cache.remove(_cache.keys.first); }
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
    if (!constraints.hasBoundedWidth || !constraints.hasBoundedHeight) return widget.child;
    // The page keeps its place in the tree while its words load. Moving it
    // would draw it again.
    final painter = marker == null || data == null || data.page != widget.page ||
        marker.page != widget.page || marker.sha256 != data.sourceHash ||
        mushafRemotePages[widget.page]?.$4 != data.sourceHash
        ? null
        : _ReviewPainter(marker, data, widget.marks, constraints.biggest, widget.readingBounds);
    void apply(PointerEvent event) {
      if (painter == null || !stroke || pointers.length != 1) return;
      final word = painter.hit(event.localPosition);
      if (word != null) widget.onWord(word, event.position);
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        pointers.add(event.pointer);
        if (!widget.penEnabled || painter == null) return;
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
        widget.child,
        if (painter != null) IgnorePointer(child: CustomPaint(painter: painter)),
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

  late final MushafPlacement? _place =
      marker.placement(size, readingBounds: bounds);

  Path _path(MushafReviewWordGeometry word) => _projected.putIfAbsent(word, () {
    final place = _place!;
    final matrix = Matrix4.identity()
      ..translateByDouble(place.origin.dx,
          place.origin.dy + place.shiftAt(word.path.getBounds().center), 0, 1)
      ..scaleByDouble(place.scale, place.scale, 1, 1);
    return word.path.transform(matrix.storage);
  });

  MushafReviewWordGeometry? hit(Offset point) {
    if (_place == null) return null;
    MushafReviewWordGeometry? found;
    for (final word in geometry.words.where((word) => word.verified)) {
      final path = _path(word);
      if (path.getBounds().contains(point) && path.contains(point)) {
        if (found != null) return null;
        found = word;
      }
    }
    return found;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (_place == null) return;
    final colors = {for (final m in marks.where((m) => m.page == geometry.page)) m.id: m.color};
    if (colors.isEmpty) return;
    final projected = <Path>[
      for (final word in geometry.words.where((word) => word.verified))
        _path(word),
    ];
    for (final word in geometry.words.where((word) => word.verified)) {
      final color = switch (colors[word.id]) {
        MushafReviewColor.gold => const Color(0xffe8c34b),
        MushafReviewColor.green => const Color(0xffa8d5a2),
        MushafReviewColor.pink || MushafReviewColor.red => const Color(0xffe5a1a1),
        null => null,
      };
      if (color != null) {
        final path = _path(word);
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
