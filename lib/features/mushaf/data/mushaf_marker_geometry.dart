import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'mushaf_lines.dart';

/// Candidate geometry for verse-end markers only.
/// PDF coordinates have a bottom-left origin.
class MushafMarker {
  const MushafMarker(this.surah, this.verse, this.pdfRect);

  final int surah;
  final int verse;
  final Rect pdfRect;
}

class MushafPlacement {
  const MushafPlacement({
    required this.scale,
    required this.origin,
    required this.source,
    required this.lines,
    required this.extra,
  });

  final double scale;
  final Offset origin;

  /// The part of the page that is shown, with the origin at the bottom.
  final Rect source;
  final MushafLines? lines;

  /// Height added between the lines, in PDF points.
  final double extra;

  /// The move of one piece of ink, in pixels.
  double shiftAt(Offset point) =>
      extra > 0 ? lines!.shiftAt(point, extra) * scale : 0;

  /// The move of a colour behind the lines, in pixels.
  double smoothShift(double y) =>
      extra > 0 ? lines!.smoothShift(y, extra) * scale : 0;
}

class MushafMarkerPage {
  const MushafMarkerPage({
    required this.page,
    required this.sha256,
    required this.media,
    required this.art,
    required this.body,
    required this.markers,
  });

  final int page;
  final String sha256;
  final Rect media;
  final Rect art;
  final Rect? body;
  final List<MushafMarker> markers;

  MushafMarker? find(int surah, int verse) {
    for (final marker in markers) {
      if (marker.surah == surah && marker.verse == verse) {
        return marker;
      }
    }
    return null;
  }

  bool _inside(Rect outer, Rect inner) =>
      inner.left >= outer.left &&
      inner.top >= outer.top &&
      inner.right <= outer.right &&
      inner.bottom <= outer.bottom;

  /// Where the page sits before its lines move apart, as the native renderer
  /// places it: a point `p` from the top left of the PDF page is drawn at
  /// `origin + p * scale`, then moved by its line.
  MushafPlacement? placement(Size size, {Rect? readingBounds}) {
    if (!size.isFinite || size.isEmpty) return null;
    final full = art.inflate(2).intersect(media);
    if (full.isEmpty) return null;
    var source = full;
    var canvas = full.size;
    var top = 0.0;
    if (readingBounds != null && body != null) {
      source = body!;
      canvas = Size(source.width, source.height + 44);
      top = 22;
    } else {
      final candidate = readingBounds?.intersect(full);
      if (candidate != null && !candidate.isEmpty) source = candidate;
      canvas = source.size;
      if (readingBounds == null && page > 2) {
        canvas = Size(math.max(canvas.width, 340.0), math.max(canvas.height, 493.0));
      }
      top = (canvas.height - source.height) / 2;
    }
    final scale =
        math.min(size.width / canvas.width, size.height / canvas.height);
    final lines = readingBounds == null ? null : MushafLines.of(page);
    return MushafPlacement(
      scale: scale,
      origin: Offset(
        (size.width - source.width * scale) / 2 - source.left * scale,
        (size.height - canvas.height * scale) / 2 +
            (top - (media.bottom - source.bottom)) * scale,
      ),
      source: source,
      lines: lines,
      extra: lines?.extra(size, scale, canvas.height) ?? 0,
    );
  }

  /// Matches the native renderer's PDF-to-view projection.
  /// Returns null when a marker is clipped or unavailable.
  Rect? project(
    MushafMarker marker,
    Size size, {
    Rect? readingBounds,
  }) {
    if (!size.isFinite || size.isEmpty || !markers.contains(marker)) {
      return null;
    }

    final rect = marker.pdfRect;
    final place = placement(size, readingBounds: readingBounds);
    if (place == null || !_inside(place.source, rect)) return null;

    final drawn = Rect.fromLTRB(rect.left, media.bottom - rect.bottom,
        rect.right, media.bottom - rect.top);
    return Rect.fromLTRB(
      place.origin.dx + drawn.left * place.scale,
      place.origin.dy + drawn.top * place.scale,
      place.origin.dx + drawn.right * place.scale,
      place.origin.dy + drawn.bottom * place.scale,
    ).translate(0, place.shiftAt(drawn.center));
  }

  /// Exact hit testing. Never guesses the nearest verse.
  MushafMarker? hitTest(
    Offset point,
    Size size, {
    Rect? readingBounds,
  }) {
    MushafMarker? match;

    for (final marker in markers) {
      final rect = project(
        marker,
        size,
        readingBounds: readingBounds,
      );

      if (rect?.contains(point) ?? false) {
        if (match != null) return null;
        match = marker;
      }
    }

    return match;
  }
}

class MushafMarkerGeometry {
  MushafMarkerGeometry._(this.pages);

  final Map<int, MushafMarkerPage> pages;

  static Rect _rect(List<dynamic> values, [int start = 0]) => Rect.fromLTRB(
        (values[start] as num).toDouble(),
        (values[start + 1] as num).toDouble(),
        (values[start + 2] as num).toDouble(),
        (values[start + 3] as num).toDouble(),
      );

  static Future<MushafMarkerGeometry> load() async {
    final raw = await rootBundle.loadString(
      'assets/data/mushaf-marker-geometry.json',
    );

    final data = jsonDecode(raw) as Map<String, dynamic>;

    if (data['version'] != 1 ||
        data['coordinateSystem'] != 'PDF-bottom-left' ||
        data['status'] != 'candidate') {
      throw const FormatException('Invalid geometry version');
    }

    final result = <int, MushafMarkerPage>{};
    final seen = <(int, int)>{};

    for (final item in data['pages'] as List) {
      final p = item as Map<String, dynamic>;

      final number = p['page'] as int;

      if (number < 1 || number > 604 || result.containsKey(number)) {
        throw const FormatException('Invalid page');
      }

      final media = _rect(p['media'] as List);
      final art = _rect(p['art'] as List);

      if (!media.isFinite || media.isEmpty || !art.isFinite || art.isEmpty) {
        throw const FormatException('Invalid page bounds');
      }

      final markers = <MushafMarker>[];

      for (final row in p['markers'] as List) {
        final values = row as List;
        final rect = _rect(values, 2);

        final surah = values[0] as int;
        final verse = values[1] as int;

        if (!rect.isFinite ||
            rect.isEmpty ||
            rect.intersect(media) != rect ||
            surah < 1 ||
            surah > 114 ||
            verse < 1 ||
            verse > 286 ||
            !seen.add((surah, verse))) {
          throw const FormatException('Invalid marker');
        }

        markers.add(MushafMarker(surah, verse, rect));
      }

      final body = p['body'] == null ? null : _rect(p['body'] as List);

      if (body != null && (!body.isFinite || body.isEmpty)) {
        throw const FormatException('Invalid body');
      }

      result[number] = MushafMarkerPage(
        page: number,
        sha256: p['sha256'] as String,
        media: media,
        art: art,
        body: body,
        markers: List.unmodifiable(markers),
      );
    }

    if (result.length != 604 || seen.length != 6236) {
      throw const FormatException('Incomplete geometry');
    }

    return MushafMarkerGeometry._(
      Map.unmodifiable(result),
    );
  }
}
