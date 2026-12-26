import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../providers/settings_provider.dart';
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
}
