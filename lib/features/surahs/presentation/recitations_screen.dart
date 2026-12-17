import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../providers/downloads_provider.dart';
import '../../../providers/player_provider.dart';
import '../../../providers/recitations_provider.dart';
import '../../library/presentation/juz_screen.dart';
import 'surahs_screen.dart';

class RecitationsScreen extends StatefulWidget {
  const RecitationsScreen({super.key, this.focusSearch = false});

  final bool focusSearch;

  @override
  State<RecitationsScreen> createState() => _RecitationsScreenState();
}

/// The last recitation, until one is opened and the mini player shows it.
class _ResumeTile extends StatelessWidget {
  const _ResumeTile();

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final surah = player.lastSurah;
    if (surah == null || player.miniPlayerVisible) {
      return const SizedBox.shrink();
    }
    final at = player.lastPosition;
    String two(int value) => value.remainder(60).toString().padLeft(2, '0');
    final time = at.inHours > 0
        ? '${at.inHours}:${two(at.inMinutes)}:${two(at.inSeconds)}'
        : '${at.inMinutes}:${two(at.inSeconds)}';
    final name =
        surah.number > 0 ? 'سورة ${surah.displayName}' : surah.displayName;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: const Icon(Icons.play_circle_outline_rounded,
              color: AppColors.emerald, size: 34),
          title: Text('تابع الاستماع · $name',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('توقفت عند $time'),
          onTap: player.resumeLast,
        ),
      ),
    );
  }
}

class _RecitationsScreenState extends State<RecitationsScreen> {
  int _tab = 0;
  double _headerVisibility = 1;

  @override
  void didUpdateWidget(covariant RecitationsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusSearch && !oldWidget.focusSearch) {
      _tab = 0;
    }
  }

  Future<void> _showDownloads() async {
    FocusManager.instance.primaryFocus?.unfocus();

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const _AudioDownloadSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Column(
              children: [
                ClipRect(child: Align(heightFactor: _headerVisibility, child:
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                  child: Column(children: [
                  const _ResumeTile(),
                  Row(
                    children: [
                      Expanded(
                        child: SegmentedButton<int>(
                          segments: const [
                            ButtonSegment(
                              value: 0,
                              label: Text('السور'),
                              icon: Icon(Icons.menu_book_outlined),
                            ),
                            ButtonSegment(
                              value: 1,
                              label: Text('الأجزاء'),
                              icon: Icon(Icons.layers_outlined),
                            ),
                          ],
                          selected: {_tab},
                          onSelectionChanged: (values) {
                            FocusManager.instance.primaryFocus?.unfocus();
                            setState(() => _tab = values.first);
                          },
                        ),
                      ),
                      IconButton(
                          tooltip: 'تنزيل التلاوات دون إنترنت',
                          onPressed: _showDownloads,
                          icon: const Icon(Icons.download_rounded),
                        ),
                    ],
                  ),
                  ]),
                ))),
                Expanded(
                  child: NotificationListener<ScrollUpdateNotification>(
                    onNotification: (notification) {
                      final delta = notification.scrollDelta ?? 0;
                      final next = notification.metrics.pixels <= 0 ? 1.0 : (_headerVisibility - delta / 120).clamp(0.0, 1.0);
                      if ((next - _headerVisibility).abs() > .01) setState(() => _headerVisibility = next);
                      return false;
                    },
                  child: IndexedStack(
                    index: _tab,
                    children: [
                      SurahsScreen(
                        focusSearch: _tab == 0 && widget.focusSearch,
                      ),
                      const JuzScreen(embedded: true),
                    ],
                  )),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AudioDownloadSheet extends StatelessWidget {
  const _AudioDownloadSheet();

  String _size(int bytes) {
    if (bytes >= 1000000000) {
      return '\u2066${(bytes / 1000000000).toStringAsFixed(2)} GB\u2069';
    }
    return '\u2066${(bytes / 1000000).toStringAsFixed(1)} MB\u2069';
  }

  @override
  Widget build(BuildContext context) {
    final downloads = context.watch<DownloadsProvider>();
    final recitations = context.watch<RecitationsProvider>();

    final available =
        recitations.surahs.where((item) => item.available).toList();

    final pending = available.where((item) =>
        !item.isBundled &&
        item.remoteAudioUrl?.isNotEmpty == true &&
        !downloads.isDownloaded(item)).toList();

    final knownSize = pending.every((item) => item.fileSizeBytes > 0);

    final pendingBytes = pending.fold<int>(
      0, (sum, item) => sum + item.fileSizeBytes,
    );

    final ready = downloads.isReady && available.isNotEmpty;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.headphones_rounded,
              color: AppColors.emerald,
              size: 42,
            ),
            const SizedBox(height: 12),
            Text(
              'استمع أينما كنت',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 10),
            const Text(
              'حمّل التلاوات واستمع إليها دون اتصال بالإنترنت.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'يمكنك أيضًا تحميل كل سورة منفردة من قائمة السور.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ListTile(
              title: const Text('مساحة التلاوات المحمّلة'),
              trailing: Text(downloads.isReady
                  ? _size(downloads.storageBytes)
                  : 'جار الحساب'),
            ),
            ListTile(
              title: const Text('التلاوات المتبقية للتحميل'),
              trailing: Text(ready ? '${pending.length}' : 'جار الحساب'),
            ),
            ListTile(
              title: const Text('حجم التحميل المتبقي'),
              trailing: Text(!ready
                  ? 'غير متاح'
                  : knownSize ? _size(pendingBytes) : 'غير متاح'),
            ),
            if (downloads.isDownloadingAll) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(value: downloads.downloadAllProgress),
              const SizedBox(height: 8),
              Text(
                '${downloads.downloadAllCompleted} من ${downloads.downloadAllTotal}',
                textAlign: TextAlign.center,
              ),
            ],
            if (downloads.error != null)
              Text(
                downloads.error!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: downloads.isDownloadingAll
                  ? downloads.cancelDownloadAll
                  : !ready || pending.isEmpty
                      ? null
                      : () async {
                          await downloads.downloadAll(pending);
                        },
              icon: Icon(downloads.isDownloadingAll
                  ? Icons.stop_rounded
                  : Icons.download_rounded),
              label: Text(downloads.isDownloadingAll
                  ? 'إيقاف التحميل'
                  : ready && pending.isEmpty
                      ? 'لا توجد تنزيلات متبقية'
                      : 'تحميل جميع التلاوات المتاحة'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      ),
    );
  }
}
