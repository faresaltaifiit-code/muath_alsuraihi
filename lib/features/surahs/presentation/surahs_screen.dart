import 'package:flutter/material.dart';
import 'package:muath_alsuraihi/widgets/quiet_loading.dart';
import '../../../core/theme/app_theme.dart';
import '../../mushaf/data/mushaf_catalog.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../data/models/surah_model.dart';
import '../../../providers/downloads_provider.dart';
import '../../../providers/favorites_provider.dart';
import '../../../providers/player_provider.dart';
import '../../../providers/recitations_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../player/presentation/player_screen.dart';

enum _SurahFilter {
  all('الكل'),
  downloaded('المحمّلة'),
  favorite('المفضلة'),
  short('القصيرة');

  const _SurahFilter(this.label);
  final String label;
}

enum _SurahSort {
  mushaf('ترتيب المصحف'),
  alphabetical('أبجدي'),
  longest('الأطول'),
  shortest('الأقصر');

  const _SurahSort(this.label);
  final String label;
}

/// The recitations, in the recitations tab or, with a [title], on their own.
class SurahsScreen extends StatefulWidget {
  const SurahsScreen({super.key, this.juzNumber, this.title});

  final int? juzNumber;
  final String? title;

  @override
  State<SurahsScreen> createState() => _SurahsScreenState();
}

class _SurahsScreenState extends State<SurahsScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  _SurahFilter _filter = _SurahFilter.all;
  _SurahSort _sort = _SurahSort.mushaf;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final recitations = context.watch<RecitationsProvider>();
    final downloads = context.watch<DownloadsProvider>();
    final favorites = context.watch<FavoritesProvider>();
    final results = _filteredSurahs(
      recitations.surahs,
      downloads: downloads,
      favorites: favorites,
    );
    final message = _message(recitations, results);

    return Scaffold(
      appBar: widget.title == null ? null : AppBar(title: Text(widget.title!)),
      body: RefreshIndicator(
        onRefresh: recitations.loadSurahs,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
              sliver: SliverToBoxAdapter(
                child: Column(
                  children: [
                    AppSearchField(
                      controller: _searchController,
                      hint: 'ابحث باسم السورة أو رقمها',
                      onChanged: (value) =>
                          setState(() => _query = value.trim()),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_query.isNotEmpty)
                            IconButton(
                              tooltip: 'مسح البحث',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            ),
                          IconButton(
                            tooltip: 'ترتيب السور',
                            icon: const Icon(Icons.sort_rounded,
                                color: AppColors.goldAccent),
                            onPressed: () async {
                              final sort = await showAppChoice<_SurahSort>(
                                context,
                                title: 'ترتيب السور',
                                options: {
                                  for (final sort in _SurahSort.values)
                                    sort: sort.label,
                                },
                                selected: _sort,
                              );
                              if (sort != null && mounted) {
                                setState(() => _sort = sort);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        for (final filter in _SurahFilter.values) ...[
                          if (filter.index > 0) const SizedBox(width: 8),
                          Expanded(
                            child: AppFilterChip(
                              label: filter.label,
                              expanded: true,
                              selected: _filter == filter,
                              onSelected: () =>
                                  setState(() => _filter = filter),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (message != null)
              SliverFillRemaining(hasScrollBody: false, child: message)
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                sliver: SliverList.builder(
                  itemCount: results.length,
                  itemBuilder: (context, index) => _SurahRow(
                    surah: results[index],
                    index: index,
                    playlist: results,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// What stands in place of the list while there is none.
  Widget? _message(RecitationsProvider state, List<SurahModel> results) {
    if (state.isLoading) return const QuietLoading();
    if (state.errorMessage case final error?) {
      return _StateMessage(
        icon: Icons.cloud_off_rounded,
        title: error,
        actionLabel: 'إعادة المحاولة',
        onAction: state.loadSurahs,
      );
    }
    if (state.surahs.isEmpty) {
      return _StateMessage(
        icon: Icons.library_music_outlined,
        title: 'لا توجد تلاوات بعد',
        message: 'حدّث القائمة ثم أعد المحاولة.',
        actionLabel: 'تحديث القائمة',
        onAction: state.loadSurahs,
      );
    }
    if (results.isEmpty) {
      return const _StateMessage(
        icon: Icons.search_off_rounded,
        title: 'لا توجد نتائج مطابقة',
      );
    }
    return null;
  }

  List<SurahModel> _filteredSurahs(
    List<SurahModel> source, {
    required DownloadsProvider downloads,
    required FavoritesProvider favorites,
  }) {
    final normalizedQuery = _normalizeArabic(_query);
    final results = source.where((surah) {
      if (widget.juzNumber != null && !_belongsToJuz(surah.number, widget.juzNumber!)) {
        return false;
      }
      final matchesQuery = normalizedQuery.isEmpty ||
          _normalizeArabic(surah.name).contains(normalizedQuery) ||
          surah.number.toString().contains(normalizedQuery);
      if (!matchesQuery) return false;
      return switch (_filter) {
        _SurahFilter.all => true,
        _SurahFilter.downloaded => surah.isBundled || downloads.isDownloaded(surah),
        _SurahFilter.favorite => favorites.contains(surah),
        _SurahFilter.short => surah.durationSeconds > 0 && surah.durationSeconds <= 600,
      };
    }).toList();
    switch (_sort) {
      case _SurahSort.mushaf:
        results.sort((a, b) => a.number.compareTo(b.number));
      case _SurahSort.alphabetical:
        results.sort((a, b) => _normalizeArabic(a.name).compareTo(_normalizeArabic(b.name)));
      case _SurahSort.longest:
        results.sort((a, b) => b.durationSeconds.compareTo(a.durationSeconds));
      case _SurahSort.shortest:
        results.sort((a, b) => a.durationSeconds.compareTo(b.durationSeconds));
    }
    return results;
  }
}

class _SurahRow extends StatelessWidget {
  const _SurahRow({
    required this.surah,
    required this.index,
    required this.playlist,
  });

  final SurahModel surah;
  final int index;
  final List<SurahModel> playlist;

  @override
  Widget build(BuildContext context) {
    // Only the row being heard follows the player, and only by the second.
    final nowPlaying = context.select((PlayerProvider player) =>
        player.currentSurah?.audioPath == surah.audioPath);
    final isPlaying = context
        .select((PlayerProvider player) => nowPlaying && player.isPlaying);
    final seconds = context.select((PlayerProvider player) =>
        nowPlaying ? player.position.inSeconds : 0);
    final downloads = context.read<DownloadsProvider>();
    final favorites = context.read<FavoritesProvider>();
    final theme = Theme.of(context);
    final meta = nowPlaying
        ? 'توقفت عند ${_formatDuration(Duration(seconds: seconds))}'
        : [surah.durationText, surah.fileSizeText]
            .where((value) => value.isNotEmpty)
            .join(' · ');

    return JoinedRow(
      index: index,
      count: playlist.length,
      highlighted: nowPlaying,
      child: InkWell(
        onTap: () => _openPlayer(context),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 9, 14, 9),
          child: Row(
            children: [
              StarNumberBadge(number: surah.number, inverted: nowPlaying),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      surah.number > 0 ? 'سورة ${surah.displayName}' : surah.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: AppText.card,
                        height: 1.5,
                        color: nowPlaying ? AppColors.darkText : null,
                      ),
                    ),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        surah.available ? meta : 'قريبًا',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: nowPlaying
                              ? AppColors.darkText.withValues(alpha: .8)
                              : null,
                          fontSize: AppText.small,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (nowPlaying)
                _Equalizer(isPlaying: isPlaying)
              else
                _FavoriteButton(
                  selected: favorites.contains(surah),
                  onPressed: () => favorites.toggle(surah),
                ),
              const SizedBox(width: 8),
              if (surah.available)
                _DownloadButton(surah: surah, downloads: downloads)
              else
                const _CircleStateIcon(
                  icon: Icons.schedule_rounded,
                  tooltip: 'قريبًا',
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openPlayer(BuildContext context) async {
    if (!surah.available) {
      showAppMessage(context, 'هذه السورة غير متاحة حاليًا.');
      return;
    }
    await context
        .read<PlayerProvider>()
        .playPlaylist(playlist, initialSurah: surah);
    if (!context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PlayerScreen(surah: surah)),
    );
  }
}

class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton({required this.selected, required this.onPressed});
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: selected ? 'إزالة من المفضلة' : 'إضافة إلى المفضلة',
        onPressed: onPressed,
        style: IconButton.styleFrom(
          minimumSize: const Size(36, 36),
          foregroundColor: selected
              ? AppColors.favoriteRed
              : Theme.of(context).textTheme.bodyMedium?.color,
          side: BorderSide(color: Theme.of(context).dividerColor),
        ),
        icon: Icon(selected ? Icons.favorite_rounded : Icons.favorite_border_rounded, size: 18),
      );
}

class _CircleStateIcon extends StatelessWidget {
  const _CircleStateIcon({required this.icon, required this.tooltip});
  final IconData icon;
  final String tooltip;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: null,
        style: IconButton.styleFrom(
          minimumSize: const Size(36, 36),
          side: BorderSide(color: Theme.of(context).dividerColor),
        ),
        icon: Icon(icon, size: 18),
      );
}

class _DownloadButton extends StatelessWidget {
  const _DownloadButton({required this.surah, required this.downloads});
  final SurahModel surah;
  final DownloadsProvider downloads;

  @override
  Widget build(BuildContext context) {
    final bundled = surah.isBundled;
    final downloaded = bundled || downloads.isDownloaded(surah);
    final hasFailed = downloads.error?.contains(surah.name) ?? false;
    if (downloaded) {
      return IconButton(
        tooltip: bundled ? 'متاحة داخل التطبيق' : 'محمّلة — اضغط للحذف',
        onPressed: bundled ? null : () => _confirmDelete(context),
        style: IconButton.styleFrom(
          minimumSize: const Size(36, 36),
          backgroundColor: AppColors.emerald.withValues(alpha: .20),
          foregroundColor: AppColors.emerald,
          disabledBackgroundColor: Colors.transparent,
          disabledForegroundColor: AppColors.emerald,
        ),
        icon: const Icon(Icons.check_rounded, size: 18),
      );
    }
    if (downloads.isDownloading(surah)) {
      final value = downloads.progressFor(surah);
      return Tooltip(
        message: value == null ? 'جاري التحميل' : 'جاري التحميل ${(value * 100).round()}%',
        child: SizedBox(
          width: 36,
          height: 36,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CircularProgressIndicator(
                value: value,
                strokeWidth: 2,
                color: AppColors.goldAccent,
                backgroundColor: Theme.of(context).dividerColor,
              ),
              Text(
                value == null ? '…' : '${(value * 100).round()}%',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: 10,
                  color: AppColors.goldAccent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return IconButton(
      tooltip: hasFailed ? 'تعذر التنزيل — أعد المحاولة' : 'تحميل سورة ${surah.displayName}',
      onPressed: () => downloads.download(surah),
      style: IconButton.styleFrom(
        minimumSize: const Size(36, 36),
        foregroundColor: hasFailed ? AppColors.goldAccent : Theme.of(context).textTheme.bodyMedium?.color,
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      icon: Icon(hasFailed ? Icons.warning_amber_rounded : Icons.download_rounded, size: 18),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(icon: Icons.delete_outline_rounded,
        title: 'حذف تنزيل سورة ${surah.displayName}؟',
        content: const Text('سيُحذف الصوت المحفوظ على هذا الجهاز فقط.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (approved == true) await downloads.delete(surah);
  }
}

class _Equalizer extends StatefulWidget {
  const _Equalizer({required this.isPlaying});
  final bool isPlaying;

  @override
  State<_Equalizer> createState() => _EqualizerState();
}

class _EqualizerState extends State<_Equalizer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    duration: const Duration(seconds: 1),
    vsync: this,
  );

  @override
  void initState() {
    super.initState();
    if (widget.isPlaying) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _Equalizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !oldWidget.isPlaying) _controller.repeat(reverse: true);
    if (!widget.isPlaying && oldWidget.isPlaying) _controller.stop();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 16,
        height: 18,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [8.0, 16.0, 11.0]
                .asMap()
                .entries
                .map((entry) {
                  final wave = widget.isPlaying
                      ? .4 + ((entry.key + 1) * .16 + _controller.value).remainder(.6)
                      : 1.0;
                  return Container(
                    width: 3,
                    height: entry.value * wave,
                    decoration: BoxDecoration(
                      color: AppColors.softGold,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  );
                })
                .toList(),
          ),
        ),
      );
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 54, color: AppColors.goldAccent),
              const SizedBox(height: 16),
              Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
              if (message != null) ...[
                const SizedBox(height: 8),
                Text(message!, textAlign: TextAlign.center),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: onAction,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      );
}

String _normalizeArabic(String value) => value
    .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
    .replaceAll(RegExp(r'[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll('ؤ', 'و')
    .replaceAll('ئ', 'ي')
    .replaceAllMapped(
      RegExp(r'[\u0660-\u0669]'),
      (match) => (match.group(0)!.codeUnitAt(0) - 0x0660).toString(),
    )
    .trim();

String _formatDuration(Duration value) {
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (value.inHours > 0) {
    return '${value.inHours}:${value.inMinutes.remainder(60).toString().padLeft(2, '0')}:$seconds';
  }
  return '${value.inMinutes}:$seconds';
}

bool _belongsToJuz(int surahNumber, int juzNumber) {
  final range = mushafJuzSurahRange(juzNumber);
  return surahNumber >= range.$1 && surahNumber <= range.$2;
}

