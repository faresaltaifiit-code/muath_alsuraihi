import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:muath_alsuraihi/features/mushaf/data/mushaf_marker_geometry.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_marker_preview.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MushafMarkerGeometry geometry;

  setUpAll(() async {
    geometry = await MushafMarkerGeometry.load();
  });

  const frameKey = ValueKey('preview-frame');

  const size = Size(390, 600);

  Widget frame({
    required Future<MushafMarkerGeometry> future,
    required int page,
    required int? surah,
    required int? verse,
    Rect? readingBounds,
    VoidCallback? onTap,
    bool rendererReady = true,
    ValueChanged<MushafMarker>? onMarkerTap,
  }) {
    return MaterialApp(
      home: Center(
        child: SizedBox(
          key: frameKey,
          width: size.width,
          height: size.height,
          child: MushafMarkerPreview(
            page: page,
            geometry: future,
            surah: surah,
            verse: verse,
            rendererReady: rendererReady,
            onMarkerTap: onMarkerTap,
            readingBounds: readingBounds,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: const ColoredBox(
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }

  void expectPosition(
    WidgetTester tester,
    int page,
    int surah,
    int verse, {
    Rect? readingBounds,
  }) {
    final p = geometry.pages[page]!;
    final marker = p.find(surah, verse)!;

    final expected = p.project(
      marker,
      size,
      readingBounds: readingBounds,
    )!;

    final actual = tester.getRect(
      find.byKey(MushafMarkerPreview.outlineKey),
    );

    final origin = tester.getTopLeft(
      find.byKey(frameKey),
    );

    final local = actual.shift(-origin);

    expect(local.left, closeTo(expected.left, 0.01));
    expect(local.top, closeTo(expected.top, 0.01));
    expect(local.width, closeTo(expected.width, 0.01));
    expect(local.height, closeTo(expected.height, 0.01));
  }

  testWidgets('search marker uses full-page projection', (tester) async {
    final future = Future.value(geometry);

    await tester.pumpWidget(frame(
      future: future,
      page: 42,
      surah: 2,
      verse: 255,
    ));

    await tester.pumpAndSettle();

    expectPosition(tester, 42, 2, 255);
  });

  testWidgets('only a ready rendered marker can be selected', (tester) async {
    final future = Future.value(geometry);
    MushafMarker? selected;
    var backgroundTaps = 0;
    Future<void> render(bool ready) async {
      await tester.pumpWidget(frame(
        future: future, page: 86, surah: 4, verse: 45,
        rendererReady: ready, onMarkerTap: (marker) => selected = marker,
        onTap: () => backgroundTaps++,
      ));
      await tester.pumpAndSettle();
    }

    final page = geometry.pages[86]!;
    final position = page.project(page.find(4, 45)!, size)!.center;
    await render(false);
    await tester.tapAt(tester.getTopLeft(find.byKey(frameKey)) + position);
    expect(selected, isNull);
    expect(backgroundTaps, 1);

    await render(true);
    await tester.tapAt(tester.getTopLeft(find.byKey(frameKey)) + position);
    expect((selected?.surah, selected?.verse), (4, 45));
    expect(backgroundTaps, 1);
  });

  testWidgets('outline remains hidden until renderer readiness and hides again',
      (tester) async {
    final future = Future.value(geometry);
    Future<void> render(bool ready) async {
      await tester.pumpWidget(frame(
        future: future, page: 42, surah: 2, verse: 255,
        rendererReady: ready,
      ));
      await tester.pumpAndSettle();
    }
    await render(false);
    expect(find.byKey(MushafMarkerPreview.outlineKey), findsNothing);
    await render(true);
    expectPosition(tester, 42, 2, 255);
    await render(false);
    expect(find.byKey(MushafMarkerPreview.outlineKey), findsNothing);
  });

  testWidgets('marker follows composed reading mode', (tester) async {
    final future = Future.value(geometry);
    final bounds = geometry.pages[42]!.art;

    await tester.pumpWidget(frame(
      future: future,
      page: 42,
      surah: 2,
      verse: 255,
      readingBounds: bounds,
    ));

    await tester.pumpAndSettle();

    expectPosition(
      tester,
      42,
      2,
      255,
      readingBounds: bounds,
    );
  });

  testWidgets('outline never consumes taps and clears on selection change',
      (tester) async {
    final future = Future.value(geometry);
    var taps = 0;

    await tester.pumpWidget(frame(
      future: future,
      page: 86,
      surah: 4,
      verse: 45,
      onTap: () => taps++,
    ));

    await tester.pumpAndSettle();

    expectPosition(tester, 86, 4, 45);

    await tester.tapAt(tester.getCenter(
      find.byKey(MushafMarkerPreview.outlineKey),
    ));

    expect(taps, 1);

    await tester.pumpWidget(frame(
      future: future,
      page: 86,
      surah: 4,
      verse: 46,
    ));

    await tester.pumpAndSettle();

    expectPosition(tester, 86, 4, 46);

    await tester.pumpWidget(frame(
      future: future,
      page: 86,
      surah: 2,
      verse: 255,
    ));

    await tester.pumpAndSettle();

    expect(
      find.byKey(MushafMarkerPreview.outlineKey),
      findsNothing,
    );
  });
}
