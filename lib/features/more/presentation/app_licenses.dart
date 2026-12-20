import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_strings.dart';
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
  showLicensePage(context: context, applicationName: AppStrings.appName);
}
