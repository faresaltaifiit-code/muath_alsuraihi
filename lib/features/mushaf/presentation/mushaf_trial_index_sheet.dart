import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../tasmee/tasmee_review.dart' show ayahCountLabel;
import '../data/mushaf_trial_index.dart';
import '../data/mushaf_catalog.dart';
import '../data/mushaf_verse_search.dart';
import '../data/mushaf_review_marks.dart';
import '../data/mushaf_side_marks.dart';

/// The ways through the Mushaf that its index lists.
enum MushafIndexTab {
  surahs('السور'),
  juzs('الأجزاء'),
  hizbs('الأحزاب');

  const MushafIndexTab(this.label);
  final String label;
}

class MushafIndexTarget {
  const MushafIndexTarget(this.page, {this.surah, this.verse, this.word});

  final int page;
  final int? surah;
  final int? verse;
  final int? word;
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
  MushafIndexTab tab = MushafIndexTab.surahs,
  bool focusSearch = false,
}) =>
    showModalBottomSheet<MushafIndexTarget>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      // Painted here, so it follows the phone turning dark while it is open.
      builder: (context) => Material(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: _TrialIndex(
          catalog: catalog ?? trialCatalog,
          verseLoader: verseLoader,
          reviewMarks: reviewMarks,
          tab: tab,
          focusSearch: focusSearch,
        ),
      ),
    );

class _TrialIndex extends StatefulWidget {
  const _TrialIndex({
    required this.catalog,
    this.verseLoader,
    this.reviewMarks = const [],
    this.tab = MushafIndexTab.surahs,
    this.focusSearch = false,
  });

  final MushafIndexTab tab;
  final bool focusSearch;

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
  late MushafIndexTab _tab = widget.tab;

  /// Number, name, ayahs and first page of every surah.
  late final List<(int, String, int, int)> _surahs = () {
    final found = <int, (int, String, int, int)>{};
    for (final page in widget.catalog.pages) {
      for (final range in page.ranges) {
        final first = found[range.surah];
        found[range.surah] =
            (range.surah, range.name, range.lastVerse, first?.$4 ?? page.page);
      }
    }
    return found.values.toList();
  }();

  late final Map<int, int> _juzs = widget.catalog.juzStartPages;

  String _surahName(int surah) =>
      _surahs.firstWhere((entry) => entry.$1 == surah).$2;

  String _juzSurah(int juz) => _fullCatalog
      ? _surahName(mushafJuzStarts[juz - 1].$1)
      : widget.catalog.page(_juzs[juz]!)!.ranges.first.name;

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

  String _hizbPlace(int hizb) =>
      '${_surahName(mushafHizbStart(hizb).$1)} · الجزء ${(hizb + 1) ~/ 2}';

  void _selectTab(MushafIndexTab tab) {
    if (tab == _tab) return;
    setState(() => _tab = tab);
  }

  void _openPage(int page) => _selectResult(MushafIndexTarget(page));

  Widget _juzList(Color green) {
    final tiles = [
      for (final (i, MapEntry(key: juz, value: page)) in _juzs.entries.indexed)
        _JuzTile(
          juz: juz,
          place: '${_juzSurah(juz)} · صفحة $page',
          // Green and gold alternate like the squares of the home page.
          color: (i ~/ 2 + i).isEven ? AppColors.goldAccent : green,
          onTap: () => _openPage(page),
        ),
    ];
    return ListView.separated(
      key: const ValueKey('mushaf_index_juzs'),
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      itemCount: (tiles.length + 1) ~/ 2,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) => SquarePair(
        tiles[i * 2],
        i * 2 + 1 < tiles.length ? tiles[i * 2 + 1] : const SizedBox.shrink(),
      ),
    );
  }

  Widget _hizbList(Color green) => ListView.separated(
        key: const ValueKey('mushaf_index_hizbs'),
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        itemCount: 60,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, i) => _HizbCard(
          hizb: i + 1,
          place: _hizbPlace(i + 1),
          color: green,
          onPage: _openPage,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final q = normalize(query);

    bool matches(String value) =>
        q.isEmpty || normalize(value).contains(q);

    final reference = RegExp(
      r'^(\d{1,3})\s*[:：]\s*(\d{1,3})$',
    ).firstMatch(q);

    // A number alone names one page, juz, hizb or surah, not all that hold it.
    final number = int.tryParse(q);

    final results = <_IndexEntry>[];

    for (final mark in widget.reviewMarks) {
      final entry = widget.catalog.page(mark.page);
      if (entry == null) continue;
      final ranges = entry.ranges.where((range) => range.surah == mark.surah &&
          mark.verse >= range.firstVerse && mark.verse <= range.lastVerse);
      if (ranges.isEmpty) continue;
      final label = 'علامات المراجعة · ${ranges.first.name} · الآية ${mark.verse}';
      if (matches(label)) {
        results.add((
          number: null,
          title: label,
          subtitle: 'الكلمة ${mark.word}',
          target: MushafIndexTarget(mark.page, surah: mark.surah, verse: mark.verse, word: mark.word),
        ));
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
              number: surah,
              title: 'سورة ${range.name} · الآية $verse',
              subtitle: '',
              target: MushafIndexTarget(
                page.page,
                surah: surah,
                verse: verse,
              ),
            ));
          }
        }
      }
    } else {
      bool found(int value, String label) =>
          number == null ? matches(label) : number == value;

      for (final (surah, name, verses, page) in _surahs) {
        if (found(surah, 'سورة $name')) {
          results.add((
            number: surah,
            title: 'سورة $name',
            subtitle: ayahCountLabel(verses),
            target: MushafIndexTarget(page),
          ));
        }
      }
      // The surahs are already the first tab.
      if (q.isNotEmpty) {
        for (final MapEntry(key: juz, value: page) in _juzs.entries) {
          if (found(juz, 'الجزء $juz')) {
            results.add((
              number: juz,
              title: 'الجزء $juz',
              subtitle: _juzSurah(juz),
              target: MushafIndexTarget(page),
            ));
          }
        }
        if (_fullCatalog) {
          for (var hizb = 1; hizb <= 60; hizb++) {
            if (found(hizb, 'الحزب $hizb')) {
              results.add((
                number: hizb,
                title: 'الحزب $hizb',
                subtitle: _hizbPlace(hizb),
                target: MushafIndexTarget(mushafQuarterPage(hizb, 0)),
              ));
            }
          }
        }
        for (final page in widget.catalog.pages) {
          if (found(page.page, 'صفحة ${page.page}')) {
            results.add((
              number: null,
              title: 'صفحة ${page.page}',
              subtitle: 'سورة ${page.ranges.first.name}',
              target: MushafIndexTarget(page.page),
            ));
          }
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
    final green = dark
        ? Color.lerp(AppColors.emerald, Colors.white, .35)!
        : AppColors.emerald;
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    // A phone on its side, or with its keyboard open, has no room for a title.
    final compact = MediaQuery.sizeOf(context).height - insets < 420;
    final close = IconButton(
      tooltip: 'إغلاق',
      onPressed: () => Navigator.of(context).maybePop(),
      icon: const BackButtonIcon(),
    );
    final browsing = q.isEmpty;
    final showTabs = browsing && _juzs.length > 1 &&
        // With the keyboard open on its side a phone has room for the list only.
        MediaQuery.sizeOf(context).height - insets > 260;
    final tab = browsing ? _tab : null;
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
                    close,
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'فهرس المصحف',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
            // The key keeps the keyboard open when the title comes or goes.
            Padding(
              key: const ValueKey('mushaf_index_field'),
              padding: EdgeInsets.fromLTRB(compact ? 4 : 16, compact ? 8 : 4, 16, 0),
              child: Row(
                children: [
                  if (compact) close,
                  Expanded(
                    child: TextField(
                      controller: _field,
                      autofocus: widget.focusSearch,
                      onChanged: _onQueryChanged,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: theme.colorScheme.surface,
                        enabledBorder: border(theme.dividerColor, 1),
                        focusedBorder: border(green, 1.4),
                        hintText: _fullCatalog
                            ? 'ابحث عن آية أو سورة أو صفحة'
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
            else if (showTabs)
              Padding(
                padding: EdgeInsets.fromLTRB(16, compact ? 8 : 12, 16, compact ? 8 : 12),
                child: _IndexTabs(
                  selected: _tab,
                  tabs: [
                    MushafIndexTab.surahs,
                    MushafIndexTab.juzs,
                    if (_fullCatalog) MushafIndexTab.hizbs,
                  ],
                  onSelected: _selectTab,
                ),
              )
            else
              const SizedBox(height: 12),
            // Always as tall as the page: the sheet does not jump while typing.
            Expanded(
              child: tab == MushafIndexTab.juzs
                  ? _juzList(green)
                  : tab == MushafIndexTab.hizbs
                  ? _hizbList(green)
                  : resultCount == 0
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'لا توجد نتائج\nللبحث برقم آية اكتب رقم السورة ثم : ثم رقم الآية، مثل 2:255',
                          textAlign: TextAlign.center,
                        ),
                      ),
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
                              return _IndexRow(
                                number: result.number,
                                color: AppColors.goldAccent,
                                title: browsing && result.title.startsWith('سورة ')
                                    ? result.title.substring(5)
                                    : result.title,
                                subtitle: result.subtitle,
                                page: result.target.page,
                                onTap: () => _selectResult(result.target),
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
                                green: green,
                                onTap: () => _selectResult(
                                  MushafIndexTarget(
                                    verse.page,
                                    surah: verse.surah,
                                    verse: verse.verse,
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

typedef _IndexEntry = ({
  int? number,
  String title,
  String subtitle,
  MushafIndexTarget target,
});

class _IndexTabs extends StatelessWidget {
  const _IndexTabs({
    required this.selected,
    required this.tabs,
    required this.onSelected,
  });
  final MushafIndexTab selected;
  final List<MushafIndexTab> tabs;
  final ValueChanged<MushafIndexTab> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Material(
      color: dark ? AppColors.darkSecondarySurface : const Color(0xFFEAE2CF),
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (final tab in tabs)
              Expanded(
                child: Semantics(
                  selected: tab == selected,
                  button: true,
                  child: Material(
                    color: tab != selected
                        ? Colors.transparent
                        : dark ? AppColors.emerald : AppColors.forestGreen,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onSelected(tab),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            tab.label,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: tab == selected
                                  ? (dark ? Colors.white : AppColors.softGold)
                                  : theme.textTheme.bodyMedium?.color,
                            ),
                          ),
                        ),
                      ),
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

/// A number inside the outlined star of the app.
class _StarNumber extends StatelessWidget {
  const _StarNumber(this.number, this.color);
  final int number;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _StarNumberPainter(color),
        child: SizedBox.square(
          dimension: 42,
          child: Padding(
            padding: const EdgeInsets.all(9),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$number',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontSize: 14,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ),
        ),
      );
}

class _StarNumberPainter extends CustomPainter {
  const _StarNumberPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final star = Path()
      ..addPolygon([
        for (var i = 0; i < 16; i++)
          size.center(Offset.zero) +
              Offset.fromDirection(i * math.pi / 8 - math.pi / 2,
                  (size.width / 2 - 1) * (i.isEven ? 1 : .78)),
      ], true);
    canvas.drawPath(star, Paint()..color = color.withValues(alpha: .12));
    canvas.drawPath(
      star,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );
  }

  @override
  bool shouldRepaint(_StarNumberPainter oldDelegate) => oldDelegate.color != color;
}

class _PageNumber extends StatelessWidget {
  const _PageNumber(this.page);
  final int page;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontSize: 12, height: 1.35, color: AppColors.goldAccent);
    return Text.rich(
      TextSpan(children: [
        const TextSpan(text: 'صفحة\n'),
        TextSpan(
          text: '$page',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ]),
      style: style,
      textAlign: TextAlign.center,
    );
  }
}

/// A surah, juz, hizb or page with where it opens.
class _IndexRow extends StatelessWidget {
  const _IndexRow({
    required this.number,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.page,
    required this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
  });
  final int? number;
  final Color color;
  final String title;
  final String subtitle;
  final int page;
  final VoidCallback onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: padding,
        child: Row(
          spacing: 13,
          children: [
            if (number case final value?)
              _StarNumber(value, color)
            else
              SizedBox.square(
                dimension: 42,
                child: Icon(Icons.menu_book_rounded, color: color, size: 24),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontSize: 21, height: 1.45)),
                  if (subtitle.isNotEmpty)
                    Text(subtitle,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(fontSize: 12.5)),
                ],
              ),
            ),
            _PageNumber(page),
          ],
        ),
      ),
    );
  }
}

class _JuzTile extends StatelessWidget {
  const _JuzTile({
    required this.juz,
    required this.place,
    required this.color,
    required this.onTap,
  });
  final int juz;
  final String place;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            PositionedDirectional(
                end: -30, bottom: -34, child: StarOrnament(color: color, size: 90)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 12),
              child: Row(
                spacing: 8,
                children: [
                  _StarNumber(juz, color),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('الجزء $juz',
                              style: theme.textTheme.titleMedium
                                  ?.copyWith(fontSize: 19)),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(place,
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(fontSize: 12)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A hizb, and the three quarters marked after its start.
class _HizbCard extends StatelessWidget {
  const _HizbCard({
    required this.hizb,
    required this.place,
    required this.color,
    required this.onPage,
  });
  final int hizb;
  final String place;
  final Color color;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final start = mushafQuarterPage(hizb, 0);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _IndexRow(
            number: hizb,
            color: color,
            title: 'الحزب $hizb',
            subtitle: place,
            page: start,
            onTap: () => onPage(start),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Row(
              spacing: 7,
              children: [
                for (final (i, label) in const ['الربع', 'النصف', 'ثلاثة أرباع'].indexed)
                  Expanded(
                    child: Material(
                      color: color.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => onPage(mushafQuarterPage(hizb, i + 1)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text.rich(
                              TextSpan(children: [
                                TextSpan(text: '$label\n'),
                                TextSpan(
                                  text: 'صفحة ${mushafQuarterPage(hizb, i + 1)}',
                                  style: theme.textTheme.bodyMedium
                                      ?.copyWith(fontSize: 11.5),
                                ),
                              ]),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyLarge
                                  ?.copyWith(fontSize: 13, height: 1.5),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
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
    required this.green,
    required this.onTap,
  });

  final MushafVerseResult verse;
  final String query;
  final Color green;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
            MushafFoundVerse(verse: verse, query: query),
          ],
        ),
      ),
    );
  }
}

/// The text of an ayah, with the words of [query] standing out in it.
class MushafFoundVerse extends StatelessWidget {
  const MushafFoundVerse({
    super.key,
    required this.verse,
    required this.query,
    this.fontSize = 21,
  });
  final MushafVerseResult verse;
  final String query;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.textTheme.bodyLarge?.color;
    final matched = verse.matchedWords(query);
    final strong = TextStyle(
      color: theme.brightness == Brightness.dark
          ? Color.lerp(AppColors.emerald, Colors.white, .35)
          : AppColors.forestGreen,
      fontWeight: FontWeight.w700,
    );
    return Text.rich(
      TextSpan(
        children: [
          for (final (i, word) in verse.displayWords.indexed) ...[
            if (i > 0) const TextSpan(text: ' '),
            TextSpan(text: word, style: matched.contains(i) ? strong : null),
          ],
        ],
      ),
      textDirection: TextDirection.rtl,
      style: TextStyle(
        fontFamily: 'Amiri',
        fontSize: fontSize,
        // Room for the stop signs, which stand high above their word.
        height: 2.1,
        color: matched.isEmpty ? ink : ink?.withValues(alpha: .66),
      ),
    );
  }
}
