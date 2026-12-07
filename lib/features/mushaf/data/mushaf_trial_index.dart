import 'mushaf_catalog.dart';

/// Madinah 604-page layout, restricted to the four bundled trial pages.
/// Page ranges: https://quran.com/page/1 through https://quran.com/page/4.
class TrialPage {
  const TrialPage(this.page, this.surah, this.firstVerse, this.lastVerse);
  final int page;
  final String surah;
  final int firstVerse;
  final int lastVerse;
}

const trialPages = <TrialPage>[
  TrialPage(1, 'الفاتحة', 1, 7),
  TrialPage(2, 'البقرة', 1, 5),
  TrialPage(3, 'البقرة', 6, 16),
  TrialPage(4, 'البقرة', 17, 24),
];

final trialCatalog = MushafCatalog(trialPages.map((entry) => MushafPageEntry(
  page: entry.page,
  juz: 1,
  ranges: [MushafVerseRange(
    surah: entry.page == 1 ? 1 : 2,
    name: entry.surah,
    firstVerse: entry.firstVerse,
    lastVerse: entry.lastVerse,
  )],
)));
