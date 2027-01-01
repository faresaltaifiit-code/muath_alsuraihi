import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../widgets/quiet_loading.dart';
import '../../../widgets/app_layout.dart';
import 'package:flutter/services.dart';

import '../../mushaf/data/mushaf_verse_search.dart';

bool _added = false;

/// The licences of the Quran text, the word positions, the Tasmee model, the
/// fonts and the prayer tables ask to be named in the app. Flutter lists only
/// the packages by itself, so these are added to the same page.
void _addSources() {
  if (_added) return;
  _added = true;
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      const ['Amiri', 'Tajawal'],
      await rootBundle.loadString('assets/fonts/OFL.txt'),
    );
    yield const LicenseEntryWithLineBreaks(['Thmanyah'], '''
Thmanyah Sans and Thmanyah Serif Display, the fonts of Thmanyah (thmanyah.com), used inside this app with their permission.
''');
    yield const LicenseEntryWithLineBreaks(['Open-Meteo'], '''
Weather data by Open-Meteo.com, made into one word for each city. Dust from the CAMS global forecast.

Creative Commons Attribution 4.0

https://creativecommons.org/licenses/by/4.0/

https://open-meteo.com/
''');
    yield const LicenseEntryWithLineBreaks(['Tanzil Quran Text'], '''
Tanzil Quran Text, version 1.1, used without changes.

Copyright (C) 2007-2021 Tanzil Project

Creative Commons Attribution 3.0

https://creativecommons.org/licenses/by/3.0/

${MushafVerseSearchIndex.sourceUrl}
''');
    yield const LicenseEntryWithLineBreaks(['Quran.ws'], '''
Positions of the ayahs and words on the Mushaf pages, from Quran.ws, adapted for this app.

Creative Commons Attribution 4.0

https://creativecommons.org/licenses/by/4.0/

https://github.com/quran-ws/quran-svg
''');
    yield const LicenseEntryWithLineBreaks(['Madinah Mushaf'], '''
Published by the King Fahd Complex for the Printing of the Holy Quran.

https://qurancomplex.gov.sa/mushaf-printing/
''');
    yield const LicenseEntryWithLineBreaks(['Tilawa V3 Lite'], '''
Speech model by Tilawa (tilawa.dev), used without changes.

Creative Commons Attribution 4.0

https://creativecommons.org/licenses/by/4.0/

Training sources, including tlog by Tarteel:

https://github.com/yazinsai/tilawa/blob/main/docs/model-card.md
''');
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

void showAppLicenses(BuildContext context) {
  _addSources();
  Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const _LicensesPage()));
}

String _count(int count) => switch (count) {
      1 => 'ترخيص واحد',
      2 => 'ترخيصان',
      <= 10 => '$count تراخيص',
      _ => '$count ترخيصًا',
    };

/// Everything the app is built with, by name.
class _LicensesPage extends StatefulWidget {
  const _LicensesPage();

  @override
  State<_LicensesPage> createState() => _LicensesPageState();
}

class _LicensesPageState extends State<_LicensesPage> {
  late final _all = _read();

  static Future<List<MapEntry<String, List<LicenseEntry>>>> _read() async {
    final all = <String, List<LicenseEntry>>{};
    await for (final entry in LicenseRegistry.licenses) {
      for (final name in entry.packages) {
        (all[name] ??= []).add(entry);
      }
    }
    return all.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('التراخيص')),
        body: FutureBuilder(
          future: _all,
          builder: (context, snapshot) {
            final all = snapshot.data;
            if (all == null) return const QuietLoading();
            return SafeArea(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                itemCount: all.length,
                itemBuilder: (context, index) {
                  final MapEntry(key: name, value: entries) = all[index];
                  return JoinedRow(
                    index: index,
                    count: all.length,
                    child: AppListRow(
                      icon: Icons.description_outlined,
                      title: name,
                      subtitle: _count(entries.length),
                      onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => _LicensePage(name, entries))),
                    ),
                  );
                },
              ),
            );
          },
        ),
      );
}

/// The words of the licences of one name, as they were written.
class _LicensePage extends StatelessWidget {
  const _LicensePage(this.name, this.entries);
  final String name;
  final List<LicenseEntry> entries;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    final texts = [
      for (final entry in entries)
        [
          for (final paragraph in entry.paragraphs) paragraph.text,
        ],
    ];
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: SafeArea(
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
          itemCount: texts.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) => AppListCard(children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(texts[index].join('\n\n'), style: style),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
