import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/surah_model.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/downloads_provider.dart';
import '../../../providers/recitations_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../../widgets/app_share.dart';
import '../../../widgets/text_size_choice.dart';
import '../../prayer_times/presentation/prayer_times_screen.dart';
import 'about_privacy_screen.dart';
import 'quran_sources_screen.dart';
import 'feedback_screen.dart';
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
    final pending = recitations.surahs
        .where((item) => item.available && !item.isBundled &&
            item.remoteAudioUrl?.isNotEmpty == true && !downloads.isDownloaded(item))
        .toList();
    final pendingSize = pending.fold<int>(0, (sum, item) => sum + item.fileSizeBytes);
    final pendingLabel = !downloads.isReady || recitations.surahs.isEmpty
        ? 'جار تحديد الحجم'
        : pending.isEmpty ? 'كل التلاوات محمّلة'
        : pending.any((item) => item.fileSizeBytes <= 0) ? 'الحجم غير متاح لبعض التلاوات'
        : 'بقي ${_formatBytes(pendingSize)}';
    final city = context.select((PrayerTimesProvider? prayers) =>
        prayers != null && prayers.hasLocation
            ? prayers.locationLabel
            : 'اختر مدينتك');
    return Scaffold(
      appBar: AppBar(title: const Text('المزيد')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
        children: [
          const AppSectionTitle('المظهر'),
          AppTabs<ThemeMode>(
            tabs: const {
              ThemeMode.system: 'تلقائي',
              ThemeMode.light: 'فاتح',
              ThemeMode.dark: 'ليلي',
            },
            selected: settings.themeMode,
            onSelected: settings.setThemeMode,
          ),
          const AppSectionTitle('حجم الخط'),
          const TextSizeChoice(),
          const SizedBox(height: 12),
          AppListCard(children: [
            AppListRow(
              icon: Icons.contrast_rounded,
              color: AppColors.goldAccent,
              title: 'لون المصحف',
              subtitle: 'أصلي أو نهاري أو ليلي',
              onTap: () async {
                final store = MushafAppearancePreferences();
                final current = await store.read();
                if (!context.mounted) return;
                final selected = await showMushafAppearancePicker(context, current);
                if (selected != null) await store.write(selected);
              },
            ),
          ]),
          const AppSectionTitle('الإعدادات'),
          AppListCard(children: [
            AppListRow(
              icon: Icons.notifications_active_outlined,
              title: 'الإشعارات والتذكيرات',
              subtitle: 'الصلاة والأذكار والورد',
              onTap: () => _open(context, const NotificationSettingsScreen()),
            ),
            AppListRow(
              icon: Icons.mosque_outlined,
              color: AppColors.goldAccent,
              title: 'مواقيت الصلاة',
              subtitle: city,
              onTap: () => _open(context, const PrayerTimesScreen()),
            ),
          ]),
          const AppSectionTitle('التنزيلات'),
          AppListCard(children: [
            if (MushafRemoteStore.pilotEnabled)
              const _Downloads(
                key: ValueKey('more_mushaf_downloads'),
                icon: Icons.menu_book_rounded,
                color: AppColors.emerald,
                title: 'المصحف',
                subtitle: 'للقراءة دون إنترنت',
                children: [MushafDownloadCard(management: true)],
              ),
            _Downloads(
              key: const ValueKey('more_audio_downloads'),
              icon: Icons.headphones_rounded,
              color: AppColors.goldAccent,
              title: 'التلاوات',
              subtitle: 'للاستماع دون إنترنت',
              children: [
                const Divider(height: 1),
                AppListRow(
                  icon: Icons.storage_rounded,
                  title: 'مساحة التلاوات المحمّلة',
                  subtitle: 'الصوتيات المحمّلة فقط',
                  trailing: Text(
                    downloads.isReady ? _formatBytes(downloads.storageBytes) : 'جار الحساب',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                const Divider(height: 1),
                AppListRow(
                  icon: Icons.download_rounded,
                  color: AppColors.goldAccent,
                  title: downloads.isDownloadingAll
                      ? 'يتم تنزيل جميع التلاوات'
                      : 'تنزيل جميع التلاوات',
                  subtitle: !downloads.isDownloadingAll
                      ? pendingLabel
                      : downloads.downloadAllExpectedBytes == 0
                          ? 'جار تجهيز التنزيلات…'
                          : 'يتم تنزيل ${downloads.downloadAllCompleted + 1} من ${downloads.downloadAllTotal} · ${(100 * (downloads.downloadAllProgress ?? 0)).round()}٪',
                  trailing: downloads.isDownloadingAll
                      ? IconButton(
                          tooltip: 'إلغاء تنزيل الكل',
                          onPressed: downloads.cancelDownloadAll,
                          icon: const Icon(Icons.close_rounded),
                        )
                      : null,
                  onTap: downloads.isDownloadingAll || pending.isEmpty
                      ? null
                      : () => _confirmDownloadAll(context, downloads, pending),
                ),
                if (downloads.isDownloadingAll)
                  LinearProgressIndicator(
                    value: downloads.downloadAllExpectedBytes == 0
                        ? null
                        : downloads.downloadAllProgress,
                  ),
                const Divider(height: 1),
                AppListRow(
                  icon: Icons.delete_outline_rounded,
                  color: AppColors.favoriteRed,
                  title: 'حذف التلاوات المحمّلة',
                  enabled: downloads.storageBytes > 0,
                  onTap: () => _confirmDeleteAll(context, downloads),
                ),
                if (downloads.error != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 16),
                    child: Text(
                      downloads.error!,
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  ),
              ],
            ),
          ]),
          const AppSectionTitle('تابع تلاوات القارئ معاذ السريحي'),
          AppListCard(children: [
            AppListRow(
              icon: Icons.ondemand_video_rounded,
              title: 'يوتيوب',
              subtitle: 'قناة تنشر تلاوات القارئ',
              onTap: () => _openSocial(context, 'https://youtube.com/@moadhalsurayhi'),
            ),
            AppListRow(
              icon: Icons.music_note_rounded,
              color: AppColors.goldAccent,
              title: 'تيك توك',
              subtitle: 'حساب ينشر تلاوات القارئ',
              onTap: () => _openSocial(context, 'https://www.tiktok.com/@moadhalsurayhi'),
            ),
          ]),
          const SizedBox(height: 14),
          // The same gold in both themes, so its words keep the light colours.
          Theme(
            data: AppTheme.light,
            child: Card(
              color: const Color(0xffe8d6ab),
              clipBehavior: Clip.antiAlias,
              child: Builder(builder: (button) => AppListRow(
                icon: Icons.share_outlined,
                color: AppColors.forestGreen,
                title: 'ساهم في نشر الخير',
                subtitle: 'مشاركة التطبيق مع من تحب',
                onTap: () => shareFrom(button, text: storeUrl()),
              )),
            ),
          ),
          const AppSectionTitle('التطبيق والدعم'),
          AppListCard(children: [
            AppListRow(
              icon: Icons.star_outline_rounded,
              color: AppColors.goldAccent,
              title: 'تقييم التطبيق',
              onTap: () => _openSocial(context, storeUrl(review: true)),
            ),
            AppListRow(
              icon: Icons.chat_bubble_outline_rounded,
              title: 'الملاحظات والاقتراحات',
              onTap: () => _open(context, const FeedbackScreen()),
            ),
            AppListRow(
              icon: Icons.menu_book_outlined,
              title: 'مصادر القرآن والتفسير',
              onTap: () => _open(context, const QuranSourcesScreen()),
            ),
            AppListRow(
              icon: Icons.privacy_tip_outlined,
              color: AppColors.goldAccent,
              title: 'عن التطبيق والخصوصية',
              onTap: () => _open(context, const AboutPrivacyScreen()),
            ),
          ]),
          const SizedBox(height: 16),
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

  static void _open(BuildContext context, Widget screen) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _openSocial(BuildContext context, String url) async {
    final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      showAppMessage(context, 'تعذر فتح الرابط الآن.');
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
      builder: (context) => AppDialog(icon: Icons.download_rounded,
        title: '\u062a\u0646\u0632\u064a\u0644 \u062c\u0645\u064a\u0639 \u0627\u0644\u062a\u0644\u0627\u0648\u0627\u062a\u061f',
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
      builder: (context) => AppDialog(icon: Icons.delete_outline_rounded,
        title: 'حذف كل التنزيلات؟',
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

/// A row that opens to what can be downloaded.
class _Downloads extends StatelessWidget {
  const _Downloads({super.key, required this.icon, required this.color, required this.title, required this.subtitle, required this.children});
  final IconData icon;
  final Color color;
  final String title, subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ExpansionTile(
      shape: const Border(),
      minTileHeight: 62,
      tilePadding: const EdgeInsetsDirectional.fromSTEB(14, 4, 14, 4),
      leading: TintedIconTile(icon: icon, color: color, size: 42),
      title: Text(title, style: text.bodyLarge?.copyWith(fontSize: AppText.row, fontWeight: FontWeight.w500)),
      subtitle: Text(subtitle, style: text.bodyMedium),
      children: children,
    );
  }
}
