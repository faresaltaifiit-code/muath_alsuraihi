import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/widgets/offline_intro.dart';

void main() {
  testWidgets('offline introduction stays dismissed after reopening',
      (tester) async {
    SharedPreferences.setMockInitialValues({});

    Widget screen() => const MaterialApp(
      home: Scaffold(
        body: OfflineIntro(
          storageKey: 'test_offline_intro',
          message: 'Offline information',
        ),
      ),
    );

    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();

    expect(find.text('Offline information'), findsOneWidget);

    await tester.tap(find.text('فهمت'));
    await tester.pumpAndSettle();

    expect(find.text('Offline information'), findsNothing);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('test_offline_intro'), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();

    expect(find.text('Offline information'), findsNothing);
  });
}