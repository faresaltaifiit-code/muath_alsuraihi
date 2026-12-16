import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../mushaf/data/mushaf_full_catalog.dart';
import '../mushaf/data/mushaf_marker_geometry.dart';
import '../mushaf/presentation/mushaf_review_overlay.dart';

/// A word drawn as the Mushaf prints it. [word] counts from 1 as the engine does.
class TasmeeWord {
  TasmeeWord(this.surah, this.ayah, this.word, this.path)
    : bounds = path.getBounds();
  final int surah, ayah, word;
  final Path path;
  final Rect bounds;
}

/// One of the printed lines, or the head of a surah, from top to bottom.
sealed class TasmeeRow {}

class TasmeeSurahRow extends TasmeeRow {
  TasmeeSurahRow(this.surah, this.name);
  final int surah;
  final String name;
}

class TasmeeBasmalaRow extends TasmeeRow {
  TasmeeBasmalaRow(this.path) : bounds = path.getBounds();
  final Path path;
  final Rect bounds;
}

class TasmeeLineRow extends TasmeeRow {
  TasmeeLineRow(this.words, this.markers) {
    final all = [
      for (final w in words) w.bounds,
      for (final m in markers) m.$3,
    ];
    final ys = [for (final b in all) b.center.dy]..sort();
    middle = ys[ys.length ~/ 2];
    left = all.map((b) => b.left).reduce(math.min);
    right = all.map((b) => b.right).reduce(math.max);
  }
  final List<TasmeeWord> words;
  final List<(int surah, int ayah, Rect bounds)> markers;
  late final double middle, left, right;
}

class TasmeePage {
  TasmeePage(this.number, this.rows) {
    final lines = rows.whereType<TasmeeLineRow>();
    final from = lines.map((l) => l.left).reduce(math.min);
    final to = lines.map((l) => l.right).reduce(math.max);
    // The short surahs' lines do not reach the margins: keep the print size.
    final missing = math.max(
      0.0,
      (number < 3 ? 200.0 : _printWidth) - (to - from),
    );
    left = from - missing / 2;
    width = to - from + missing;
  }
  static const _printWidth = 242.6;
  final int number;
  final List<TasmeeRow> rows;
  late final double left, width;

  /// The line an ayah's word stands on, to keep it in view on a short screen.
  int? rowOf(int surah, int ayah, int word) {
    for (final (index, row) in rows.indexed) {
      if (row is TasmeeLineRow &&
          row.words.any(
            (w) => w.surah == surah && w.ayah == ayah && w.word == word,
          )) {
        return index;
      }
    }
    return null;
  }
}

/// The page an ayah is printed on. No ayah runs over two pages.
int tasmeePageOf(int surah, int ayah) {
  for (final page in fullMushafCatalog.pages) {
    for (final range in page.ranges) {
      if (range.surah == surah &&
          range.firstVerse <= ayah &&
          ayah <= range.lastVerse) {
        return page.page;
      }
    }
  }
  throw ArgumentError('No page for $surah:$ayah');
}

Map<String, dynamic> _decode(Uint8List bytes) =>
    jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, dynamic>;

Path _path(List<dynamic> commands) {
  final path = Path()..fillType = PathFillType.evenOdd;
  for (final row in commands.cast<List<dynamic>>()) {
    double n(int i) => (row[i] as num).toDouble();
    switch (row.first) {
      case 'm':
        path.moveTo(n(1), n(2));
      case 'l':
        path.lineTo(n(1), n(2));
      case 'c':
        path.cubicTo(n(1), n(2), n(3), n(4), n(5), n(6));
      case 'z':
        path.close();
      default:
        throw const FormatException('Invalid path');
    }
  }
  return path;
}

/// Puts the pages together, and keeps the last few so that turning is instant.
class TasmeePages {
  TasmeePages._();
  static final instance = TasmeePages._();

  final _cache = LinkedHashMap<int, TasmeePage>();
  final _pending = <int, Future<TasmeePage?>>{};
  MushafMarkerGeometry? _markers;
  Path? _basmala;
  Set<String>? _extra;

  TasmeePage? ready(int page) => _cache[page];

  @visibleForTesting
  void clear() {
    _cache.clear();
    _pending.clear();
    _markers = null;
    _basmala = null;
    _extra = null;
  }

  /// Null when the page could not be put together whole.
  Future<TasmeePage?> load(int page) {
    if (page < 1 || page > 604) return Future.value();
    final cached = _cache.remove(page);
    if (cached != null) {
      _cache[page] = cached;
      return Future.value(cached);
    }
    return _pending.putIfAbsent(page, () async {
      try {
        final built = await _build(page);
        _cache[page] = built;
        while (_cache.length > 5) {
          _cache.remove(_cache.keys.first);
        }
        return built;
      } catch (_) {
        return null;
      } finally {
        _forget(page);
      }
    });
  }

  void _forget(int page) {
    _pending.remove(page);
  }

  static const _folder = 'assets/tasmee-page-words';

  Future<Map<String, dynamic>> _asset(String name) async {
    final bytes = await rootBundle.load('$_folder/$name.json.gz');
    final json = _decode(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    if (json['version'] != 1) throw const FormatException('Invalid version');
    return json;
  }

  Future<TasmeePage> _build(int page) async {
    final geometry = await ExperimentalReviewGeometryStore.instance.load(page);
    if (geometry == null) throw const FormatException('No words');
    final markers =
        (_markers ??= await MushafMarkerGeometry.load()).pages[page]!;
    final words = <(int, int, int), TasmeeWord>{
      for (final w in geometry.words)
        (w.surah, w.verse, w.word): TasmeeWord(
          w.surah,
          w.verse,
          w.word,
          w.path,
        ),
    };
    // The words the pen's file lacks, taken from the same printed page.
    final name = page.toString().padLeft(3, '0');
    final extra = _extra ??= {
      ...(await AssetManifest.loadFromAssetBundle(
        rootBundle,
      )).listAssets().where((asset) => asset.startsWith(_folder)),
    };
    if (extra.contains('$_folder/$name.json.gz')) {
      final json = await _asset(name);
      if (json['page'] != page) throw const FormatException('Wrong page');
      for (final item in json['words'] as List) {
        final [surah, ayah, word] = (item['key'] as String)
            .split(':')
            .map(int.parse)
            .toList();
        words[(surah, ayah, word)] = TasmeeWord(
          surah,
          ayah,
          word,
          _path(item['commands'] as List),
        );
      }
    }
    final basmala = _basmala ??= _path(
      (await _asset('basmala'))['commands'] as List,
    );
    return TasmeePage(page, [
      for (final line in _lines(words.values, markers)) ...[
        for (final word in line.words)
          if (word.ayah == 1 && word.word == 1) ...[
            TasmeeSurahRow(
              word.surah,
              fullMushafCatalog
                  .page(page)!
                  .ranges
                  .firstWhere((range) => range.surah == word.surah)
                  .name,
            ),
            // Al-Fatihah counts it as an ayah, and At-Tawbah has none.
            if (word.surah != 1 && word.surah != 9) TasmeeBasmalaRow(basmala),
          ],
        line,
      ],
    ]);
  }

  static List<TasmeeLineRow> _lines(
    Iterable<TasmeeWord> words,
    MushafMarkerPage page,
  ) {
    // PDF coordinates start at the bottom left, the words' at the top left.
    final items = <(Rect, TasmeeWord?, (int, int, Rect)?)>[
      for (final word in words) (word.bounds, word, null),
      for (final m in page.markers)
        if (Rect.fromLTRB(
              m.pdfRect.left,
              page.media.bottom - m.pdfRect.bottom,
              m.pdfRect.right,
              page.media.bottom - m.pdfRect.top,
            )
            case final box)
          (box, null, (m.surah, m.verse, box)),
    ]..sort((a, b) => a.$1.center.dy.compareTo(b.$1.center.dy));
    final lines = <List<(Rect, TasmeeWord?, (int, int, Rect)?)>>[];
    var sum = 0.0;
    for (final item in items) {
      final y = item.$1.center.dy;
      if (lines.isEmpty || y - sum / lines.last.length > 14) {
        lines.add([]);
        sum = 0;
      }
      lines.last.add(item);
      sum += y;
    }
    return [
      for (final line in lines)
        TasmeeLineRow(
          [for (final item in line) ?item.$2]
            ..sort((a, b) => b.bounds.right.compareTo(a.bounds.right)),
          [for (final item in line) ?item.$3],
        ),
    ];
  }
}
