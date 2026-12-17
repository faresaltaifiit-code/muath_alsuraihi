import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_ayah_bar.dart';

void main() {
  testWidgets('the actions of an ayah fit every phone and say what they do', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final taps = <String>[];
    for (final (width, scale, theme) in [
      (320.0, 1.6, AppTheme.light), (390.0, 1.0, AppTheme.dark), (844.0, 1.0, AppTheme.light),
    ]) {
      tester.view.physicalSize = Size(width, 500);
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Directionality(textDirection: TextDirection.rtl, child: MediaQuery(
          data: MediaQueryData(size: Size(width, 500), textScaler: TextScaler.linear(scale)),
          child: Scaffold(body: Align(alignment: Alignment.bottomCenter, child: MushafAyahBar(
            surah: 'آل عمران', ayah: 186,
            onListen: () => taps.add('listen'), onRepeat: () => taps.add('repeat'),
            onRecite: () => taps.add('recite'),
            onMark: () => taps.add('mark'), onClose: () => taps.add('close'))))))));
      expect(tester.takeException(), isNull);
      expect(find.text('سورة آل عمران'), findsOneWidget);
      expect(find.text('١٨٦'), findsOneWidget);
    }
    for (final label in ['استمع من هنا', 'سمّع من هنا', 'كرّر للحفظ', 'ضع فاصل']) {
      await tester.tap(find.text(label));
    }
    await tester.tap(find.byTooltip('إغلاق'));
    expect(taps, ['listen', 'recite', 'repeat', 'mark', 'close']);
  });
}
