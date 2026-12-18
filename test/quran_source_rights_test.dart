import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/more/presentation/about_privacy_screen.dart';
import 'package:muath_alsuraihi/features/more/presentation/rights_sources_screen.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('every source is credited, dark: $dark', (tester) async {
      // A text cached by the previous test never completes in this one.
      rootBundle.clear();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 4000);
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

      await tester.tap(find.text('الحقوق والمصادر'));
      await tester.pumpAndSettle();
      for (final credit in [
        kRecitationsRightsText,
        'أحمد النفيس',
        'راشد الحليبة',
        'مجمع الملك فهد لطباعة المصحف الشريف',
        'Quran.ws بترخيص CC BY 4.0',
        'Copyright (C) 2007-2021 Tanzil Project',
        'وترتيبها على تسجيلها الصوتي في التطبيق',
        'Tilawa (tilawa.dev) بترخيص CC BY 4.0',
        'بطريقة تقويم أم القرى',
        'SIL Open Font License 1.1',
      ]) {
        expect(find.textContaining(credit), findsOneWidget, reason: credit);
      }
      expect(find.widgetWithText(TextButton, 'tanzil.net'), findsOneWidget);

      await tester.tap(find.text('تراخيص البرمجيات'));
      // The licences are read from a file; wait for them, not for the spinner.
      for (var i = 0; i < 50 && find.text('Amiri').evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100), () {}));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Amiri'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
