/// Page and verse metadata is supplied by the verified edition, not inferred
/// from the page number. A page can include more than one surah.
class MushafVerseRange {
  const MushafVerseRange({required this.surah, required this.name,
    required this.firstVerse, required this.lastVerse});

  final int surah;
  final String name;
  final int firstVerse;
  final int lastVerse;
}

/// Juz opening verses from Tanzil Quran metadata.
const mushafJuzStarts = <(int, int)>[
  (1,1), (2,142), (2,253), (3,93), (4,24),
  (4,148), (5,82), (6,111), (7,88), (8,41),
  (9,93), (11,6), (12,53), (15,1), (17,1),
  (18,75), (21,1), (23,1), (25,21), (27,56),
  (29,46), (33,31), (36,28), (39,32), (41,47),
  (46,1), (51,31), (58,1), (67,1), (78,1),
];

(int, int) mushafJuzSurahRange(int juz) {
  if (juz < 1 || juz > 30) throw RangeError.range(juz, 1, 30);
  final start = mushafJuzStarts[juz - 1].$1;
  if (juz == 30) return (start, 114);
  final next = mushafJuzStarts[juz];
  return (start, next.$2 == 1 ? next.$1 - 1 : next.$1);
}

class MushafPageEntry {
  const MushafPageEntry({required this.page, required this.juz,
    required this.ranges});

  final int page;
  final int juz;
  final List<MushafVerseRange> ranges;
}

/// Restricts lookup and navigation to pages that are actually installed.
/// The supplied metadata must be checked against the chosen Madinah edition.
class MushafCatalog {
  MushafCatalog(Iterable<MushafPageEntry> entries)
      : pages = List.unmodifiable(entries.toList()..sort((a, b) => a.page.compareTo(b.page))) {
    var previous = 0;
    for (final entry in pages) {
      if (entry.page < 1 || entry.page > 604 || entry.page == previous ||
          entry.juz < 1 || entry.juz > 30 || entry.ranges.isEmpty) {
        throw ArgumentError('Invalid or duplicate page metadata: ${entry.page}');
      }
      for (final range in entry.ranges) {
        if (range.surah < 1 || range.surah > 114 || range.name.trim().isEmpty ||
            range.firstVerse < 1 || range.lastVerse < range.firstVerse) {
          throw ArgumentError('Invalid verse range for page ${entry.page}');
        }
      }
      previous = entry.page;
    }
  }

  final List<MushafPageEntry> pages;


  /// Resolves juz navigation from opening verse references.
  /// Metadata: Tanzil Project (CC BY).
  /// https://tanzil.net/docs/Quran_Metadata
  Map<int, int> get juzStartPages {
    final result = <int, int>{};

    // Preserve existing navigation for restricted preview catalogs.
    if (pages.length != 604) {
      for (final entry in pages) {
        result.putIfAbsent(entry.juz, () => entry.page);
      }
      return Map.unmodifiable(result);
    }

    const starts = mushafJuzStarts;

    for (var i = 0; i < starts.length; i++) {
      final ref = starts[i];
      final matching = pages.where((page) =>
        page.ranges.any((range) =>
          range.surah == ref.$1 &&
          ref.$2 >= range.firstVerse &&
          ref.$2 <= range.lastVerse));

      if (matching.length != 1) {
        throw StateError('Invalid juz start: ${i + 1}');
      }

      result[i + 1] = matching.single.page;
    }

    return Map.unmodifiable(result);
  }

  MushafPageEntry? page(int number) {
    for (final entry in pages) {
      if (entry.page == number) return entry;
    }
    return null;
  }

  Iterable<MushafPageEntry> matchingSurah(String query) {
    final normalized = normalizeMushafSearch(query);
    if (normalized.isEmpty) return pages;
    return pages.where((p) => p.ranges.any((r) => normalizeMushafSearch(r.name).contains(normalized)));
  }
}

String normalizeMushafSearch(String value) => value.trim()
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll(RegExp('[\u064b-\u065f\u0670\u0640]'), '')
    .replaceAllMapped(RegExp('[٠-٩۰-۹]'), (match) {
      final code = match[0]!.codeUnitAt(0);
      return '${code - (code >= 0x6f0 ? 0x6f0 : 0x660)}';
    });
