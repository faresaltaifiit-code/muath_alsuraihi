import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/app_colors.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/widgets/app_design_widgets.dart';

void main() {
  for (final (name, theme) in [('light', AppTheme.light), ('dark', AppTheme.dark)]) {
    testWidgets('every sign is drawn within its tile, $name', (tester) async {
      for (final color in const [AppColors.emerald, AppColors.goldAccent, AppColors.favoriteRed]) {
        await tester.pumpWidget(MaterialApp(theme: theme, home: Scaffold(body: Wrap(children: [
          for (final sign in AppSign.values) TintedIconTile(sign: sign, color: color, size: 42),
        ]))));
        expect(tester.takeException(), isNull);
        expect(find.byType(TintedIconTile), findsNWidgets(AppSign.values.length));
        expect(tester.getSize(find.byType(TintedIconTile).first), const Size(42, 42));
      }
    });
  }

  testWidgets('a heading between two lines fits a narrow page and large text', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const MediaQuery(
      data: MediaQueryData(size: Size(320, 568), textScaler: TextScaler.linear(2)),
      child: Scaffold(body: Padding(
        padding: EdgeInsets.symmetric(horizontal: 18),
        child: IntrinsicHeight(child: Column(children: [
          AppSectionTitle('تابع تلاوات القارئ معاذ السريحي', lined: true),
          AppSectionTitle('المظهر', lined: true),
        ])),
      )),
    )));
    expect(tester.takeException(), isNull);
    expect(tester.getCenter(find.text('المظهر')).dx, moreOrLessEquals(160, epsilon: 1));
  });
}
