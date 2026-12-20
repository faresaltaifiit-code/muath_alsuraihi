import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/more/presentation/about_privacy_screen.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('every source is credited, dark: $dark', (tester) async {
      // A text cached by the previous test never completes in this one.
      rootBundle.clear();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: AboutPrivacyScreen(),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('خصوصيتك'), findsOneWidget);

      // Short enough for one page, with the sources kept inside the licences.
      expect(find.textContaining('ما الذي يُرسل'), findsNothing);
      expect(find.text('الحقوق والمصادر'), findsNothing);
      expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.maxScrollExtent, 0);

      await tester.tap(find.text('التراخيص'));
      // The licences are read from a file; wait for them, not for the spinner.
      for (var i = 0; i < 50 && find.text('Amiri').evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100), () {}));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Amiri'), findsOneWidget);
      rootBundle.clear();
      final entries = (await tester.runAsync(() => LicenseRegistry.licenses.toList()))!;
      final credits = [
        for (final entry in entries) ...[...entry.packages, for (final p in entry.paragraphs) p.text],
      ].join('\n');
      for (final credit in [
        'Copyright (C) 2007-2021 Tanzil Project', 'tanzil.net', 'from Quran.ws', 'King Fahd Complex',
        'Tilawa (tilawa.dev)', 'tlog by Tarteel', 'umm-alqura-prayer-times', 'Tajawal',
      ]) {
        expect(credits, contains(credit), reason: credit);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
