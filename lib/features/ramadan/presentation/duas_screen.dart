import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../../widgets/app_share.dart';
import '../data/ramadan_duas.dart';
import 'ramadan_marks.dart';
import 'ramadan_page.dart';

const duasTitle = 'مناجاة';

/// The supplications of Ramadan, all of them narrated.
class DuasScreen extends StatefulWidget {
  const DuasScreen({super.key});

  @override
  State<DuasScreen> createState() => _DuasScreenState();
}

class _DuasScreenState extends State<DuasScreen> {
  RamadanDuas _section = RamadanDuas.qunut;

  @override
  Widget build(BuildContext context) => RamadanPage(
        title: duasTitle,
        icon: Icons.volunteer_activism_rounded,
        sky: MediaQuery.sizeOf(context).height < 640 ? 88 : 112,
        part: _section,
        head: RamadanPageHead(_section.title, 'كلها مأثورة، وتحت كل دعاء مصدره'),
        children: [
          AppTabs<RamadanDuas>(
            tabs: {for (final section in RamadanDuas.values) section: section.tab},
            selected: _section,
            onSelected: (section) => setState(() => _section = section),
          ),
          for (final dua in _section.duas) ...[
            const SizedBox(height: 11),
            _DuaCard(dua),
          ],
        ],
      );
}

class _DuaCard extends StatelessWidget {
  const _DuaCard(this.dua);
  final RamadanDua dua;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final color = Theme.of(context).brightness == Brightness.dark ? AppColors.softGold : AppColors.emerald;
    final whole = '${dua.text}\n${dua.source}';
    return RamadanCard(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 9),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(dua.when, style: text.bodyLarge?.copyWith(
              fontWeight: FontWeight.w700, height: 1.35, color: ramadanBrown(context)))),
          IconButton(
            tooltip: 'نسخ',
            icon: Icon(Icons.copy_rounded, size: 20, color: color),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: whole));
              if (context.mounted) showAppMessage(context, 'نُسخ الدعاء', done: true);
            },
          ),
          Builder(builder: (button) => IconButton(
            tooltip: 'مشاركة',
            icon: Icon(Icons.share_rounded, size: 20, color: color),
            onPressed: () => shareFrom(button, text: whole),
          )),
        ]),
        Text(dua.text, textAlign: TextAlign.center, style: text.titleMedium?.copyWith(fontFamily: AppFonts.sacred, 
            fontSize: 22, height: 1.85, fontWeight: FontWeight.w400)),
        const Divider(height: 14),
        Text(dua.source, textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(fontSize: AppText.body)),
      ]),
    );
  }
}
