import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/mushaf_trial_index.dart';
import '../data/mushaf_catalog.dart';
import '../data/mushaf_verse_search.dart';
import '../data/mushaf_review_marks.dart';

class MushafIndexTarget {
  const MushafIndexTarget(this.page, {this.surah, this.verse, this.word, this.highlightText = false});

  final int page;
  final int? surah;
  final int? verse;
  final int? word;
  final bool highlightText;
}

Future<int?> showTrialIndex(
  BuildContext context, {
  MushafCatalog? catalog,
  Future<MushafVerseSearchIndex> Function(MushafCatalog)? verseLoader,
}) async =>
    (await showMushafIndex(
      context,
      catalog: catalog,
      verseLoader: verseLoader,
    ))?.page;

Future<MushafIndexTarget?> showMushafIndex(
  BuildContext context, {
  MushafCatalog? catalog,
  Future<MushafVerseSearchIndex> Function(MushafCatalog)? verseLoader,
  List<MushafReviewMark> reviewMarks = const [],
}) =>
    showModalBottomSheet<MushafIndexTarget>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      showDragHandle: true,
      builder: (_) => _TrialIndex(
        catalog: catalog ?? trialCatalog,
        verseLoader: verseLoader,
        reviewMarks: reviewMarks,
      ),
    );

class _TrialIndex extends StatefulWidget {
  const _TrialIndex({
    required this.catalog,
    this.verseLoader,
    this.reviewMarks = const [],
  });

  final MushafCatalog catalog;
  final List<MushafReviewMark> reviewMarks;
  final Future<MushafVerseSearchIndex> Function(MushafCatalog)?
      verseLoader;

  @override
  State<_TrialIndex> createState() => _TrialIndexState();
}

class _TrialIndexState extends State<_TrialIndex> {
  String query = '';
  bool _selectingResult = false;

  Future<void> _selectResult(MushafIndexTarget target) async {
    if (_selectingResult || !mounted) return;
    _selectingResult = true;

    FocusScope.of(context).unfocus();

    try {
      await SystemChannels.textInput
          .invokeMethod<void>('TextInput.hide');
    } on PlatformException {
      // Focus has already been released.
    } on MissingPluginException {
      // Focus has already been released.
    }

    if (!mounted) return;

    if (ModalRoute.of(context)?.isCurrent != true) {
      _selectingResult = false;
      return;
    }

    Navigator.of(context).pop(target);
  }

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

    }
    for (final entry in widget.catalog.juzStartPages.entries) {
      juzs[entry.key] = ('الجزء ${entry.key}', entry.value);
    }

    bool matches(String value) =>
        q.isEmpty || normalize(value).contains(q);

    final reference = RegExp(
      r'^(\d{1,3})\s*[:：]\s*(\d{1,3})$',
    ).firstMatch(q);

    final results = <(String, String, MushafIndexTarget)>[];

    for (final mark in widget.reviewMarks) {
      final entry = widget.catalog.page(mark.page);
      if (entry == null) continue;
      final ranges = entry.ranges.where((range) => range.surah == mark.surah &&
          mark.verse >= range.firstVerse && mark.verse <= range.lastVerse);
      if (ranges.isEmpty) continue;
      final label = 'علامات المراجعة · ${ranges.first.name} · الآية ${mark.verse}';
      if (matches(label)) {
        results.add((label, 'صفحة ${mark.page} · الكلمة ${mark.word}',
          MushafIndexTarget(mark.page, surah: mark.surah, verse: mark.verse, word: mark.word)));
      }
    }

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
              MushafIndexTarget(
                page.page,
                surah: surah,
                verse: verse,
                highlightText: true,
              ),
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
            MushafIndexTarget(entry.$2),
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
            MushafIndexTarget(page.page),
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
              'البحث في المصحف',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              onChanged: _onQueryChanged,
              decoration: InputDecoration(
                hintText: _fullCatalog
                    ? 'ابحث عن آية أو سورة أو جزء أو صفحة'
                    : 'ابحث باسم السورة أو رقم الجزء أو الصفحة',
                prefixIcon: const Icon(Icons.search),
              ),
            ),
            if (widget.catalog.pages.length > 4)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                child: Text(
                  'للبحث برقم آية: اكتب رقم السورة ثم : ثم رقم الآية، مثل 2:255',
                ),
              ),
            Flexible(
              child: resultCount == 0
                  ? const Center(
                      child: Text('لا توجد نتائج'),
                    )
                  : ListView.separated(
                      key: const ValueKey(
                        'mushaf_index_results',
                      ),
                      shrinkWrap: true,
                      itemCount: resultCount,
                       separatorBuilder: (context, i) => Divider(
                         height: 1,
                         color: Theme.of(context).dividerColor.withValues(alpha: .45),
                       ),
                      itemBuilder: (context, i) {
                        if (i < results.length) {
                          final result = results[i];

                          return ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            title: Text(result.$1),
                            subtitle: Text(result.$2),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _selectResult(result.$3),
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
                            onTap: () => _selectResult(
                              MushafIndexTarget(
                                verse.page,
                                surah: verse.surah,
                                verse: verse.verse,
                                highlightText: true,
                              ),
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
