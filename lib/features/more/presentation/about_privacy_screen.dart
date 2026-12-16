import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../mushaf/data/mushaf_verse_search.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/constants/app_urls.dart';
import '../../../widgets/app_design_widgets.dart';

const kRecitationsRightsText =
    'التلاوات للقارئ معاذ بن ماجد السريحي، وتُقدَّم كما هي بجودتها الأصلية دون تعديل أو ضغط.';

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
            Text(AppStrings.appName,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall),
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
                  Text('مواقيت الصلاة: يُرسل موقعك التقريبي (بدقة نحو كيلومتر)، أو موقع المدينة التي تختارها، إلى خدمة AlAdhan لحساب المواقيت. لا يُرسل معه اسمك أو أي معرّف.'),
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
            _SectionCard(
              title: 'حقوق التلاوات',
              child: const Text(kRecitationsRightsText,
                  textAlign: TextAlign.center),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'المصادر وحقوق الاستخدام',
              child: Column(
                children: [
                  const Text('مصحف المدينة النبوية برواية حفص عن عاصم، إصدار مجمع الملك فهد لطباعة المصحف الشريف.', textAlign: TextAlign.center),
                  TextButton(onPressed: () => launchUrl(Uri.parse('https://qurancomplex.gov.sa/mushaf-printing/'), mode: LaunchMode.externalApplication), child: const Text('مصدر المصحف وحقوق استخدامه')),
                  const SizedBox(height: 8),
                  const Text(
                    'النص القرآني المستخدم في البحث والأذكار والتسميع: Tanzil Project — الإصدار 1.1',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Copyright (C) 2007-2021 Tanzil Project\n'
                    'Creative Commons Attribution 3.0',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12),
                  ),
                  const Text('محرك التسميع Tilawa SDK بترخيص MIT. نموذج Tilawa V3 Lite من Tilawa بترخيص CC BY 4.0. الصوت يُعالج على الجهاز، ويُستخدم الاتصال لتنزيل النموذج ومرجعه عند الحاجة.'),
                  TextButton(onPressed: () => launchUrl(Uri.parse('https://github.com/yazinsai/tilawa/blob/main/docs/model-card.md'), mode: LaunchMode.externalApplication), child: const Text('حقوق نموذج التسميع ومصادره')),
                  TextButton(onPressed: () => launchUrl(Uri.parse('https://creativecommons.org/licenses/by/4.0/'), mode: LaunchMode.externalApplication), child: const Text('ترخيص نموذج التسميع')),
                  TextButton(onPressed: () => launchUrl(Uri.parse('https://creativecommons.org/licenses/by/3.0/'), mode: LaunchMode.externalApplication), child: const Text('ترخيص النص القرآني')),
                  TextButton(
                    onPressed: () => _open(context, MushafVerseSearchIndex.sourceUrl),
                    child: const Text('tanzil.net'),
                  ),
                ],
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
