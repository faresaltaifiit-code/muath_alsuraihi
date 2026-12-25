import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_review_overlay.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_marker_geometry.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_remote_manifest.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_review_marks.dart';

void main() {
  for (final size in [const Size(320, 700), const Size(844, 390)]) {
    testWidgets('pen controls appear and close without layout errors at $size', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(home: ProfessionalMushafScreen(
        pageBuilder: (context, page) => const ColoredBox(color: Colors.white))));
      await tester.pumpAndSettle();
      if (!const bool.fromEnvironment('MUSHAF_REVIEW_MARKS')) {
        expect(find.byTooltip('قلم التظليل'), findsNothing);
        return;
      }
      final page = size.width > size.height ? find.byType(ListView) : find.byType(PageView);
      final before = tester.getTopLeft(page);
      await tester.tap(find.byTooltip('قلم التظليل'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(page).dy, greaterThanOrEqualTo(tester.getRect(find.text('تم')).bottom),
          reason: 'the pen reaches the first line');
      expect(find.text('ممحاة'), findsOneWidget);
      expect(find.text('تراجع'), findsOneWidget);
      expect(find.text('تم'), findsOneWidget);
      expect(find.byTooltip('أصفر ذهبي'), findsOneWidget);
      expect(find.byTooltip('أخضر'), findsOneWidget);
      expect(find.byTooltip('وردي'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('تم'));
      await tester.pumpAndSettle();
      expect(find.text('ممحاة'), findsNothing);
      expect(tester.getTopLeft(page), before);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('pen saves, erases and undoes a word without deleting older marks', (tester) async {
    if (!const bool.fromEnvironment('MUSHAF_REVIEW_MARKS')) return;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = MushafReviewMarkStore(prefs);
    await store.save(const MushafReviewMark(page: 1, surah: 1, verse: 1, word: 2, color: MushafReviewColor.red));
    final hash = mushafRemotePages[1]!.$4;
    final marker = MushafMarker(1, 1, const Rect.fromLTRB(10, 10, 20, 20));
    final page = MushafMarkerPage(page: 1, sha256: hash, media: const Rect.fromLTRB(0, 0, 100, 100),
      art: const Rect.fromLTRB(0, 0, 100, 100), markers: [marker]);
    final word = MushafReviewWordGeometry(surah: 1, verse: 1, word: 1,
      path: Path()..addRect(const Rect.fromLTRB(40, 40, 60, 60)), verified: true);
    final geometry = MushafReviewPageGeometry(page: 1, sourceHash: hash, words: [word]);
    await tester.pumpWidget(MaterialApp(home: ProfessionalMushafScreen(
      pageBuilder: (context, page) => const ColoredBox(color: Colors.white),
      reviewMarkerForPage: (_) => page, reviewGeometryLoader: (_) async => geometry)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('قلم التظليل'));
    await tester.pumpAndSettle();
    final overlay = find.byWidgetPredicate((widget) => widget is MushafReviewOverlay && widget.page == 1);
    expect(tester.widget<MushafReviewOverlay>(overlay).penEnabled, isTrue);
    expect(tester.widget<MushafReviewOverlay>(overlay).geometry, isNotNull);
    expect(tester.widget<MushafReviewOverlay>(overlay).markerPage, isNotNull);
    final center = reviewWordCenter(page, word, tester.getSize(overlay), null)!;
    await tester.tapAt(tester.getTopLeft(overlay) + center);
    await tester.pumpAndSettle();
    expect(store.read().map((m) => m.id), containsAll(['1:1:1', '1:1:2']));
    await tester.tap(find.byTooltip('وردي'));
    await tester.pumpAndSettle();
    expect(prefs.getString('mushaf_review_pen_color_v1'), 'pink');
    await tester.tapAt(tester.getTopLeft(overlay) + center);
    await tester.pumpAndSettle();
    expect(store.read().firstWhere((m) => m.id == '1:1:1').color, MushafReviewColor.pink);
    await tester.tap(find.text('ممحاة'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getTopLeft(overlay) + center);
    await tester.pumpAndSettle();
    expect(store.read().map((m) => m.id), isNot(contains('1:1:1')));
    await tester.tap(find.text('تراجع'));
    await tester.pumpAndSettle();
    expect(store.read().map((m) => m.id), containsAll(['1:1:1', '1:1:2']));
    expect(store.read().firstWhere((m) => m.id == '1:1:1').color, MushafReviewColor.pink);
    expect(store.read().firstWhere((m) => m.id == '1:1:2').color, MushafReviewColor.red);
  });

  testWidgets('two-finger zoom remains available with the pen enabled', (tester) async {
    if (!const bool.fromEnvironment('MUSHAF_REVIEW_MARKS')) return;
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(844, 390);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: ProfessionalMushafScreen(
      pageBuilder: (context, page) => ColoredBox(key: ValueKey('pen-test-page-$page'), color: Colors.white))));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('قلم التظليل'));
    await tester.pumpAndSettle();
    final before = tester.getSize(find.byKey(const ValueKey('pen-test-page-1'))).width;
    final center = tester.getCenter(find.byKey(const ValueKey('qcf4-landscape')));
    final first = await tester.startGesture(center - const Offset(40, 0), pointer: 11);
    final second = await tester.startGesture(center + const Offset(40, 0), pointer: 12);
    await first.moveTo(center - const Offset(90, 0));
    await second.moveTo(center + const Offset(90, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const ValueKey('pen-test-page-1'))).width, greaterThan(before));
    await first.up(); await second.up();
    await tester.pumpAndSettle();
  });
}
