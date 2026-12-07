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
