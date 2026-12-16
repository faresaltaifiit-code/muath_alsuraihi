import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../tasmee/tasmee_review.dart' show ayahCountLabel;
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
      useSafeArea: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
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
  final _field = TextEditingController();
  final _scroll = ScrollController();
  String query = '';

  @override
  void dispose() {
    _field.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _clear() {
    _field.clear();
    _onQueryChanged('');
  }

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
    // Another search starts again from its first result.
    if (_scroll.hasClients) _scroll.jumpTo(0);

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

    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.textTheme.bodyLarge?.color;
    final green = dark
        ? Color.lerp(AppColors.emerald, Colors.white, .35)!
        : AppColors.emerald;
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    // A phone on its side, or with its keyboard open, has no room for a title.
    final compact = MediaQuery.sizeOf(context).height - insets < 420;
    final close = IconButton(
      tooltip: 'إغلاق',
      onPressed: () => Navigator.of(context).maybePop(),
      icon: const Icon(Icons.close_rounded),
    );
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: color, width: width),
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: insets),
        child: Column(
          children: [
            if (!compact)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 2),
                child: Row(
                  children: [
                    const SizedBox(width: 48),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'البحث في المصحف',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                    ),
                    close,
                  ],
                ),
              ),
            // The key keeps the keyboard open when the title comes or goes.
            Padding(
              key: const ValueKey('mushaf_index_field'),
              padding: EdgeInsets.fromLTRB(compact ? 4 : 16, compact ? 8 : 4, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _field,
                      onChanged: _onQueryChanged,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: theme.colorScheme.surface,
                        enabledBorder: border(theme.dividerColor, 1),
                        focusedBorder: border(green, 1.4),
                        hintText: _fullCatalog
                            ? 'ابحث عن آية أو سورة أو جزء أو صفحة'
                            : 'ابحث باسم السورة أو رقم الجزء أو الصفحة',
                        prefixIcon: Icon(Icons.search_rounded, color: green),
                        suffixIcon: query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'مسح',
                                onPressed: _clear,
                                icon: const Icon(Icons.cancel, size: 21),
                              ),
                      ),
                    ),
                  ),
                  if (compact) close,
                ],
              ),
            ),
            if (verseResults.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 10, 22, 8),
                child: Row(
                  spacing: 12,
                  children: [
                    Text(
                      ayahCountLabel(verseResults.length),
                      key: const ValueKey('mushaf_verse_count'),
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'اضغط الآية لتفتح في المصحف',
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              )
            else if (!compact && widget.catalog.pages.length > 4)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 10, 22, 8),
                child: Text(
                  'للبحث برقم آية: اكتب رقم السورة ثم : ثم رقم الآية، مثل 2:255',
                  style: theme.textTheme.bodyMedium,
                ),
              )
            else
              const SizedBox(height: 8),
            // Always as tall as the page: the sheet does not jump while typing.
            Expanded(
              child: resultCount == 0
                  ? const Center(
                      child: Text('لا توجد نتائج'),
                    )
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Material(
                        color: theme.colorScheme.surface,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(22),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ListView.separated(
                          key: const ValueKey('mushaf_index_results'),
                          controller: _scroll,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          itemCount: resultCount,
                          separatorBuilder: (context, i) => Divider(
                            height: 1,
                            indent: 16,
                            endIndent: 16,
                            color: theme.dividerColor,
                          ),
                          itemBuilder: (context, i) {
                            if (i < results.length) {
                              final result = results[i];
                              return ListTile(
                                dense: true,
                                title: Text(result.$1),
                                subtitle: Text(result.$2),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                ),
                                onTap: () => _selectResult(result.$3),
                              );
                            }

                            final at = i - results.length;
                            if (at < verseResults.length) {
                              final verse = verseResults[at];
                              return _VerseTile(
                                key: ValueKey(
                                  'mushaf_verse_${verse.surah}_${verse.verse}',
                                ),
                                verse: verse,
                                query: query,
                                ink: ink,
                                green: green,
                                strong: dark ? green : AppColors.forestGreen,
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
                              title: const Text('تعذر تحميل البحث عن الآيات'),
                              trailing: TextButton(
                                onPressed: _loadVerseIndex,
                                child: const Text('إعادة المحاولة'),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An ayah found, with the words searched for standing out in it.
class _VerseTile extends StatelessWidget {
  const _VerseTile({
    super.key,
    required this.verse,
    required this.query,
    required this.ink,
    required this.green,
    required this.strong,
    required this.onTap,
  });

  final MushafVerseResult verse;
  final String query;
  final Color? ink;
  final Color green, strong;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final words = verse.displayWords;
    final matched = verse.matchedWords(query);
    final style = Theme.of(context).textTheme.bodyMedium;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Text(
                    '${verse.surahName} · ${verse.verse}',
                    semanticsLabel:
                        'سورة ${verse.surahName}، الآية ${verse.verse}',
                    style: style?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: green,
                    ),
                  ),
                ),
                Text(
                  'صفحة ${verse.page}',
                  style: style?.copyWith(color: AppColors.goldAccent),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text.rich(
              TextSpan(
                children: [
                  for (final (i, word) in words.indexed) ...[
                    if (i > 0) const TextSpan(text: ' '),
                    TextSpan(
                      text: word,
                      style: matched.contains(i)
                          ? TextStyle(
                              color: strong,
                              fontWeight: FontWeight.w700,
                            )
                          : null,
                    ),
                  ],
                ],
              ),
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: 21,
                // Room for the stop signs, which stand high above their word.
                height: 2.1,
                color: matched.isEmpty ? ink : ink?.withValues(alpha: .66),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
