import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/arabic_count.dart';
import '../../../providers/player_provider.dart';
import '../../../providers/downloads_provider.dart';
import '../../../providers/recitations_provider.dart';
import '../../../data/models/surah_model.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../surahs/presentation/surahs_screen.dart';
import '../../mushaf/data/mushaf_catalog.dart';
import '../../mushaf/data/mushaf_full_catalog.dart';

/// The thirty parts, beside the surahs in the recitations tab.
class JuzScreen extends StatefulWidget {
  const JuzScreen({super.key});
  @override
  State<JuzScreen> createState() => _JuzScreenState();
}

class _JuzScreenState extends State<JuzScreen> {
  String _query = '';
  String _normalize(String input) => input.trim()
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll(RegExp('[\u064b-\u065f\u0670\u0640]'), '')
    .replaceAllMapped(RegExp('[٠-٩۰-۹]'), (match) {
      final code = match[0]!.codeUnitAt(0);
      return '${code - (code >= 0x6f0 ? 0x6f0 : 0x660)}';
    });

  @override
  Widget build(BuildContext context) {
    final downloads = context.watch<DownloadsProvider>();
    final recitations = context.watch<RecitationsProvider>();
    final currentNumber = context
        .select((PlayerProvider player) => player.currentSurah?.number);
    final q = _normalize(_query);
    final indices = List<int>.generate(_juzNames.length, (i) => i).where((i) =>
      q.isEmpty || _normalize(_juzNames[i]).contains(q) || '${i + 1}' == q || 'الجزء ${i + 1}' == q).toList();
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
            sliver: SliverToBoxAdapter(
              child: Column(
                children: [
                  AppSearchField(
                    hint: 'ابحث باسم الجزء أو رقمه',
                    onChanged: (value) => setState(() => _query = value),
                  ),
                  if (q.isEmpty) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        for (final number in _shortcutNumbers) ...[
                          if (number != _shortcutNumbers.first)
                            const SizedBox(width: 8),
                          Expanded(
                            child: AppFilterChip(
                              label: 'جزء ${_juzNames[number - 1]}',
                              expanded: true,
                              selected: false,
                              onSelected: () => _openJuz(context, number),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (indices.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: Text('لا توجد نتائج')),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
              sliver: SliverList.builder(
                itemCount: indices.length,
                itemBuilder: (context, row) {
                  final number = indices[row] + 1;
                  final name = _juzNames[number - 1];
                  final range = mushafJuzSurahRange(number);
                  final items = recitations.surahs
                      .where((item) => item.available && _contains(range, item.number))
                      .toList();
                  return _JuzRow(
                    index: row,
                    count: indices.length,
                    number: number,
                    name: name,
                    range: range,
                    nowPlaying: currentNumber != null && _contains(range, currentNumber),
                    onTap: () => _openJuz(context, number),
                    onDownload: () => _showJuzDownload(context, number, name, items),
                    downloaded: items.isNotEmpty && items.every(downloads.isDownloaded),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  void _openJuz(BuildContext context, int number) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
        SurahsScreen(juzNumber: number, title: 'جزء ${_juzNames[number - 1]}')));
  }

  void _showJuzDownload(BuildContext context, int number, String name, List<SurahModel> items) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _JuzDownloadSheet(number: number, name: name, items: items),
    );
  }
}

class _JuzRow extends StatelessWidget {
  const _JuzRow({required this.index, required this.count, required this.number, required this.name, required this.range, required this.nowPlaying, required this.onTap, required this.onDownload, required this.downloaded});
  final int index, count;
  final int number;
  final String name;
  final (int, int) range;
  final bool nowPlaying;
  final VoidCallback onTap;
  final VoidCallback onDownload;
  final bool downloaded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return JoinedRow(
      index: index,
      count: count,
      highlighted: nowPlaying,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 9, 14, 9),
          child: Row(
            children: [
              StarNumberBadge(number: number, inverted: nowPlaying),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('جزء $name', style: theme.textTheme.titleMedium?.copyWith(fontSize: AppText.card, height: 1.5, color: nowPlaying ? AppColors.darkText : null)),
                    Text(
                      nowPlaying ? 'تستمع الآن · الجزء $number' : 'الجزء $number · ${_surahName(range.$1)}${range.$1 == range.$2 ? '' : ' – ${_surahName(range.$2)}'}',
                      style: theme.textTheme.bodyMedium?.copyWith(color: nowPlaying ? AppColors.darkText.withValues(alpha: .85) : null, fontSize: AppText.small),
                    ),
                  ],
                ),
              ),
              if (nowPlaying) const _Equalizer() else ...[
                IconButton(
                  tooltip: 'تنزيل الجزء',
                  onPressed: onDownload,
                  style: downloaded ? null : IconButton.styleFrom(
                    minimumSize: const Size(36, 36),
                    foregroundColor: theme.textTheme.bodyMedium?.color,
                    side: BorderSide(color: theme.dividerColor),
                  ),
                  icon: Icon(downloaded ? Icons.check_rounded : Icons.download_rounded, size: downloaded ? 22 : 18, color: downloaded ? AppColors.emerald : null),
                ),
                const AppChevron(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _JuzDownloadSheet extends StatelessWidget {
  const _JuzDownloadSheet({required this.number, required this.name, required this.items});
  final int number;
  final String name;
  final List<SurahModel> items;

  @override
  Widget build(BuildContext context) {
    final downloads = context.watch<DownloadsProvider>();
    final done = items.where(downloads.isDownloaded).length;
    final totalSize = items.fold<int>(0, (value, item) => value + item.fileSizeBytes);
    final downloading = downloads.isDownloadingAll;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('تنزيل جزء $name', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text('الجزء $number · ${surahsCount(items.length)}'),
          const SizedBox(height: 20),
          Text(done == items.length ? 'كل سوره محمّلة' : 'المحمّل $done · الباقي ${surahsCount(items.length - done)}'),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: items.isEmpty ? 0 : done / items.length),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: mainButtonStyle,
            onPressed: downloading || done == items.length ? null : () => downloads.downloadAll(items),
            icon: downloading ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.download_rounded),
            label: Text(downloading ? 'جار التنزيل…' : 'تنزيل الجزء (${(totalSize / (1024 * 1024)).toStringAsFixed(1)} MB)'),
          ),
          if (downloading)
            TextButton.icon(
              onPressed: downloads.cancelDownloadAll,
              icon: const Icon(Icons.cancel_outlined),
              label: const Text('إلغاء التنزيل'),
            ),
        ]),
      ),
    );
  }
}

class _Equalizer extends StatefulWidget {
  const _Equalizer();
  @override
  State<_Equalizer> createState() => _EqualizerState();
}

class _EqualizerState extends State<_Equalizer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat(reverse: true);
  @override
  void dispose() { _controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => SizedBox(
          width: 16,
          height: 18,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [8.0, 16.0, 11.0].asMap().entries.map((entry) {
              final scale = .4 + ((entry.key + 1) * .16 + _controller.value).remainder(.6);
              return Container(width: 3, height: entry.value * scale, decoration: BoxDecoration(color: AppColors.softGold, borderRadius: BorderRadius.circular(2)));
            }).toList(),
          ),
        ),
      );
}

bool _contains((int, int) range, int surahNumber) => surahNumber >= range.$1 && surahNumber <= range.$2;
String _surahName(int number) => fullMushafCatalog.pages.expand((page) => page.ranges).firstWhere((range) => range.surah == number).name;
const _shortcutNumbers = [30, 29, 28, 1];
const _juzNames = [
  '\u0627\u0644\u0645', '\u0633\u064a\u0642\u0648\u0644', '\u062a\u0644\u0643 \u0627\u0644\u0631\u0633\u0644', '\u0644\u0646 \u062a\u0646\u0627\u0644\u0648\u0627', '\u0648\u0627\u0644\u0645\u062d\u0635\u0646\u0627\u062a',
  '\u0644\u0627 \u064a\u062d\u0628 \u0627\u0644\u0644\u0647', '\u0648\u0625\u0630\u0627 \u0633\u0645\u0639\u0648\u0627', '\u0648\u0644\u0648 \u0623\u0646\u0646\u0627', '\u0642\u0627\u0644 \u0627\u0644\u0645\u0644\u0623', '\u0648\u0627\u0639\u0644\u0645\u0648\u0627',
  '\u064a\u0639\u062a\u0630\u0631\u0648\u0646', '\u0648\u0645\u0627 \u0645\u0646 \u062f\u0627\u0628\u0629', '\u0648\u0645\u0627 \u0623\u0628\u0631\u0626', '\u0631\u0628\u0645\u0627', '\u0633\u0628\u062d\u0627\u0646 \u0627\u0644\u0630\u064a',
  '\u0642\u0627\u0644 \u0623\u0644\u0645', '\u0627\u0642\u062a\u0631\u0628', '\u0642\u062f \u0623\u0641\u0644\u062d', '\u0648\u0642\u0627\u0644 \u0627\u0644\u0630\u064a\u0646', '\u0623\u0645\u0646 \u062e\u0644\u0642',
  '\u0627\u062a\u0644 \u0645\u0627 \u0623\u0648\u062d\u064a', '\u0648\u0645\u0646 \u064a\u0642\u0646\u062a', '\u0648\u0645\u0627 \u0644\u064a', '\u0641\u0645\u0646 \u0623\u0638\u0644\u0645', '\u0625\u0644\u064a\u0647 \u064a\u0631\u062f',
  '\u062d\u0645', '\u0642\u0627\u0644 \u0641\u0645\u0627 \u062e\u0637\u0628\u0643\u0645', '\u0642\u062f \u0633\u0645\u0639', '\u062a\u0628\u0627\u0631\u0643', '\u0639\u0645\u0651',
];
