import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../providers/downloads_provider.dart';
import '../../../providers/recitations_provider.dart';
import '../../../widgets/offline_intro.dart';
import '../../library/presentation/juz_screen.dart';
import 'surahs_screen.dart';

class RecitationsScreen extends StatefulWidget {
  const RecitationsScreen({super.key, this.focusSearch = false});

  final bool focusSearch;

  @override
  State<RecitationsScreen> createState() => _RecitationsScreenState();
}

class _RecitationsScreenState extends State<RecitationsScreen> {
  int _tab = 0;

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
            final compact = constraints.maxHeight < 650 ||
                constraints.maxWidth < 380 ||
                MediaQuery.viewInsetsOf(context).bottom > 0 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.3;

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Row(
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
                      if (compact)
                        IconButton(
                          tooltip: 'تنزيل التلاوات دون إنترنت',
                          onPressed: _showDownloads,
                          icon: const Icon(Icons.download_rounded),
                        ),
                    ],
                  ),
                ),
                if (!compact)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                    child: Card(
                      margin: EdgeInsets.zero,
                      color: const Color(0xffead9b1),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          ListTile(
                            textColor: const Color(0xff14503f),
                            iconColor: const Color(0xff14503f),
                            leading: const Icon(Icons.headphones_rounded),
                            title: const Text(
                              'استمع أينما كنت',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: const Text(
                              'تحميل جميع التلاوات المتاحة',
                            ),
                            trailing: const Icon(Icons.chevron_left_rounded),
                            onTap: _showDownloads,
                          ),
                          const OfflineIntro(
                            storageKey: 'offline_audio_intro_seen_v226',
                            message: 'حمّل التلاوات للاستماع دون إنترنت.',
                            foregroundColor: Color(0xff14503f),
                          ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: IndexedStack(
                    index: _tab,
                    children: [
                      SurahsScreen(
                        focusSearch: _tab == 0 && widget.focusSearch,
                      ),
                      const JuzScreen(embedded: true),
                    ],
                  ),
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

    final available = [
      ...recitations.surahs,
      ...recitations.specialRecitations,
    ].where((item) => item.available).toList();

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
