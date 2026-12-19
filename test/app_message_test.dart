import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/app_colors.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/widgets/app_layout.dart';

import 'app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<BuildContext> page(WidgetTester tester, {double scale = 1}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext inside;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: Scaffold(
        body: Builder(builder: (context) {
          inside = context;
          return const SizedBox.expand();
        }),
        bottomNavigationBar: const SizedBox(key: Key('bar'), height: 80),
      ),
    ));
    return inside;
  }

  testWidgets('floats over the bottom bar and shows what it is', (tester) async {
    final context = await page(tester);
    showAppMessage(context, 'تم', done: true);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor,
        AppColors.forestGreen);
    expect(tester.getBottomLeft(find.text('تم')).dy,
        lessThan(tester.getTopLeft(find.byKey(const Key('bar'))).dy));

    // A new message takes the place of the one before it.
    showAppMessage(context, 'تعذر فتح الرابط الآن.');
    await tester.pumpAndSettle();
    expect(find.text('تم'), findsNothing);
    expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('its button acts, and a long text fits in a large size',
      (tester) async {
    final context = await page(tester, scale: 2);
    var undone = false;
    showAppMessage(
      context,
      'تعذر تحميل الآية. تأكد من اتصالك بالإنترنت، أو نزّل السورة من التلاوات.',
      action: 'تراجع',
      onAction: () => undone = true,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('تراجع'));
    await tester.pumpAndSettle();
    expect(undone, isTrue);
    expect(find.byType(SnackBar), findsNothing);
  });
}
