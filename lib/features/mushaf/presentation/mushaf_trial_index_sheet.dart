import 'package:flutter/material.dart';
import '../data/mushaf_trial_index.dart';
import '../data/mushaf_catalog.dart';

Future<int?> showTrialIndex(BuildContext context, {MushafCatalog? catalog}) => showModalBottomSheet<int>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _TrialIndex(catalog: catalog ?? trialCatalog),
);

class _TrialIndex extends StatefulWidget {
  const _TrialIndex({required this.catalog});
  final MushafCatalog catalog;
  @override
  State<_TrialIndex> createState() => _TrialIndexState();
}

class _TrialIndexState extends State<_TrialIndex> {
  String query = '';
  String normalize(String input) => normalizeMushafSearch(input);
  @override
  Widget build(BuildContext context) {
    final q = normalize(query);
    final surahs = <int, (String, int)>{};
    final juzs = <int, (String, int)>{};
    for (final page in widget.catalog.pages) {
      for (final range in page.ranges) {
        surahs.putIfAbsent(range.surah, () => ('سورة ${range.name}', page.page));
      }
      juzs.putIfAbsent(page.juz, () => ('الجزء ${page.juz}', page.page));
    }
    bool matches(String value) => q.isEmpty || normalize(value).contains(q);
    final reference = RegExp(r'^(\d{1,3})\s*[:：]\s*(\d{1,3})$').firstMatch(q);
    final results = <(String, String, int)>[];
    if (reference != null) {
      final surah = int.parse(reference.group(1)!);
      final verse = int.parse(reference.group(2)!);
      for (final page in widget.catalog.pages) {
        for (final range in page.ranges) {
          if (range.surah == surah && verse >= range.firstVerse && verse <= range.lastVerse) {
            results.add(('سورة ${range.name} · الآية $verse', 'صفحة ${page.page}', page.page));
          }
        }
      }
    } else {
      for (final entry in [...surahs.values, ...juzs.values]) {
        if (matches(entry.$1)) results.add((entry.$1, 'صفحة ${entry.$2}', entry.$2));
      }
      for (final page in widget.catalog.pages) {
        if (q.isEmpty || matches('صفحة ${page.page}') || page.ranges.any((range) => matches(range.name))) {
          results.add(('صفحة ${page.page}', 'سورة ${page.ranges.first.name}', page.page));
        }
      }
    }
    return SafeArea(child: Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.viewInsetsOf(context).bottom + 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('الفهرس · الصفحات المتاحة', style: Theme.of(context).textTheme.titleLarge),
        TextField(onChanged: (value) => setState(() => query = value),
          decoration: const InputDecoration(labelText: 'ابحث باسم السورة أو رقم الجزء أو الصفحة', prefixIcon: Icon(Icons.search))),
        if (widget.catalog.pages.length > 4)
          const Padding(padding: EdgeInsets.all(8), child: Text('للبحث برقم آية: اكتب رقم السورة ثم : ثم رقم الآية، مثل 2:255')),
        Flexible(child: results.isEmpty ? const Center(child: Text('لا توجد نتائج')) : ListView.builder(
          shrinkWrap: true,
          itemCount: results.length,
          itemBuilder: (context, i) {
            final result = results[i];
            return ListTile(title: Text(result.$1), subtitle: Text(result.$2),
              onTap: () => Navigator.pop(context, result.$3));
          },
        )),
      ]),
    ));
  }
}
