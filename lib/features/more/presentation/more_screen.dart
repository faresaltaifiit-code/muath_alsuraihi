import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';

import '../../../data/models/surah_model.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/downloads_provider.dart';
import '../../../providers/recitations_provider.dart';
import 'about_privacy_screen.dart';
import 'feedback_screen.dart';
import 'unified_search_screen.dart';
import 'notification_settings_screen.dart';
import '../../mushaf/data/mushaf_appearance.dart';
import '../../mushaf/presentation/mushaf_appearance_picker.dart';
import '../../mushaf/data/mushaf_remote_store.dart';
import '../../mushaf/presentation/mushaf_download_card.dart';

/// The app's page in the store of this phone.
String storeUrl({bool review = false}) => defaultTargetPlatform == TargetPlatform.android
    ? 'https://play.google.com/store/apps/details?id=com.faresaltaifi.muathalsuraihi'
    : 'https://apps.apple.com/app/id6830638988${review ? '?action=write-review' : ''}';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  static final Future<PackageInfo> _packageInfo = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final downloads = context.watch<DownloadsProvider>();
    final recitations = context.watch<RecitationsProvider>();
    final pending = [...recitations.surahs, ...recitations.specialRecitations]
        .where((item) => item.available && !item.isBundled &&
            item.remoteAudioUrl?.isNotEmpty == true && !downloads.isDownloaded(item))
        .toList();
    final pendingSize = pending.fold<int>(0, (sum, item) => sum + item.fileSizeBytes);
    final pendingLabel = !downloads.isReady || (recitations.surahs.isEmpty && recitations.specialRecitations.isEmpty)
        ? 'جار تحديد الحجم'
        : pending.isEmpty ? 'لا توجد تلاوات متبقية للتحميل'
        : pending.any((item) => item.fileSizeBytes <= 0) ? 'الحجم غير متاح لبعض التلاوات'
        : _formatBytes(pendingSize);
    return Scaffold(
      appBar: AppBar(title: const Text('المزيد')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('المظهر', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('مظهر المصحف'),
            subtitle: const Text('التلقائي والنهاري والليلي والمصحف الأصلي'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              final store = MushafAppearancePreferences();
              final current = await store.read();
              if (!context.mounted) return;
              final selected = await showMushafAppearancePicker(context, current);
              if (selected != null) await store.write(selected);
            },
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('تلقائي'),
                      icon: Icon(Icons.brightness_auto_rounded)),
                  ButtonSegment(
                      value: ThemeMode.light,
                      label: Text('فاتح'),
                      icon: Icon(Icons.light_mode_rounded)),
                  ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text('ليلي'),
                      icon: Icon(Icons.dark_mode_rounded)),
                ],
                selected: {settings.themeMode},
                onSelectionChanged: (values) =>
                    settings.setThemeMode(values.first),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text('الإعدادات', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.search_rounded),
              title: const Text('البحث'),
              subtitle: const Text('السور والتلاوات المختارة'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                    builder: (_) => const UnifiedSearchScreen()),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: const Text('الإشعارات والتذكيرات'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const NotificationSettingsScreen()),
              ),
            ),
          ),
          const SizedBox(height: 28),
          Text('التنزيلات', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                if (MushafRemoteStore.pilotEnabled)
                  const ExpansionTile(
                    key: ValueKey('more_mushaf_downloads'),
                    leading: Icon(Icons.download_outlined),
                    title: Text('المصحف'),
                    subtitle: Text('تنزيل المصحف للقراءة دون إنترنت'),
                    children: [MushafDownloadCard(management: true)],
                  ),
                ExpansionTile(
                  key: const ValueKey('more_audio_downloads'),
                  leading: const Icon(Icons.download_for_offline_outlined),
                  title: const Text('التلاوات'),
                  subtitle: const Text('تنزيل التلاوات للاستماع دون إنترنت'),
                  children: [
                ListTile(
                  leading: const Icon(Icons.storage_rounded),
                  title: const Text('مساحة التلاوات المحمّلة'),
                  subtitle: const Text('الصوتيات المحمّلة فقط، دون الملفات المدمجة'),
                  trailing: Text(downloads.isReady ? _formatBytes(downloads.storageBytes) : 'جار الحساب'),
                ),
                ListTile(
                  leading: const Icon(Icons.download_for_offline_rounded),
                  title: Text(downloads.isDownloadingAll
                      ? '\u064a\u062a\u0645 \u062a\u0646\u0632\u064a\u0644 \u062c\u0645\u064a\u0639 \u0627\u0644\u062a\u0644\u0627\u0648\u0627\u062a'
                      : '\u062a\u0646\u0632\u064a\u0644 \u062c\u0645\u064a\u0639 \u0627\u0644\u062a\u0644\u0627\u0648\u0627\u062a'),
                  subtitle: downloads.isDownloadingAll
                      ? Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LinearProgressIndicator(
                                value: downloads.downloadAllExpectedBytes == 0
                                    ? null
                                    : downloads.downloadAllProgress,
                              ),
                              const SizedBox(height: 7),
                              Text(
                                downloads.downloadAllExpectedBytes == 0
                                    ? 'جار تجهيز التنزيلات…'
                                    : 'يتم تنزيل ${downloads.downloadAllCompleted + 1} من ${downloads.downloadAllTotal} · ${(100 * (downloads.downloadAllProgress ?? 0)).round()}٪',
                              ),
                            ],
                          ),
                        )
                      : Text(
                          'حفظ التلاوات للاستماع دون إنترنت · $pendingLabel',
                        ),
                  trailing: downloads.isDownloadingAll
                      ? IconButton(
                          tooltip: 'إلغاء تنزيل الكل',
                          onPressed: downloads.cancelDownloadAll,
                          icon: const Icon(Icons.close_rounded),
                        )
                      : const Icon(Icons.chevron_right_rounded),
                  onTap: downloads.isDownloadingAll || pending.isEmpty
                      ? null
                      : () => _confirmDownloadAll(
                            context,
                            downloads,
                            pending,
                          ),
                ),
                ListTile(
                  enabled: downloads.storageBytes > 0,
                  leading: const Icon(Icons.delete_outline_rounded),
                  title: const Text('حذف التلاوات المحمّلة'),
                  onTap: downloads.storageBytes == 0
                      ? null
                      : () => _confirmDeleteAll(context, downloads),
                ),
                if (downloads.error != null)
                  Padding(
                    padding:
                        const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 16),
                    child: Text(
                      downloads.error!,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Text('تابع تلاوات القارئ معاذ السريحي',
            style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          Card(child: Column(children: [
            ListTile(
              leading: const Icon(Icons.ondemand_video_rounded),
              title: const Text('يوتيوب'),
              subtitle: const Text('قناة تنشر تلاوات القارئ'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _openSocial(context, 'https://youtube.com/@moadhalsurayhi'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.music_note_rounded),
              title: const Text('تيك توك'),
              subtitle: const Text('حساب ينشر تلاوات القارئ'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _openSocial(context, 'https://www.tiktok.com/@moadhalsurayhi'),
            ),
          ])),
          const SizedBox(height: 14),
          Card(
            margin: EdgeInsets.zero,
            color: const Color(0xffe8d6ab),
            child:
          ListTile(
            leading: const Icon(Icons.share_outlined),
            title: const Text('\u0633\u0627\u0647\u0645 \u0641\u064a \u0646\u0634\u0631 \u0627\u0644\u062e\u064a\u0631',
              style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('\u0645\u0634\u0627\u0631\u0643\u0629 \u0627\u0644\u062a\u0637\u0628\u064a\u0642 \u0645\u0639 \u0645\u0646 \u062a\u062d\u0628'),
            iconColor: const Color(0xff14503f),
            textColor: const Color(0xff14503f),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              final box = context.findRenderObject();
              await Share.share(storeUrl(),
                sharePositionOrigin: box is RenderBox ? box.localToGlobal(Offset.zero) & box.size : null);
            },
          ),
          ),
          const SizedBox(height: 22),
          Text('التطبيق والدعم', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
          ListTile(
            leading: const Icon(Icons.star_outline_rounded),
            title: const Text('تقييم التطبيق'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _openSocial(context, storeUrl(review: true)),
          ),
          ListTile(
            leading: const Icon(Icons.feedback_outlined),
            title: const Text('الملاحظات والاقتراحات'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const FeedbackScreen()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('عن التطبيق والخصوصية'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                  builder: (_) => const AboutPrivacyScreen()),
            ),
          ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FutureBuilder<PackageInfo>(
            future: _packageInfo,
            builder: (context, snapshot) => Center(
              child: Text(
                snapshot.hasData ? 'مُعين المسلم · الإصدار ${snapshot.data!.version}' : 'مُعين المسلم',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openSocial(BuildContext context, String url) async {
    final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر فتح الرابط الآن.')),
      );
    }
  }

  static String _formatBytes(int bytes) {
    if (bytes >= 1000000000) return '\u2066${(bytes / 1000000000).toStringAsFixed(2)} GB\u2069';
    if (bytes < 1000000) return '\u2066${(bytes / 1000).toStringAsFixed(1)} KB\u2069';
    return '\u2066${(bytes / 1000000).toStringAsFixed(1)} MB\u2069';
  }

  Future<void> _confirmDownloadAll(
    BuildContext context,
    DownloadsProvider downloads,
    List<SurahModel> recitations,
  ) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
            '\u062a\u0646\u0632\u064a\u0644 \u062c\u0645\u064a\u0639 \u0627\u0644\u062a\u0644\u0627\u0648\u0627\u062a\u061f'),
        content: const Text(
          '\u0633\u064a\u0633\u062a\u062e\u062f\u0645 \u0647\u0630\u0627 \u0645\u0633\u0627\u062d\u0629 \u0645\u0646 \u0627\u0644\u062c\u0647\u0627\u0632\u060c \u0648\u064a\u0645\u0643\u0646 \u062d\u0630\u0641 \u0627\u0644\u062a\u0646\u0632\u064a\u0644\u0627\u062a \u0644\u0627\u062d\u0642\u064b\u0627.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('\u0625\u0644\u063a\u0627\u0621'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('\u062a\u0646\u0632\u064a\u0644'),
          ),
        ],
      ),
    );
    if (approved == true) {
      await downloads.downloadAll(recitations);
    }
  }

  Future<void> _confirmDeleteAll(
      BuildContext context, DownloadsProvider downloads) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف كل التنزيلات؟'),
        content: const Text(
            'سيُحذف الصوت المحفوظ على هذا الجهاز فقط، ويمكن تنزيله لاحقًا.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (approved == true) await downloads.deleteAll();
  }
}
