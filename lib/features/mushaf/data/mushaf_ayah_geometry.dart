import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Candidate polygons. They are not a substitute for semantic review.
class MushafAyahShape {
  const MushafAyahShape(this.surah, this.ayah, this.rings);
  final int surah;
  final int ayah;
  /// Source PDF points, top-left origin. Each polygon has outer/hole rings.
  final List<List<List<Offset>>> rings;
}

class MushafAyahPage {
  const MushafAyahPage(this.page, this.sha256, this.media, this.verses);
  final int page;
  final String sha256;
  final Rect media;
  final List<MushafAyahShape> verses;
}

class MushafAyahGeometry {
  const MushafAyahGeometry(this.pages);
  final Map<int, MushafAyahPage> pages;

  static Future<MushafAyahGeometry> load() async {
    final raw = await rootBundle.loadString('assets/data/mushaf-ayah-geometry-candidate.json');
    return compute(_parseAyahGeometry, raw);
  }
}

MushafAyahGeometry _parseAyahGeometry(String raw) {
  final data = jsonDecode(raw) as Map<String, dynamic>;
  if (data['status'] != 'CANDIDATE_ONLY_NOT_APPROVED' || data['schema_version'] != 1 ||
      data['coordinate_space'] != 'PDF points, top-left origin, full page (not artbox)') {
    throw const FormatException('Unsupported candidate geometry');
  }
  final pages = <int, MushafAyahPage>{};
  for (final rawPage in data['pages'] as List) {
    final p = rawPage as Map<String, dynamic>;
    final number = p['page'] as int;
    if (number < 1 || number > 604 || pages.containsKey(number)) {
      throw const FormatException('Invalid page');
    }
    final bounds = p['media'] as List;
    final media = Rect.fromLTRB((bounds[0] as num).toDouble(), (bounds[1] as num).toDouble(),
        (bounds[2] as num).toDouble(), (bounds[3] as num).toDouble());
    if (!media.isFinite || media.isEmpty) throw const FormatException('Invalid media box');
    final verses = <MushafAyahShape>[];
    for (final rawVerse in p['verses'] as List) {
      final v = rawVerse as Map<String, dynamic>;
      final geometry = v['geometry'] as Map<String, dynamic>;
      final type = geometry['type'];
      if (type != 'Polygon' && type != 'MultiPolygon') throw const FormatException('Invalid geometry');
      final coords = geometry['coordinates'] as List;
      final polygons = type == 'Polygon' ? [coords] : coords;
      final rings = <List<List<Offset>>>[];
      for (final rawPolygon in polygons) {
        final polygon = <List<Offset>>[];
        for (final rawRing in rawPolygon as List) {
          final ring = <Offset>[];
          for (final rawPoint in rawRing as List) {
            final pair = rawPoint as List;
            final point = Offset((pair[0] as num).toDouble(), (pair[1] as num).toDouble());
            if (!point.dx.isFinite || !point.dy.isFinite || !media.contains(point)) {
              throw const FormatException('Point outside media box');
            }
            ring.add(point);
          }
          if (ring.length < 4 || ring.first != ring.last) throw const FormatException('Invalid ring');
          polygon.add(List.unmodifiable(ring));
        }
        if (polygon.isEmpty) throw const FormatException('Empty polygon');
        rings.add(List.unmodifiable(polygon));
      }
      final surah = v['surah'] as int;
      final ayah = v['ayah'] as int;
      if (surah < 1 || surah > 114 || ayah < 1 || ayah > 286 || rings.isEmpty) {
        throw const FormatException('Invalid verse');
      }
      verses.add(MushafAyahShape(surah, ayah, List.unmodifiable(rings)));
    }
    pages[number] = MushafAyahPage(number, p['sha256'] as String, media, List.unmodifiable(verses));
  }
  if (pages.length != 604) throw const FormatException('Incomplete candidate geometry');
  return MushafAyahGeometry(Map.unmodifiable(pages));
}
