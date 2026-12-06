import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void size(WidgetTester tester, Size value) {
    tester.view.physicalSize = value;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  TransformationController controller(WidgetTester tester, int page) => tester
      .widget<InteractiveViewer>(find.ancestor(
        of: find.byKey(ValueKey('mushaf-page-$page')),
        matching: find.byType(InteractiveViewer),
      ))
      .transformationController!;

  testWidgets(
      'landscape page is exactly 844 pixels wide and scrolls vertically',
      (tester) async {
    size(tester, const Size(844, 390));
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const ValueKey('mushaf-page-0'))).width,
        closeTo(844, 1));
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(find.byType(PageView), findsNothing);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).last);
    expect(scroll.position.pixels, 0);
    await tester.dragFrom(const Offset(422, 195), const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, greaterThan(0));
    final afterVertical = scroll.position.pixels;
    await tester.dragFrom(const Offset(720, 195), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, closeTo(afterVertical, 1));
    await tester.flingFrom(const Offset(422, 300), const Offset(0, -250), 1800);
    await tester.pumpAndSettle();
    await tester.flingFrom(const Offset(422, 300), const Offset(0, -250), 1800);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mushaf-page-1')), findsOneWidget);
    expect(find.text('البقرة'), findsOneWidget);
  });

  testWidgets('zoom locks paging and pages have independent transforms',
      (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    final first = controller(tester, 0);
    first.value = Matrix4.diagonal3Values(2, 2, 1);
    await tester.pumpAndSettle();
    expect(tester.widget<PageView>(find.byType(PageView)).physics,
        isA<NeverScrollableScrollPhysics>());
    await tester.dragFrom(const Offset(330, 400), const Offset(-280, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mushaf-page-0')), findsOneWidget);
    first.value = Matrix4.identity();
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(330, 400), const Offset(-280, 0));
    await tester.pumpAndSettle();
    final second = controller(tester, 1);
    expect(identical(first, second), isFalse);
    expect(second.value.getMaxScaleOnAxis(), closeTo(1, .01));
    await tester.dragFrom(const Offset(50, 400), const Offset(280, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mushaf-page-0')), findsOneWidget);
    expect(first.value.getMaxScaleOnAxis(), closeTo(1, .01));
  });

  testWidgets('rotation and double tap reset zoom', (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    final first = controller(tester, 0);
    first.value = Matrix4.diagonal3Values(2, 2, 1);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(first.value.getMaxScaleOnAxis(), closeTo(1, .01));
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    first.value = Matrix4.diagonal3Values(2, 2, 1);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(const Offset(195, 400));
    await tester.pumpAndSettle();
    expect(first.value.getMaxScaleOnAxis(), closeTo(1, .01));
  });

  testWidgets('tap toggles reading controls', (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    expect(find.byTooltip('حفظ علامة'), findsNothing);
    await tester.tapAt(const Offset(195, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byTooltip('حفظ علامة'), findsOneWidget);
    await tester.tapAt(const Offset(195, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byTooltip('حفظ علامة'), findsNothing);
  });

  testWidgets('bookmark stores the selected verse across reopen',
      (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(195, 300));
    await tester.pump(const Duration(milliseconds: 350));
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
    await tester.tapAt(const Offset(195, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byTooltip('الانتقال للعلامة'), findsOneWidget);
  });

  testWidgets('portrait image width is 390 pixels at unit scale',
      (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const ValueKey('mushaf-page-0'))).width,
        closeTo(390, 1));
    expect(controller(tester, 0).value.getMaxScaleOnAxis(), closeTo(1, .01));
  });

  testWidgets('pinch increases scale and locks page scrolling', (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    final a = await tester.startGesture(const Offset(150, 400), pointer: 1);
    final b = await tester.startGesture(const Offset(240, 400), pointer: 2);
    await a.moveBy(const Offset(-70, 0));
    await b.moveBy(const Offset(70, 0));
    await tester.pump();
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(controller(tester, 0).value.getMaxScaleOnAxis(), greaterThan(1.01));
    expect(tester.widget<PageView>(find.byType(PageView)).physics,
        isA<NeverScrollableScrollPhysics>());
  });

  testWidgets('normal scale enables page scrolling', (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    expect(tester.widget<PageView>(find.byType(PageView)).physics,
        isA<PageScrollPhysics>());
  });

  testWidgets('turning pages does not reset the other page controller',
      (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    final first = controller(tester, 0);
    await tester.dragFrom(const Offset(330, 400), const Offset(-280, 0));
    await tester.pumpAndSettle();
    final second = controller(tester, 1);
    second.value = Matrix4.diagonal3Values(2, 2, 1);
    await tester.pumpAndSettle();
    expect(first.value.getMaxScaleOnAxis(), closeTo(1, .01));
    second.value = Matrix4.identity();
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(50, 400), const Offset(280, 0));
    await tester.pumpAndSettle();
    expect(identical(first, controller(tester, 0)), isTrue);
  });

  testWidgets('rotation resets controllers for both pages', (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    final first = controller(tester, 0);
    await tester.dragFrom(const Offset(330, 400), const Offset(-280, 0));
    await tester.pumpAndSettle();
    final second = controller(tester, 1);
    first.value = Matrix4.diagonal3Values(2, 2, 1);
    second.value = Matrix4.diagonal3Values(3, 3, 1);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(first.value.getMaxScaleOnAxis(), closeTo(1, .01));
    expect(second.value.getMaxScaleOnAxis(), closeTo(1, .01));
  });

  testWidgets('controls overlay leaves the page in place', (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    final page = find.byKey(const ValueKey('mushaf-page-0'));
    final before = tester.getTopLeft(page);
    await tester.tapAt(const Offset(195, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byTooltip('حفظ علامة'), findsOneWidget);
    expect(tester.getTopLeft(page), before);
  });

  testWidgets('rotation retains the visible page in both directions',
      (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(330, 400), const Offset(-280, 0));
    await tester.pumpAndSettle();
    expect(find.text('البقرة'), findsOneWidget);
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(find.text('البقرة'), findsOneWidget);
    expect(find.byKey(const ValueKey('mushaf-page-1')), findsOneWidget);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('البقرة'), findsOneWidget);
    expect(find.byKey(const ValueKey('mushaf-page-1')), findsOneWidget);
  });

  testWidgets('adjacent pages are precached at device width', (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(MushafPreview));
    final image = ResizeImage(
      const AssetImage('assets/mushaf-preview/page-002.png'),
      width: (390 * 1260 / 704).ceil(),
    );
    final key = await image.obtainKey(createLocalImageConfiguration(context));
    expect(PaintingBinding.instance.imageCache.containsKey(key), isTrue);
  });

  testWidgets('portrait drag reveals both pages before release',
      (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(const Offset(330, 400));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-27, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.widget<PageView>(find.byType(PageView)).controller!.page,
        greaterThan(0));
    expect(find.byKey(const ValueKey('mushaf-page-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('mushaf-page-1')), findsOneWidget);
    final a = tester.getRect(find.byKey(const ValueKey('mushaf-page-0')));
    final b = tester.getRect(find.byKey(const ValueKey('mushaf-page-1')));
    expect(a.width, closeTo(b.width, 1));
    expect((a.right - b.left).abs(), lessThanOrEqualTo(1));
    expect(
        tester
            .widget<InteractiveViewer>(find.byType(InteractiveViewer).first)
            .minScale,
        1);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('double tap resets zoom without toggling controls',
      (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    final first = controller(tester, 0);
    first.value = Matrix4.diagonal3Values(2, 2, 1);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(first.value.getMaxScaleOnAxis(), closeTo(1, .01));
    expect(find.byTooltip('حفظ علامة'), findsNothing);
  });

  testWidgets('landscape keeps no extra list cache and uses bounded decoding',
      (tester) async {
    size(tester, const Size(844, 390));
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(2532, 1170);
    await tester.pumpWidget(const PreviewApp());
    await tester.pumpAndSettle();
    final list = tester
        .widget<ListView>(find.byKey(const ValueKey('mushaf-landscape-list')));
    expect(list.scrollCacheExtent!.value, 0);
    final images = tester.widgetList<Image>(find.byType(Image));
    for (final image in images) {
      final provider = image.image as ResizeImage;
      expect(provider.width, 3778);
    }
  });
}
