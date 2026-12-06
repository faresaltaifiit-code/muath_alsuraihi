import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_preview.dart';

void main() {
  testWidgets('pages and controls are available', (tester) async {
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    expect(find.textContaining('الصفحة 1'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsWidgets);
    final viewer =
        tester.widget<InteractiveViewer>(find.byType(InteractiveViewer).first);
    expect(viewer.maxScale, greaterThan(1));
    expect(viewer.panEnabled, isFalse);
    await tester.tap(find.byType(InteractiveViewer).first);
    await tester.pump();
    expect(find.textContaining('معاينة تجريبية'), findsNothing);
  });

  testWidgets('pinch zooms and scrolling pages is disabled while zoomed',
      (tester) async {
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    final center = tester.getCenter(find.byType(InteractiveViewer).first);
    final first =
        await tester.startGesture(center - const Offset(30, 0), pointer: 1);
    final second =
        await tester.startGesture(center + const Offset(30, 0), pointer: 2);
    await first.moveBy(const Offset(-80, 0));
    await second.moveBy(const Offset(80, 0));
    await tester.pump();
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
    final viewer =
        tester.widget<InteractiveViewer>(find.byType(InteractiveViewer).first);
    expect(viewer.transformationController!.value.getMaxScaleOnAxis(),
        greaterThan(1));
    expect(viewer.panEnabled, isTrue);
    expect(tester.widget<PageView>(find.byType(PageView)).physics,
        isA<NeverScrollableScrollPhysics>());
  });

  testWidgets('swipe left advances and right goes back', (tester) async {
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    await tester.drag(
        find.byType(InteractiveViewer).first, const Offset(-350, 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('الصفحة 2'), findsOneWidget);
    await tester.drag(
        find.byType(InteractiveViewer).last, const Offset(350, 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('الصفحة 1'), findsOneWidget);
  });

  for (final size in [const Size(390, 844), const Size(844, 390)]) {
    testWidgets('fits and zooms without distortion at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const PreviewApp());
      await tester.pumpAndSettle();
      final page = tester.getSize(find.byType(AspectRatio).first);
      expect(page.width / page.height, closeTo(699 / 985, .001));
      final viewer = find.byType(InteractiveViewer).first;
      final center = tester.getCenter(viewer);
      final a =
          await tester.startGesture(center - const Offset(30, 0), pointer: 1);
      final b =
          await tester.startGesture(center + const Offset(30, 0), pointer: 2);
      await a.moveBy(const Offset(-60, 0));
      await b.moveBy(const Offset(60, 0));
      await tester.pump();
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
      var state = tester.widget<InteractiveViewer>(viewer);
      expect(state.transformationController!.value.getMaxScaleOnAxis(),
          greaterThan(1));
      expect(state.panEnabled, isTrue);
      final before = state.transformationController!.value.getTranslation();
      await tester.drag(viewer, const Offset(30, 30));
      await tester.pumpAndSettle();
      state = tester.widget<InteractiveViewer>(viewer);
      expect(state.transformationController!.value.getTranslation(),
          isNot(equals(before)));
      expect(find.textContaining('الصفحة 1'), findsOneWidget);
    });
  }
}

