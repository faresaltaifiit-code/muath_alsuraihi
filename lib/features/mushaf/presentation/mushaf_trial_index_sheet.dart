import 'package:flutter/material.dart';
import '../data/mushaf_trial_index.dart';

Future<int?> showTrialIndex(BuildContext context) => showModalBottomSheet<int>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => const _TrialIndex(),
);

class _TrialIndex extends StatefulWidget {
  const _TrialIndex();
  @override
  State<_TrialIndex> createState() => _TrialIndexState();
}

class _TrialIndexState extends State<_TrialIndex> {
  String query = '';
  String normalize(String input) => input.trim().replaceAll('أ', 'ا').replaceAll('إ', 'ا').replaceAll('آ', 'ا')
      .replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
        final code = m[0]!.codeUnitAt(0);
        return '${code - (code >= 0x6f0 ? 0x6f0 : 0x660)}';
      });
  @override
  Widget build(BuildContext context) {
    final q = normalize(query);
    bool matches(String value) => q.isEmpty || normalize(value).contains(q);
    return SafeArea(child: Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.viewInsetsOf(context).bottom + 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('الفهرس · الصفحات المتاحة', style: Theme.of(context).textTheme.titleLarge),
        TextField(onChanged: (value) => setState(() => query = value),
          decoration: const InputDecoration(labelText: 'ابحث باسم السورة أو رقم الجزء أو الصفحة', prefixIcon: Icon(Icons.search))),
        Flexible(child: ListView(shrinkWrap: true, children: [
          for (final entry in [('سورة الفاتحة', 1), ('سورة البقرة', 2), ('الجزء 1', 1)])
            if (matches(entry.$1)) ListTile(title: Text(entry.$1), subtitle: Text('صفحة ${entry.$2}'), onTap: () => Navigator.pop(context, entry.$2)),
          for (final page in trialPages)
            if (q.isEmpty || matches('صفحة ${page.page}'))
              ListTile(title: Text('صفحة ${page.page}'), subtitle: Text('سورة ${page.surah}'), onTap: () => Navigator.pop(context, page.page)),
        ])),
      ]),
    ));
  }
}
