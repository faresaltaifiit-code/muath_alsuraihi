import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:muath_alsuraihi/features/more/presentation/about_privacy_screen.dart';

void main() {
  for (final brightness in [
    Brightness.light,
    Brightness.dark,
  ]) {
    testWidgets(
      'Quran source rights are accessible in $brightness',
      (tester) async {
        await tester.binding.setSurfaceSize(
          const Size(390, 844),
        );

        addTearDown(
          () => tester.binding.setSurfaceSize(null),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: AboutPrivacyScreen(),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(
          find.text('عن التطبيق والخصوصية'),
          findsOneWidget,
        );

        expect(
          find.text('خصوصيتك'),
          findsOneWidget,
        );

        await tester.scrollUntilVisible(
          find.text('حقوق التلاوات'),
          150,
        );

        expect(
          find.text(kRecitationsRightsText),
          findsOneWidget,
        );

        await tester.scrollUntilVisible(
          find.text('المصادر وحقوق الاستخدام'),
          150,
        );

        expect(
          find.textContaining('Tanzil Project'),
          findsWidgets,
        );

        await tester.scrollUntilVisible(
          find.text('tanzil.net'),
          150,
        );

        expect(
          find.widgetWithText(
            TextButton,
            'tanzil.net',
          ),
          findsOneWidget,
        );

        expect(tester.takeException(), isNull);
      },
    );
  }
}