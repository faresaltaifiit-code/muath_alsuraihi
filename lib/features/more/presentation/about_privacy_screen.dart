import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_urls.dart';
import '../../../widgets/app_design_widgets.dart';
import 'rights_sources_screen.dart';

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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر فتح الرابط الآن.')),
      );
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
            const SizedBox(height: 24),
            _SectionCard(
              title: 'خصوصيتك',
              child: const Column(
                children: [
                  _CheckRow('بدون إعلانات'),
                  _CheckRow('بدون تتبع أو تحليلات'),
                  _CheckRow('بدون حسابات أو اشتراكات'),
                  _CheckRow('المفضلة والختمات وموضع الاستماع وسجل التسميع تبقى على جهازك'),
                  _CheckRow('صوتك في التسميع يُعالج على جهازك ولا يُرسل'),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'ما الذي يُرسل عبر الإنترنت؟',
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('مواقيت الصلاة: تُحسب على جهازك دون إنترنت، ولا يُرسل موقعك إلى أي خدمة مواقيت.'),
                  SizedBox(height: 10),
                  Text('التاريخ الهجري: يسأل التطبيق خدمة AlAdhan عن بداية الشهر حسب الإعلان في السعودية، ولا يُرسل معه موقعك أو أي معلومة عنك.'),
                  SizedBox(height: 10),
                  Text('اسم مدينتك: عند استخدام موقعك الحالي يُعرف اسم المدينة عبر خدمة الخرائط في جهازك.'),
                  SizedBox(height: 10),
                  Text('الملاحظات: يُرسل النص الذي تكتبه إلى فريق التطبيق عند ضغط «إرسال» فقط.'),
                  SizedBox(height: 10),
                  Text('التنزيل والبث: يتصل التطبيق بمصادر التلاوات والمصحف ونموذج التسميع لتحميلها.'),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.policy_outlined),
                title: const Text('سياسة الخصوصية كاملة'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _open(context, AppUrls.privacyPolicy),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.workspace_premium_outlined),
                title: const Text('الحقوق والمصادر'),
                subtitle: const Text('التلاوات والمصحف والأذكار والتسميع'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const RightsSourcesScreen()),
                ),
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
