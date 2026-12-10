import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

/// Candidate geometry for verse-end markers only.
/// PDF coordinates have a bottom-left origin.
class MushafMarker {
  const MushafMarker(this.surah, this.verse, this.pdfRect);

  final int surah;
  final int verse;
  final Rect pdfRect;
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

    if (readingBounds != null && body != null) {
      final source = body!;
      if (!_inside(source, rect)) return null;

      final canvasHeight = source.height + 44;
      final scale = math.min(
        size.width / source.width,
        size.height / canvasHeight,
      );

      final x = (size.width - source.width * scale) / 2;
      final y = (size.height - canvasHeight * scale) / 2 + 22 * scale;

      return Rect.fromLTRB(
        x + (rect.left - source.left) * scale,
        y + (source.bottom - rect.bottom) * scale,
        x + (rect.right - source.left) * scale,
        y + (source.bottom - rect.top) * scale,
      );
    }

    final full = art.inflate(2).intersect(media);
    if (full.isEmpty) return null;

    final candidate = readingBounds?.intersect(full);
    final source = candidate == null || candidate.isEmpty ? full : candidate;

    if (!_inside(source, rect)) return null;

    var width = source.width;
    var height = source.height;

    if (readingBounds == null && page > 2) {
      width = math.max(width, 340.0);
      height = math.max(height, 493.0);
    }

    final scale = math.min(
      size.width / width,
      size.height / height,
    );

    final x = (size.width - source.width * scale) / 2;
    final y = (size.height - source.height * scale) / 2;

    return Rect.fromLTRB(
      x + (rect.left - source.left) * scale,
      y + (source.bottom - rect.bottom) * scale,
      x + (rect.right - source.left) * scale,
      y + (source.bottom - rect.top) * scale,
    );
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
