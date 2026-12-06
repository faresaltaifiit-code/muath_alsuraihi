import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  void portrait(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('pages and controls are available', (tester) async {
    portrait(tester);
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    expect(find.textContaining('الصفحة 1'), findsNothing);
    expect(find.byType(InteractiveViewer), findsWidgets);
    final viewer =
        tester.widget<InteractiveViewer>(find.byType(InteractiveViewer).first);
    expect(viewer.maxScale, greaterThan(1));
    expect(viewer.panEnabled, isFalse);
    await tester.tap(find.byType(InteractiveViewer).first);
    await tester.pump();
    expect(find.textContaining('الصفحة 1'), findsOneWidget);
  });

  testWidgets('pinch zooms and scrolling pages is disabled while zoomed',
      (tester) async {
    portrait(tester);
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

  testWidgets('swipe right advances and left goes back', (tester) async {
    portrait(tester);
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(InteractiveViewer).first);
    await tester.pumpAndSettle();
    await tester.drag(
        find.byType(InteractiveViewer).first, const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('الصفحة 2'), findsOneWidget);
    await tester.drag(
        find.byType(InteractiveViewer).last, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('الصفحة 1'), findsOneWidget);
  });

  testWidgets('the current page moves right while advancing', (tester) async {
    portrait(tester);
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    final page = find.byWidgetPredicate((widget) =>
        widget is Image &&
        widget.image is AssetImage &&
        (widget.image as AssetImage).assetName.endsWith('page-001.png'));
    final before = tester.getTopLeft(page).dx;
    final gesture = await tester
        .startGesture(tester.getCenter(find.byType(InteractiveViewer).first));
    await gesture.moveBy(const Offset(50, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(150, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.getTopLeft(page).dx, greaterThan(before));
    await tester.pumpAndSettle();
  });

  for (final size in [const Size(390, 844), const Size(844, 390)]) {
    testWidgets('fits and zooms without distortion at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const PreviewApp());
      await tester.pumpAndSettle();
      await tester.tap(find.byType(InteractiveViewer).first);
      await tester.pumpAndSettle();
      final page = tester.getSize(find.byType(AspectRatio).first);
      expect(page.width / page.height, closeTo(699 / 985, .001));
      final viewer = find.byType(InteractiveViewer).first;
      final base = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!
          .value
          .getMaxScaleOnAxis();
      if (size.width > size.height) {
        expect(page.width * base, closeTo(size.width, 1));
      } else {
        expect(base, closeTo(1, .01));
      }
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
          greaterThan(base));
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

  testWidgets('landscape can pan vertically and turn to the next page',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    final viewer = find.byType(InteractiveViewer).first;
    final controller =
        tester.widget<InteractiveViewer>(viewer).transformationController!;
    final beforeY = controller.value.getTranslation().y;
    await tester.drag(viewer, const Offset(0, -130));
    await tester.pumpAndSettle();
    expect(controller.value.getTranslation().y, lessThan(beforeY));
    await tester.drag(viewer, const Offset(250, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(InteractiveViewer).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('الصفحة 2'), findsOneWidget);
  });

  testWidgets('landscape stays enlarged after zooming out and turning a page',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    var viewer = find.byType(InteractiveViewer).first;
    var controller =
        tester.widget<InteractiveViewer>(viewer).transformationController!;
    final base = controller.value.getMaxScaleOnAxis();
    final center = tester.getCenter(viewer);
    final a =
        await tester.startGesture(center - const Offset(100, 0), pointer: 1);
    final b =
        await tester.startGesture(center + const Offset(100, 0), pointer: 2);
    await a.moveBy(const Offset(70, 0));
    await b.moveBy(const Offset(-70, 0));
    await tester.pump();
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(
        controller.value.getMaxScaleOnAxis(), greaterThanOrEqualTo(base - .01));
    await tester.drag(viewer, const Offset(250, 0));
    await tester.pumpAndSettle();
    viewer = find.byType(InteractiveViewer).last;
    controller =
        tester.widget<InteractiveViewer>(viewer).transformationController!;
    expect(
        controller.value.getMaxScaleOnAxis(), greaterThanOrEqualTo(base - .01));
  });

  testWidgets('bookmark saves and restores the selected verse', (tester) async {
    portrait(tester);
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(InteractiveViewer).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('حفظ علامة'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, '3'));
    await tester.pumpAndSettle();
    expect(
        (await SharedPreferences.getInstance()).getInt('mushaf_bookmark_verse'),
        3);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(InteractiveViewer).first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('الانتقال للعلامة'), findsOneWidget);
  });
}

