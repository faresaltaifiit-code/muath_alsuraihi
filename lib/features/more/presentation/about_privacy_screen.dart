import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_urls.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../tasmee/voice_share.dart';
import 'app_licenses.dart';

class AboutPrivacyScreen extends StatelessWidget {
  const AboutPrivacyScreen({super.key});

  static final Future<PackageInfo> _packageInfo = PackageInfo.fromPlatform();

  static Future<void> _open(BuildContext context, String url) async {
    try {
      if (await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Keep the current screen available.
    }
    if (context.mounted) {
      showAppMessage(context, 'تعذر فتح الرابط الآن.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('عن التطبيق والخصوصية')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Center(child: BrandMark(size: 76)),
            const SizedBox(height: 14),
            Center(
                child: AppNameText(
                    style: Theme.of(context).textTheme.headlineSmall)),
            const SizedBox(height: 4),
            FutureBuilder<PackageInfo>(
              future: _packageInfo,
              builder: (context, snapshot) => Text(
                snapshot.hasData
                    ? 'تلاوات $kReciterName · الإصدار ${snapshot.data!.version}'
                    : 'تلاوات $kReciterName',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            const SizedBox(height: 14),
            _SectionCard(
              title: 'خصوصيتك',
              child: Column(
                children: [
                  const _CheckRow('بدون إعلانات'),
                  const _CheckRow('بدون تتبع أو تحليلات'),
                  const _CheckRow('بدون حسابات أو اشتراكات'),
                  const _CheckRow('المفضلة والختمات والسجل على جهازك'),
                  _CheckRow(VoiceShare.available ? 'لا يُرسل صوتك إلا بموافقتك' : 'صوتك في التسميع يبقى على جهازك'),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.policy_outlined),
                title: const Text('سياسة الخصوصية'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _open(context, AppUrls.privacyPolicy),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('التراخيص'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showAppLicenses(context),
              ),
            ),
          ],
        ),
      );
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            child,
          ]),
        ),
      );
}

class _CheckRow extends StatelessWidget {
  const _CheckRow(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          const Icon(Icons.check_circle_rounded,
              color: AppColors.emerald, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(label)),
        ]),
      );
}
