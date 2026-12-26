import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../providers/downloads_provider.dart';
import '../../../providers/recitations_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../library/presentation/juz_screen.dart';
import 'resume_listening_tile.dart';
import 'surahs_screen.dart';

class RecitationsScreen extends StatefulWidget {
  const RecitationsScreen({super.key});

  @override
  State<RecitationsScreen> createState() => _RecitationsScreenState();
}

class _RecitationsScreenState extends State<RecitationsScreen> {
  int _tab = 0;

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
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('التلاوات'),
          actions: [
            IconButton(
              tooltip: 'تنزيل التلاوات دون إنترنت',
              onPressed: _showDownloads,
              icon: const Icon(Icons.download_rounded),
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: AppTabs<int>(
                tabs: const {0: 'السور', 1: 'الأجزاء'},
                selected: _tab,
                onSelected: (value) {
                  FocusManager.instance.primaryFocus?.unfocus();
                  setState(() => _tab = value);
                },
              ),
            ),
            const ResumeListeningTile(padding: EdgeInsets.fromLTRB(18, 12, 18, 2)),
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: const [SurahsScreen(), JuzScreen()],
              ),
            ),
          ],
        ),
      );
}

class _AudioDownloadSheet extends StatelessWidget {
  const _AudioDownloadSheet();

  String _size(int bytes) {
    if (bytes >= 1000000000) {
      return '\u2066${(bytes / 1000000000).toStringAsFixed(2)} GB\u2069';
    }
    return '\u2066${(bytes / 1000000).toStringAsFixed(1)} MB\u2069';
  }

  Future<void> _confirmDeleteAll(BuildContext context, DownloadsProvider downloads) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(icon: Icons.delete_outline_rounded,
        title: 'حذف التلاوات المحمّلة؟',
        content: const Text('سيُحذف الصوت المحفوظ على هذا الجهاز فقط، ويمكن تنزيله لاحقًا.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (approved == true) await downloads.deleteAll();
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
              style: mainButtonStyle,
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
            if (downloads.storageBytes > 0 && !downloads.isDownloadingAll)
              TextButton.icon(
                onPressed: () => _confirmDeleteAll(context, downloads),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('حذف التلاوات المحمّلة'),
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
