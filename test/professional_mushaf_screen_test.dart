import 'dart:async';
import 'dart:math' as math;
import 'package:mushaf_vector_view/live_pages.dart';
import 'package:mushaf_vector_view/mushaf_vector_view.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_safe_fit_bounds.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_content_bounds.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('listen requests the surah shown without opening a player or changing pages', (tester) async {
    final requests = <int>[];
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl,
      child: ProfessionalMushafScreen(
        pageBuilder: (_, page) => Center(child: Text('mock page $page')),
        onListen: (surah) async { requests.add(surah); return null; },
      ))));
    await tester.pumpAndSettle();
    expect(find.byTooltip('فواصل المصحف'), findsOneWidget);
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('استمع للسورة'));
    await tester.pumpAndSettle();
    expect(requests, [1]);
    await tester.dragFrom(const Offset(60, 400), const Offset(280, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('استمع للسورة'));
    await tester.pumpAndSettle();
    expect(requests, [1, 2]);
    expect(find.text('mock page 2'), findsOneWidget);
  });

  Future<void> mount(WidgetTester tester, {Brightness brightness = Brightness.light}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: ProfessionalMushafScreen(
          pageBuilder: (context, page) => SizedBox.expand(
            key: ValueKey('reading-page-$page'),
            child: Center(child: Text('mock page $page')),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
  }

  testWidgets('four pages and RTL gestures in portrait', (tester) async {
    await mount(tester);
    expect(tester.widget<PageView>(find.byType(PageView)).childrenDelegate.estimatedChildCount, 4);
    expect(find.text('mock page 1'), findsOneWidget);
    await tester.dragFrom(const Offset(60, 400), const Offset(280, 0));
    await tester.pumpAndSettle();
    expect(find.text('mock page 2'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('reading-page-2'))).width, closeTo(390, 1));
    expect(find.text('البقرة · صفحة 2'), findsOneWidget);
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('صفحة 2'), findsOneWidget);
  });

  testWidgets('rotation preserves page and enables continuous vertical reading', (tester) async {
    await mount(tester);
    await tester.dragFrom(const Offset(60, 400), const Offset(280, 0));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(find.byType(PageView), findsNothing);
    final list = tester.widget<ListView>(find.byKey(const ValueKey('qcf4-landscape')));
    expect(list.childrenDelegate.estimatedChildCount, 4);
    expect(find.text('mock page 2'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('reading-page-2'))).width, closeTo(844, 1));
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('mock page 2'), findsOneWidget);
  });

  testWidgets('right swipe advances from page 3 to 4 and left swipe returns', (tester) async {
    await mount(tester);
    for (var i = 0; i < 3; i++) {
      await tester.dragFrom(const Offset(60, 400), const Offset(280, 0));
      await tester.pumpAndSettle();
    }
    expect(find.text('mock page 4'), findsOneWidget);
    await tester.dragFrom(const Offset(330, 400), const Offset(-280, 0));
    await tester.pumpAndSettle();
    expect(find.text('mock page 3'), findsOneWidget);
  });

  testWidgets('visited portrait pages stay mounted when paging away', (tester) async {
    final created = <int, int>{};
    final disposed = <int, int>{};
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: ProfessionalMushafScreen(
          pageBuilder: (_, page) => _PageProbe(
            key: ValueKey(page),
            page: page,
            created: created,
            disposed: disposed,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.dragFrom(const Offset(60, 400), const Offset(280, 0));
      await tester.pumpAndSettle();
    }
    expect(created[1], 1);
    expect(disposed[1], isNull);
    for (var i = 0; i < 3; i++) {
      await tester.dragFrom(const Offset(330, 400), const Offset(-280, 0));
      await tester.pumpAndSettle();
    }
    expect(created[1], 1);
    expect(disposed[1], isNull);
  });

  testWidgets('double tap toggles text fit without locking paging', (tester) async {
    await mount(tester);
    final prefs = await SharedPreferences.getInstance();

    Future<void> doubleTap() async {
      await tester.tapAt(const Offset(195, 400));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(const Offset(195, 400));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
    }

    await doubleTap();

    final viewer = tester.widget<InteractiveViewer>(
        find.byType(InteractiveViewer).first);

    expect(prefs.getBool('mushaf_reading_fit_text_v224'), isTrue);
    expect(viewer.transformationController!.value, Matrix4.identity());
    expect(tester.widget<PageView>(find.byType(PageView)).physics,
        isNot(isA<NeverScrollableScrollPhysics>()));
    expect(find.byTooltip('\u0627\u0644\u0639\u0644\u0627\u0645\u0629 \u0627\u0644\u0645\u0631\u062c\u0639\u064a\u0629'), findsNothing);

    await doubleTap();

    expect(prefs.getBool('mushaf_reading_fit_text_v224'), isFalse);
    expect(viewer.transformationController!.value, Matrix4.identity());
    expect(find.text('mock page 1'), findsOneWidget);
  });

  testWidgets('portrait reading area fits below visible tools and expands when hidden', (tester) async {
    await mount(tester);
    final before = tester.getTopLeft(find.byType(InteractiveViewer).first);
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byTooltip('فواصل المصحف'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(InteractiveViewer).first).dy, greaterThan(before.dy));
    expect(tester.getTopLeft(find.byKey(const ValueKey('reading-page-1'))).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.byTooltip('إعادة الحجم')).dy));
    await tester.tapAt(const Offset(195, 500));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(InteractiveViewer).first), before);
  });

  testWidgets('full-page is default; text-fit persists without implicit zoom', (tester) async {
    await mount(tester);
    final viewer = tester.widget<InteractiveViewer>(find.byType(InteractiveViewer).first);
    expect(viewer.transformationController!.value, Matrix4.identity());
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('ملاءمة النص'), findsOneWidget);
    await tester.tap(find.text('ملاءمة النص'));
    await tester.pumpAndSettle();
    expect(find.text('صفحة كاملة'), findsOneWidget);
    expect(find.text('100٪'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getBool('mushaf_reading_fit_text_v224'), isTrue);
    await tester.tapAt(const Offset(195, 500));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('صفحة كاملة'), findsNothing);
    expect(viewer.transformationController!.value, Matrix4.identity());
    await tester.dragFrom(const Offset(60, 400), const Offset(280, 0));
    await tester.pumpAndSettle();
    expect(find.text('mock page 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await mount(tester);
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('صفحة كاملة'), findsOneWidget);
  });

  testWidgets('text-fit waits for its drawing, then the whole page changes at once', (tester) async {
    await mount(tester);
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final page = find.byType(InteractiveViewer).first;
    final before = tester.getSize(page);
    final asked = <(List<double>?, Size)>[];
    var drawn = Completer<void>();
    Future<void> prepare(List<double>? bounds, Size size) {
      asked.add((bounds, size));
      return drawn.future;
    }
    addLivePage('assets/mushaf-vector/001.aiz', prepare);
    addTearDown(() => removeLivePage('assets/mushaf-vector/001.aiz', prepare));

    await tester.tap(find.text('ملاءمة النص'));
    await tester.tap(find.text('ملاءمة النص'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(asked, hasLength(1));
    expect(tester.getSize(page), before);
    expect(find.text('ملاءمة النص'), findsOneWidget);
    drawn.complete();
    await tester.pumpAndSettle();
    expect(find.text('صفحة كاملة'), findsOneWidget);
    // It was drawn at exactly the size it now has.
    expect(asked.single.$1, isNotNull);
    expect(tester.getSize(page), asked.single.$2);

    // A drawing that never ends does not block the button.
    drawn = Completer<void>();
    await tester.tap(find.text('صفحة كاملة'));
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();
    expect(find.text('ملاءمة النص'), findsOneWidget);
    expect(asked.last.$1, isNull);
    expect(tester.getSize(page), before);
  });

  testWidgets('zoom controls update scale and persist the preferred size', (tester) async {
    await mount(tester);
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('تكبير'));
    await tester.pumpAndSettle();
    final savedZoom = (await SharedPreferences.getInstance()).getDouble('mushaf_preferred_zoom')!;
    expect(savedZoom, greaterThan(1));
    expect(find.text('${(savedZoom * 100).round()}٪'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await mount(tester);
    final restored = tester.widget<InteractiveViewer>(find.byType(InteractiveViewer).first);
    expect(restored.transformationController!.value.getMaxScaleOnAxis(), closeTo(savedZoom, .01));
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('تصغير'));
    await tester.pumpAndSettle();
    expect(find.text('100٪'), findsOneWidget);
    await tester.tap(find.byTooltip('تكبير'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('إعادة الحجم'));
    await tester.pumpAndSettle();
    expect(find.text('100٪'), findsOneWidget);
  });

  testWidgets('zoom buttons center content and reset to identity', (tester) async {
    await mount(tester);
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final finder = find.byType(InteractiveViewer).first;
    final viewer = tester.widget<InteractiveViewer>(finder);
    final controller = viewer.transformationController!;
    final size = tester.getSize(finder);
    final center = Offset(size.width / 2, size.height / 2);
    final before = controller.toScene(center);
    await tester.tap(find.byTooltip('تكبير'));
    await tester.pumpAndSettle();
    final after = controller.toScene(center);
    expect(after.dx, closeTo(before.dx, 0.01));
    final geometry = MushafPageGeometry(1, size);
    final contentCenter = geometry.renderedContent.center.dy;
    final transformedCenter = contentCenter * controller.value.getMaxScaleOnAxis() + controller.value.getTranslation().y;
    expect((transformedCenter - center.dy).abs(), lessThan((contentCenter - center.dy).abs()));
    await tester.tap(find.byTooltip('إعادة الحجم'));
    await tester.pumpAndSettle();
    expect(controller.value, Matrix4.identity());
  });

  testWidgets('pinch snaps to text fit and manual pan remains bounded', (tester) async {
    await mount(tester);
    final viewerFinder = find.byType(InteractiveViewer).first;
    final controller = tester.widget<InteractiveViewer>(viewerFinder).transformationController!;
    final left = await tester.startGesture(const Offset(140, 400), pointer: 1);
    final right = await tester.startGesture(const Offset(250, 400), pointer: 2);
    await left.moveTo(const Offset(80, 400));
    await right.moveTo(const Offset(310, 400));
    await tester.pump();
    expect(controller.value.getMaxScaleOnAxis(),
        inInclusiveRange(1.01, 1.251));

    await left.up();
    await right.up();
    await tester.pumpAndSettle();

    expect(controller.value, Matrix4.identity());
    expect((await SharedPreferences.getInstance())
        .getBool('mushaf_reading_fit_text_v224'), isTrue);

    controller.value = Matrix4.diagonal3Values(1.25, 1.25, 1);
    await tester.pumpAndSettle();

    await tester.dragFrom(const Offset(195, 400), const Offset(-150, -150));
    await tester.pumpAndSettle();
    final scale = controller.value.getMaxScaleOnAxis();
    final translation = controller.value.getTranslation();
    final size = tester.getSize(viewerFinder);
    expect(translation.x, inInclusiveRange(size.width * (1 - scale) - 1, 1));
    expect(translation.y, inInclusiveRange(size.height * (1 - scale) - 1, 1));
  });

  testWidgets('portrait pan reaches page edges at 300 percent', (tester) async {
    await mount(tester);
    final finder = find.byType(InteractiveViewer).first;
    final controller = tester.widget<InteractiveViewer>(finder).transformationController!;
    controller.value = Matrix4.diagonal3Values(3, 3, 1);
    await tester.pumpAndSettle();
    final size = tester.getSize(finder);
    final geometry = MushafPageGeometry(1, size);
    await tester.dragFrom(const Offset(195, 400), const Offset(-1600, -3000));
    await tester.pumpAndSettle();
    final lower = controller.value.getTranslation();
    expect(geometry.renderedArt.right * 3 + lower.x, lessThanOrEqualTo(size.width + 1));
    expect(geometry.renderedArt.bottom * 3 + lower.y, lessThanOrEqualTo(size.height + 1));
    await tester.dragFrom(const Offset(195, 400), const Offset(1600, 3000));
    await tester.pumpAndSettle();
    final upper = controller.value.getTranslation();
    expect(geometry.renderedArt.left * 3 + upper.x, greaterThanOrEqualTo(-1));
    expect(geometry.renderedArt.top * 3 + upper.y, greaterThanOrEqualTo(-1));
  });

  for (var page = 1; page <= 4; page++) {
    testWidgets('page $page uses verified safe fit bounds without clipping',
        (tester) async {
      SharedPreferences.setMockInitialValues({'qcf4_last_page': page});

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: ProfessionalMushafScreen(),
        ),
      ));

      await tester.pumpAndSettle();

      final vector = find.byWidgetPredicate(
        (widget) => widget is MushafVectorView &&
            widget.asset.endsWith(
                '${page.toString().padLeft(3, '0')}.aiz'),
      );

      expect(vector, findsOneWidget);
      expect(tester.widget<MushafVectorView>(vector).readingBounds, isNull);

      await tester.tapAt(const Offset(195, 400));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(195, 400));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(const Offset(195, 400));
      await tester.pumpAndSettle();

      final source = mushafSafeFitBounds[page]!;

      expect(
        tester.widget<MushafVectorView>(vector).readingBounds,
        source,
      );

      final viewerFinder = find.ancestor(
        of: vector,
        matching: find.byType(InteractiveViewer),
      );

      final viewer = tester.widget<InteractiveViewer>(viewerFinder);
      final size = tester.getSize(viewerFinder);
      final geometry = MushafPageGeometry(page, size, source: source);
      final content = geometry.renderedContent;

      expect(viewer.transformationController!.value, Matrix4.identity());
      expect(content.left, greaterThanOrEqualTo(-0.1));
      expect(content.top, greaterThanOrEqualTo(-0.1));
      expect(content.right, lessThanOrEqualTo(size.width + 0.1));
      expect(content.bottom, lessThanOrEqualTo(size.height + 0.1));
      expect(math.max(
        content.width / size.width,
        content.height / size.height,
      ), closeTo(1, 0.001));
    });
  }

  testWidgets('landscape taps toggle controls over a non-hit-testable page and preserve scrolling', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: ProfessionalMushafScreen(
          pageBuilder: (_, page) => IgnorePointer(
            child: SizedBox.expand(
              key: ValueKey('landscape-page-$page'),
              child: Center(child: Text('page $page')),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final page = find.byKey(const ValueKey('landscape-page-1'));
    await tester.tapAt(const Offset(422, 200));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final before = tester.getTopLeft(page);
    await tester.tapAt(const Offset(422, 200));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byTooltip('فواصل المصحف'), findsOneWidget);
    expect(tester.getTopLeft(page).dy, greaterThan(before.dy));
    expect(tester.getTopLeft(page).dy, greaterThanOrEqualTo(tester.getBottomLeft(find.byTooltip('إعادة الحجم')).dy));
    await tester.tapAt(const Offset(422, 200));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byTooltip('فواصل المصحف'), findsNothing);
    expect(tester.getTopLeft(page), before);
    await tester.dragFrom(const Offset(422, 300), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(page).dy, lessThan(before.dy));
  });

  testWidgets('landscape zoom grows the page and keeps vertical scrolling', (tester) async {
    await mount(tester);
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(422, 250));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('تكبير'));
    await tester.pumpAndSettle();
    expect(find.text('125٪'), findsOneWidget);
    final page = find.byKey(const ValueKey('reading-page-1'));
    expect(tester.getSize(page).width, closeTo(844 * 1.25, 1));
    final list = tester.widget<ListView>(find.byKey(const ValueKey('qcf4-landscape')));
    final priorOffset = list.controller!.offset;
    await tester.dragFrom(const Offset(422, 280), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(list.controller!.offset, greaterThan(priorOffset));
    await tester.tap(find.byTooltip('إعادة الحجم'));
    await tester.pumpAndSettle();
    expect(find.text('100٪'), findsOneWidget);
    expect(tester.getSize(page).width, closeTo(844, 1));
  });

  testWidgets('landscape taps work after rotation with controls shown or hidden', (tester) async {
    await mount(tester);
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byTooltip('فواصل المصحف'), findsOneWidget);
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(422, 200));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byTooltip('فواصل المصحف'), findsNothing);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(422, 200));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byTooltip('فواصل المصحف'), findsOneWidget);
  });

  testWidgets('bookmark and last page persist across reopen', (tester) async {
    await mount(tester);
    await tester.dragFrom(const Offset(60, 400), const Offset(280, 0));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('فواصل المصحف'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mushaf-mark-place-reading')));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('qcf4_bookmark_page'), 2);
    expect(prefs.getInt('qcf4_last_page'), 2);
    expect(find.byTooltip('فواصل المصحف'), findsOneWidget);
    await tester.dragFrom(const Offset(60, 400), const Offset(280, 0));
    await tester.pumpAndSettle();
    expect(find.text('mock page 3'), findsOneWidget);
    await tester.tap(find.byTooltip('فواصل المصحف'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('mushaf-mark-reading')), matching: find.byIcon(Icons.bookmark)));
    await tester.pumpAndSettle();
    expect(find.text('mock page 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await mount(tester);
    expect(find.text('mock page 2'), findsOneWidget);
  });

  testWidgets('appearance remains independent of application theme and persists', (tester) async {
    await mount(tester, brightness: Brightness.light);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        const Color(0xfff2ede1));
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final before = tester.getTopLeft(find.text('mock page 1'));
    await tester.tap(find.byTooltip('مظهر المصحف'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الليلي'));
    await tester.pumpAndSettle();
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        const Color(0xff0d211a));
    expect(tester.getTopLeft(find.text('mock page 1')), before);
    expect((await SharedPreferences.getInstance()).getString('mushaf_appearance'), 'emerald');
    await mount(tester, brightness: Brightness.light);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        const Color(0xff0d211a));
    await mount(tester, brightness: Brightness.dark);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        const Color(0xff0d211a));
    await tester.pumpWidget(const SizedBox());
    await mount(tester, brightness: Brightness.light);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        const Color(0xff0d211a));
    await tester.pumpWidget(const SizedBox());
    await mount(tester, brightness: Brightness.dark);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        const Color(0xff0d211a));
  });

  testWidgets('appearance picker applies all three approved palettes', (tester) async {
    await mount(tester);
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    for (final entry in <String, Color>{
      'الليلي': const Color(0xff0d211a),
      'النهاري': const Color(0xffe5d3af),
      'المصحف الأصلي': const Color(0xfff2ede1),
    }.entries) {
      await tester.tap(find.byTooltip('مظهر المصحف'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(entry.key));
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, entry.value);
    }
  });

  testWidgets('landscape reading position is restored after reopening', (tester) async {
    await mount(tester);
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(422, 280), const Offset(0, -320));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    final before = tester.widget<ListView>(find.byKey(const ValueKey('qcf4-landscape'))).controller!.offset;
    await tester.pumpWidget(const SizedBox());
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl,
      child: ProfessionalMushafScreen(pageBuilder: (_, page) => Center(child: Text('mock page $page'))))));
    await tester.pumpAndSettle();
    final after = tester.widget<ListView>(find.byKey(const ValueKey('qcf4-landscape'))).controller!.offset;
    expect(after, closeTo(before, 1));
  });

  testWidgets('verse bookmark is separate from automatic page and index is restricted', (tester) async {
    await mount(tester);
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('فواصل المصحف'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اختر آية'));
    await tester.pumpAndSettle();
    expect(find.text('الآية 7'), findsOneWidget);
    expect(find.text('الآية 8'), findsNothing);
    await tester.tap(find.text('الآية 7'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mushaf-mark-place-reading')));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(60, 400), const Offset(280, 0));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('qcf4_bookmark_page'), 1);
    expect(prefs.getInt('qcf4_bookmark_verse'), 7);
    await tester.tap(find.byTooltip('البحث والفهرس'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '٥');
    await tester.pumpAndSettle();
    expect(find.text('صفحة 5'), findsNothing);
    await tester.enterText(find.byType(TextField), '٤');
    await tester.pumpAndSettle();
    await tester.tap(find.text('صفحة 4').first);
    await tester.pumpAndSettle();
    expect(find.text('mock page 4'), findsOneWidget);
  });

  testWidgets('deleting a bookmark persists without deleting reading position', (tester) async {
    await mount(tester);
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('فواصل المصحف'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mushaf-mark-place-reading')));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(60, 400), const Offset(280, 0));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byTooltip('فواصل المصحف'));
    await tester.pumpAndSettle();
    expect(find.text('الفاتحة · صفحة 1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('mushaf-mark-more-reading')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف الفاصل'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('qcf4_bookmark_page'), isNull);
    expect(prefs.getInt('qcf4_last_page'), 2);
    await tester.pumpWidget(const SizedBox());
    await mount(tester);
    expect(find.text('mock page 2'), findsOneWidget);
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('فواصل المصحف'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mushaf-mark-more-reading')), findsNothing);
  });

  testWidgets('late restoration does not replace a page selected by the reader', (tester) async {
    final delayed = Completer<SharedPreferences>();
    final prefs = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: ProfessionalMushafScreen(
          preferencesLoader: () => delayed.future,
          pageBuilder: (context, page) => Center(child: Text('mock page $page')),
        ),
      ),
    ));
    await tester.pump();
    await tester.dragFrom(const Offset(60, 400), const Offset(280, 0));
    await tester.pumpAndSettle();
    expect(find.text('mock page 2'), findsOneWidget);
    await prefs.setInt('qcf4_last_page', 4);
    delayed.complete(prefs);
    await tester.pumpAndSettle();
    expect(find.text('mock page 2'), findsOneWidget);
  });
}

class _PageProbe extends StatefulWidget {
  const _PageProbe({super.key, required this.page, required this.created, required this.disposed});
  final int page;
  final Map<int, int> created;
  final Map<int, int> disposed;

  @override
  State<_PageProbe> createState() => _PageProbeState();
}

class _PageProbeState extends State<_PageProbe> {
  @override
  void initState() {
    super.initState();
    widget.created.update(widget.page, (count) => count + 1, ifAbsent: () => 1);
  }

  @override
  void dispose() {
    widget.disposed.update(widget.page, (count) => count + 1, ifAbsent: () => 1);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(child: Text('probe ${widget.page}'));
}

