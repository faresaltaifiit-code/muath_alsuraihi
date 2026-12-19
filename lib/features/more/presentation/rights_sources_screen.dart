import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_strings.dart';
import '../../mushaf/data/mushaf_verse_search.dart';

const kRecitationsRightsText =
    'التلاوات للقارئ معاذ بن ماجد السريحي، وتُقدَّم كما هي بجودتها الأصلية دون تعديل أو ضغط.';

bool _fontLicenseAdded = false;

/// The fonts are the only licensed files Flutter does not list by itself.
void _addFontLicense() {
  if (_fontLicenseAdded) return;
  _fontLicenseAdded = true;
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      const ['Amiri', 'Tajawal'],
      await rootBundle.loadString('assets/fonts/OFL.txt'),
    );
    yield const LicenseEntryWithLineBreaks(['umm-alqura-prayer-times'], '''
MIT License

Copyright (c) 2026 Ihsan

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
''');
  });
}

class RightsSourcesScreen extends StatelessWidget {
  const RightsSourcesScreen({super.key});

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
        appBar: AppBar(title: const Text('الحقوق والمصادر')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const _Source(
              icon: Icons.graphic_eq_rounded,
              title: 'التلاوات والأذان',
              text: '$kRecitationsRightsText\n\n'
                  'الأذان بصوت معاذ السريحي أو أحمد النفيس. وأذكار الصباح والمساء المسموعة بصوت راشد الحليبة، وآيات السكينة بصوت أحمد النفيس، وتُنشر بإذنهما.',
            ),
            const _Source(
              icon: Icons.menu_book_rounded,
              title: 'المصحف',
              text: 'مصحف المدينة النبوية برواية حفص عن عاصم، إصدار مجمع الملك فهد لطباعة المصحف الشريف.\n\n'
                  'مواضع الآيات والكلمات على الصفحات من Quran.ws بترخيص CC BY 4.0، مع تعديلها لتناسب التطبيق.',
              links: {
                'مجمع الملك فهد': 'https://qurancomplex.gov.sa/mushaf-printing/',
                'Quran.ws': 'https://github.com/quran-ws/quran-svg',
                'CC BY 4.0': 'https://creativecommons.org/licenses/by/4.0/',
              },
            ),
            const _Source(
              icon: Icons.search_rounded,
              title: 'النص القرآني',
              text: 'النص المستخدم في البحث والأذكار والتسميع من Tanzil Project، الإصدار 1.1، دون تغيير.',
              notice: 'Tanzil Quran Text\nCopyright (C) 2007-2021 Tanzil Project\nCreative Commons Attribution 3.0',
              links: {
                'tanzil.net': MushafVerseSearchIndex.sourceUrl,
                'CC BY 3.0': 'https://creativecommons.org/licenses/by/3.0/',
              },
            ),
            const _Source(
              icon: Icons.favorite_rounded,
              title: 'الأذكار والأدعية',
              text: 'من القرآن الكريم وكتب السنة، ومصدر كل ذكر مكتوب معه. وكلام أذكار الصباح والمساء وترتيبها على تسجيلها الصوتي في التطبيق.',
            ),
            const _Source(
              icon: Icons.mic_rounded,
              title: 'تسميع الحفظ',
              text: 'محرك التسميع Tilawa SDK بترخيص MIT، ونموذج Tilawa V3 Lite من Tilawa (tilawa.dev) بترخيص CC BY 4.0، دون تعديل. دُرّب النموذج على مصادر منها tlog من ترتيل، وبقيتها في صفحة النموذج.',
              links: {
                'مصادر النموذج': 'https://github.com/yazinsai/tilawa/blob/main/docs/model-card.md',
                'CC BY 4.0': 'https://creativecommons.org/licenses/by/4.0/',
              },
            ),
            const _Source(
              icon: Icons.schedule_rounded,
              title: 'مواقيت الصلاة',
              text: 'تُحسب المواقيت والتاريخ الهجري على جهازك بطريقة تقويم أم القرى. وضُبط الحساب على جداول التقويم المنشورة بالاستفادة من مشروع umm-alqura-prayer-times بترخيص MIT.\n\nوتُعدَّل بداية الشهر الهجري تلقائيًا حسب الإعلان في السعودية من خدمة AlAdhan.',
              links: {
                'aladhan.com': 'https://aladhan.com/',
                'تقويم أم القرى': 'https://www.ummulqura.org.sa/',
                'umm-alqura-prayer-times': 'https://github.com/sultan-algarbi/umm-alqura-prayer-times',
              },
            ),
            const _Source(
              icon: Icons.text_fields_rounded,
              title: 'الخطوط',
              text: 'خط Amiri من مشروع الخط الأميري، وخط Tajawal من Boutros International، بترخيص SIL Open Font License 1.1.',
              links: {'رخصة الخطوط': 'https://openfontlicense.org/'},
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.code_rounded),
                title: const Text('تراخيص البرمجيات'),
                subtitle: const Text('نصوص تراخيص المكتبات والخطوط'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  _addFontLicense();
                  showLicensePage(
                    context: context,
                    applicationName: AppStrings.appName,
                  );
                },
              ),
            ),
          ],
        ),
      );
}

class _Source extends StatelessWidget {
  const _Source({
    required this.icon,
    required this.title,
    required this.text,
    this.notice,
    this.links = const {},
  });
  final IconData icon;
  final String title;
  final String text;
  final String? notice;
  final Map<String, String> links;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
              ]),
              const SizedBox(height: 10),
              Text(text),
              if (notice != null) ...[
                const SizedBox(height: 10),
                Text(
                  notice!,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
              if (links.isNotEmpty) ...[
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  children: [
                    for (final MapEntry(:key, :value) in links.entries)
                      TextButton(
                        onPressed: () => RightsSourcesScreen._open(context, value),
                        child: Text(key),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
