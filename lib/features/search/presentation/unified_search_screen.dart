import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/western_digits.dart';
import '../../../data/models/surah_model.dart';
import '../../../providers/recitations_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../azkar/azkar_screen.dart';
import '../../mushaf/data/mushaf_catalog.dart';
import '../../mushaf/data/mushaf_full_catalog.dart';
import '../../mushaf/data/mushaf_verse_search.dart';
import '../../mushaf/presentation/mushaf_trial_index_sheet.dart';
import '../../player/presentation/player_screen.dart';
import '../../tasmee/tasmee_review.dart' show ayahCountLabel;
import '../../tasmee/tasmee_screen.dart';

enum _Filter {
  all('الكل'),
  surahs('السور'),
  ayahs('الآيات'),
  adhkar('الأذكار');

  const _Filter(this.label);
  final String label;
}

typedef SearchedSurah = ({int number, String name, int ayahs, int page});

final List<SearchedSurah> _surahs = () {
  final found = <int, SearchedSurah>{};
  for (final page in fullMushafCatalog.pages) {
    for (final range in page.ranges) {
      found[range.surah] = (
        number: range.surah,
        name: range.name,
        ayahs: range.lastVerse,
        page: found[range.surah]?.page ?? page.page,
      );
    }
  }
  return found.values.toList();
}();

/// The surahs [query] names, the nearest first: the whole name, then names that
/// begin with it, then names that hold it. A number names one surah.
@visibleForTesting
List<SearchedSurah> searchSurahs(String query) {
  var wanted = normalizeVerseQuery(query);
  if (wanted.startsWith('سورة ')) wanted = wanted.substring(5);
  if (wanted.isEmpty) return const [];
  final number = int.tryParse(wanted);
  if (number != null) {
    return [for (final surah in _surahs) if (surah.number == number) surah];
  }
  int? rank(String name) {
    final bare = name.startsWith('ال') ? name.substring(2) : name;
    if (name == wanted || bare == wanted) return 0;
    if (name.startsWith(wanted) || bare.startsWith(wanted)) return 1;
    return name.contains(wanted) ? 2 : null;
  }

  final ranked = [
    for (final surah in _surahs)
      if (rank(normalizeVerseQuery(surah.name)) case final place?)
        (place: place, surah: surah),
  ]..sort((a, b) => a.place != b.place
      ? a.place.compareTo(b.place)
      : a.surah.number.compareTo(b.surah.number));
  return [for (final found in ranked) found.surah];
}

/// One search for the whole app: surahs to read, hear or recite, ayahs by their
/// words or number, and the adhkar. Works without a connection.
class UnifiedSearchScreen extends StatefulWidget {
  const UnifiedSearchScreen({super.key, required this.onRead});

  /// Opens the Mushaf, which lies under this page.
  final ValueChanged<MushafIndexTarget> onRead;

  @override
  State<UnifiedSearchScreen> createState() => _UnifiedSearchScreenState();
}

class _UnifiedSearchScreenState extends State<UnifiedSearchScreen> {
  /// What the page of all results shows of each kind before «عرض الكل».
  static const _few = 4;

  final _field = TextEditingController();
  final _scroll = ScrollController();
  String _query = '';
  _Filter _filter = _Filter.all;
  MushafVerseSearchIndex? _verses;
  List<Dhikr> _adhkar = const [];
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      // The page opens first: the text is read while the keyboard comes up.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      final verses = await MushafVerseSearchIndex.load(fullMushafCatalog);
      final adhkar = await loadAllAdhkar();
      if (mounted) {
        setState(() {
          _verses = verses;
          _adhkar = adhkar;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _field.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _type(String value) {
    setState(() => _query = value.trim());
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _choose(_Filter filter) {
    setState(() => _filter = filter);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _read(MushafIndexTarget target) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop();
    widget.onRead(target);
  }

  void _push(Widget screen) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  void _recite(SearchedSurah surah) => _push(TasmeeScreen(
      passage: (surah: surah.number, first: 1, last: surah.ayahs)));

  SurahModel? _recitation(int number) => context
      .read<RecitationsProvider>()
      .surahs
      .where((item) => item.number == number && item.available)
      .firstOrNull;

  /// The one ayah named as «18:10» or «الكهف 10».
  MushafVerseResult? _named(List<SearchedSurah> Function(String) surahsOf) {
    final named = RegExp(r'^(.+?)\s*[:：\s]\s*(\d{1,3})$')
        .firstMatch(normalizeMushafSearch(_query));
    if (named == null) return null;
    final surah = surahsOf(named[1]!).firstOrNull?.number;
    final ayah = int.parse(named[2]!);
    return _verses?.verses
        .where((item) => item.surah == surah && item.verse == ayah)
        .firstOrNull;
  }

  List<Widget Function(BuildContext)> _results() {
    final rows = <Widget Function(BuildContext)>[];
    final all = _filter == _Filter.all;
    bool shows(_Filter kind) => all || _filter == kind;

    void section(_Filter kind, List<Widget Function(BuildContext)> found,
        {int few = _few}) {
      if (found.isEmpty || !shows(kind)) return;
      if (all) {
        rows.add((_) => _Heading(kind.label,
            onAll: found.length > few ? () => _choose(kind) : null));
      }
      rows.addAll(all ? found.take(few) : found);
    }

    final surahs = searchSurahs(_query);
    final page = int.tryParse(normalizeMushafSearch(_query));
    section(_Filter.surahs, [
      for (final (i, surah) in surahs.indexed)
        if (i == 0) ...[
          (_) => _ResultCard(
                icon: Icons.auto_stories_outlined,
                title: 'اقرأ سورة ${surah.name}',
                subtitle: 'صفحة ${surah.page} · ${ayahCountLabel(surah.ayahs)}',
                onTap: () => _read(MushafIndexTarget(surah.page)),
              ),
          if (_recitation(surah.number) case final recitation?)
            (_) => _ResultCard(
                  icon: Icons.headphones_rounded,
                  color: AppColors.goldAccent,
                  title: 'استمع لسورة ${surah.name}',
                  subtitle: 'بصوت القارئ معاذ السريحي',
                  onTap: () => _push(PlayerScreen(surah: recitation)),
                ),
          (_) => _ResultCard(
                icon: Icons.mic_none_rounded,
                title: 'سمّع سورة ${surah.name}',
                subtitle: 'من حفظك',
                onTap: () => _recite(surah),
              ),
        ] else
          (_) => _ResultCard(
                icon: Icons.auto_stories_outlined,
                title: 'سورة ${surah.name}',
                subtitle: 'صفحة ${surah.page} · ${ayahCountLabel(surah.ayahs)}',
                onTap: () => _read(MushafIndexTarget(surah.page)),
              ),
      if (page != null && page >= 1 && page <= 604)
        (_) => _ResultCard(
              icon: Icons.find_in_page_outlined,
              title: 'صفحة $page',
              subtitle: 'سورة ${fullMushafCatalog.page(page)!.ranges.first.name}'
                  ' · الجزء ${fullMushafCatalog.page(page)!.juz}',
              onTap: () => _read(MushafIndexTarget(page)),
            ),
    ], few: 5);

    final named = _named(searchSurahs);
    final worded = RegExp('[\u0621-\u064a]').hasMatch(normalizeVerseQuery(_query));
    section(_Filter.ayahs, [
      for (final verse in [
        ?named,
        if (worded && named == null) ...?_verses?.search(_query),
      ])
        (_) => _ResultCard(
              icon: Icons.menu_book_outlined,
              body: MushafFoundVerse(verse: verse, query: _query, fontSize: 20),
              subtitle: 'سورة ${verse.surahName} · الآية ${verse.verse}',
              onTap: () => _read(MushafIndexTarget(verse.page,
                  surah: verse.surah, verse: verse.verse)),
            ),
    ]);

    section(_Filter.adhkar, [
      if (worded)
        for (final dhikr in searchAdhkar(_adhkar, _query))
          (_) => _ResultCard(
                icon: Icons.wb_twilight,
                color: AppColors.goldAccent,
                body: Text.rich(dhikrDisplaySpan(dhikr, 20),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontFamily: 'Amiri', fontSize: 20, height: 1.8)),
                subtitle:
                    '${dhikrSectionTitle(dhikr.categories.first)} · ${westernDigits(dhikr.source)}',
                onTap: () => _push(AzkarScreen(
                    initialCategory: dhikr.categories.first,
                    initialDhikr: dhikr.id)),
              ),
    ]);
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = _query.isEmpty ? const <Widget Function(BuildContext)>[] : _results();
    final loading = _verses == null && !_failed;
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: color, width: width),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('البحث')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: TextField(
                controller: _field,
                autofocus: true,
                onChanged: _type,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  fillColor: theme.colorScheme.surface,
                  enabledBorder: border(theme.dividerColor, 1),
                  focusedBorder: border(AppColors.emerald, 1.4),
                  hintText: 'سورة أو آية أو ذكر',
                  prefixIcon: const Icon(Icons.search_rounded, color: AppColors.emerald),
                  suffixIcon: _field.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'مسح',
                          onPressed: () {
                            _field.clear();
                            _type('');
                          },
                          icon: const Icon(Icons.cancel, size: 21),
                        ),
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                spacing: 8,
                children: [
                  for (final filter in _Filter.values)
                    AppFilterChip(
                      label: filter.label,
                      selected: filter == _filter,
                      onSelected: () => _choose(filter),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _query.isEmpty
                              ? 'اكتب اسم سورة، أو كلمات من آية أو ذكر،\nأو رقم الآية مثل: الكهف 10'
                              : loading
                                  ? 'لحظة…'
                                  : _failed
                                      ? 'تعذر تحميل البحث'
                                      : 'لا توجد نتائج',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      itemCount: rows.length,
                      itemBuilder: (context, i) => rows[i](context),
                    ),
            ),
            if (_failed)
              TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.onAll});
  final String title;
  final VoidCallback? onAll;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
                child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
            if (onAll != null)
              TextButton(onPressed: onAll, child: const Text('عرض الكل')),
          ],
        ),
      );
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.icon,
    required this.subtitle,
    required this.onTap,
    this.color = AppColors.emerald,
    this.title,
    this.body,
  });
  final IconData icon;
  final Color color;
  final String? title;
  final Widget? body;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              spacing: 12,
              children: [
                TintedIconTile(icon: icon, color: color, size: 42),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title case final title?) TileTitle(title),
                      ?body,
                      Text(subtitle,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontSize: 12.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
