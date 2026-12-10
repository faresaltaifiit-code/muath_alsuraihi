import 'package:flutter/material.dart';

import '../data/mushaf_trial_index.dart';
import '../data/mushaf_catalog.dart';
import '../data/mushaf_verse_search.dart';

Future<int?> showTrialIndex(
  BuildContext context, {
  MushafCatalog? catalog,
  Future<MushafVerseSearchIndex> Function(MushafCatalog)? verseLoader,
}) =>
    showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TrialIndex(
        catalog: catalog ?? trialCatalog,
        verseLoader: verseLoader,
      ),
    );

class _TrialIndex extends StatefulWidget {
  const _TrialIndex({
    required this.catalog,
    this.verseLoader,
  });

  final MushafCatalog catalog;
  final Future<MushafVerseSearchIndex> Function(MushafCatalog)?
      verseLoader;

  @override
  State<_TrialIndex> createState() => _TrialIndexState();
}

class _TrialIndexState extends State<_TrialIndex> {
  String query = '';

  MushafVerseSearchIndex? _verseIndex;

  bool _verseLoading = false;
  bool _verseFailed = false;

  bool get _fullCatalog =>
      widget.catalog.pages.length == 604;

  bool get _searchVerses =>
      _fullCatalog &&
      RegExp(r'[\u0621-\u064a]')
          .hasMatch(normalizeVerseQuery(query));

  String normalize(String input) =>
      normalizeMushafSearch(input);

  void _onQueryChanged(String value) {
    setState(() => query = value);

    if (_searchVerses) {
      _loadVerseIndex();
    }
  }

  Future<void> _loadVerseIndex() async {
    if (_verseLoading ||
        _verseIndex != null ||
        !_fullCatalog ||
        !mounted) {
      return;
    }

    setState(() {
      _verseLoading = true;
      _verseFailed = false;
    });

    try {
      final index = await (
        widget.verseLoader?.call(widget.catalog) ??
        MushafVerseSearchIndex.load(widget.catalog)
      );

      if (!mounted) return;

      setState(() {
        _verseIndex = index;
        _verseLoading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _verseLoading = false;
        _verseFailed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = normalize(query);

    final surahs = <int, (String, int)>{};
    final juzs = <int, (String, int)>{};

    for (final page in widget.catalog.pages) {
      for (final range in page.ranges) {
        surahs.putIfAbsent(
          range.surah,
          () => ('سورة ${range.name}', page.page),
        );
      }

      juzs.putIfAbsent(
        page.juz,
        () => ('الجزء ${page.juz}', page.page),
      );
    }

    bool matches(String value) =>
        q.isEmpty || normalize(value).contains(q);

    final reference = RegExp(
      r'^(\d{1,3})\s*[:：]\s*(\d{1,3})$',
    ).firstMatch(q);

    final results = <(String, String, int)>[];

    if (reference != null) {
      final surah = int.parse(reference.group(1)!);
      final verse = int.parse(reference.group(2)!);

      for (final page in widget.catalog.pages) {
        for (final range in page.ranges) {
          if (range.surah == surah &&
              verse >= range.firstVerse &&
              verse <= range.lastVerse) {
            results.add((
              'سورة ${range.name} · الآية $verse',
              'صفحة ${page.page}',
              page.page,
            ));
          }
        }
      }
    } else {
      for (final entry in [
        ...surahs.values,
        ...juzs.values,
      ]) {
        if (matches(entry.$1)) {
          results.add((
            entry.$1,
            'صفحة ${entry.$2}',
            entry.$2,
          ));
        }
      }

      for (final page in widget.catalog.pages) {
        if (q.isEmpty ||
            matches('صفحة ${page.page}') ||
            page.ranges.any(
              (range) => matches(range.name),
            )) {
          results.add((
            'صفحة ${page.page}',
            'سورة ${page.ranges.first.name}',
            page.page,
          ));
        }
      }
    }

    final verseResults =
        _searchVerses && reference == null
            ? _verseIndex?.search(query) ??
                const <MushafVerseResult>[]
            : const <MushafVerseResult>[];

    final showStatus =
        _searchVerses &&
        (_verseLoading || _verseFailed);

    final resultCount =
        results.length +
        verseResults.length +
        (showStatus ? 1 : 0);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'الفهرس · الصفحات المتاحة',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            TextField(
              onChanged: _onQueryChanged,
              decoration: InputDecoration(
                labelText: _fullCatalog
                    ? 'ابحث عن آية أو سورة أو جزء أو صفحة'
                    : 'ابحث باسم السورة أو رقم الجزء أو الصفحة',
                prefixIcon: const Icon(Icons.search),
              ),
            ),
            if (widget.catalog.pages.length > 4)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text(
                  'للبحث برقم آية: اكتب رقم السورة ثم : ثم رقم الآية، مثل 2:255',
                ),
              ),
            Flexible(
              child: resultCount == 0
                  ? const Center(
                      child: Text('لا توجد نتائج'),
                    )
                  : ListView.builder(
                      key: const ValueKey(
                        'mushaf_index_results',
                      ),
                      shrinkWrap: true,
                      itemCount: resultCount,
                      itemBuilder: (context, i) {
                        if (i < results.length) {
                          final result = results[i];

                          return ListTile(
                            title: Text(result.$1),
                            subtitle: Text(result.$2),
                            onTap: () => Navigator.pop(
                              context,
                              result.$3,
                            ),
                          );
                        }

                        final verseIndex =
                            i - results.length;

                        if (verseIndex < verseResults.length) {
                          final verse =
                              verseResults[verseIndex];

                          return ListTile(
                            key: ValueKey(
                              'mushaf_verse_${verse.surah}_${verse.verse}',
                            ),
                            title: Text(
                              verse.uthmani,
                              textDirection: TextDirection.rtl,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    fontFamily: 'Amiri',
                                    height: 1.8,
                                  ),
                            ),
                            subtitle: Text(
                              'سورة ${verse.surahName} · الآية ${verse.verse} · صفحة ${verse.page}',
                              textDirection: TextDirection.rtl,
                            ),
                            onTap: () => Navigator.pop(
                              context,
                              verse.page,
                            ),
                          );
                        }

                        if (_verseLoading) {
                          return const Padding(
                            padding: EdgeInsets.all(16),
                            child: Center(
                              child: CircularProgressIndicator(),
                            ),
                          );
                        }

                        return ListTile(
                          title: const Text(
                            'تعذر تحميل البحث عن الآيات',
                          ),
                          trailing: TextButton(
                            onPressed: _loadVerseIndex,
                            child: const Text(
                              'إعادة المحاولة',
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}