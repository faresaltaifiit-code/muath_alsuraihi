import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../widgets/app_layout.dart';

/// Where the Quran of the app and its explanation come from, in one place.
/// QuranEnc.com asks for the publisher, the source and the version of its books.
class QuranSourcesScreen extends StatelessWidget {
  const QuranSourcesScreen({super.key});

  static const _sources = [
    (Icons.auto_stories_outlined, 'صفحات المصحف', 'مصحف المدينة النبوية',
        ['مجمع الملك فهد لطباعة المصحف الشريف']),
    (Icons.notes_rounded, 'نص القرآن الكريم', 'مشروع تنزيل',
        ['tanzil.net · الإصدار 1.1']),
    (Icons.menu_book_rounded, 'التفسير', 'المختصر في تفسير القرآن الكريم',
        ['مركز تفسير للدراسات القرآنية', 'QuranEnc.com · الإصدار 1.0.0']),
    (Icons.lightbulb_outline_rounded, 'معاني الكلمات', 'السراج في بيان غريب القرآن',
        ['محمد الخضيري', 'QuranEnc.com · الإصدار 1.0.1']),
    (Icons.format_quote_rounded, 'قراءة سورة الكهف يوم الجمعة', 'حديث أبي سعيد الخدري رضي الله عنه',
        ['رواه الحاكم (3392) والبيهقي (6209)، وصحّحه الألباني',
          'ورجّح بعض أهل العلم أنه من قول أبي سعيد']),
    (Icons.grid_on_rounded, 'مواضع الآيات والكلمات', 'Quran.ws', <String>[]),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = dark ? AppColors.softGold : AppColors.goldAccent;
    return Scaffold(
      appBar: AppBar(title: const Text('مصادر القرآن والتفسير')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
          children: [
            AppListCard(children: [
              for (final (icon, use, name, details) in _sources)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  child: Row(children: [
                    Icon(icon, size: 26, color: accent),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(use, style: theme.textTheme.bodySmall?.copyWith(color: accent, fontWeight: FontWeight.w700)),
                      Text(name, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      for (final detail in details) Text(detail, style: theme.textTheme.bodyMedium),
                    ])),
                  ]),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}
