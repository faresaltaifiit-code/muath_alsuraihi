import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:mushaf_vector_view/mushaf_vector_view.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_review_marks.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_safe_fit_bounds.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';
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

  testWidgets('portrait reading area fits below visible tools and expands when hidden', (tester) async {
    await mount(tester);
    final before = tester.getTopLeft(find.byKey(const ValueKey('reading-page-1')));
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byTooltip('فواصل المصحف'), findsOneWidget);
    expect(tester.getTopLeft(find.byKey(const ValueKey('reading-page-1'))).dy, greaterThan(before.dy));
    expect(tester.getTopLeft(find.byKey(const ValueKey('reading-page-1'))).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.byTooltip('استمع للسورة')).dy));
    await tester.tapAt(const Offset(195, 500));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(const ValueKey('reading-page-1'))), before);
  });

  testWidgets('the text always fills the screen: no zoom, no other size', (tester) async {
    SharedPreferences.setMockInitialValues({
      'mushaf_preferred_zoom': 2.5, 'mushaf_reading_fit_text_v224': false, 'qcf4_last_page': 2});
    await mount(tester);
    await tester.tapAt(const Offset(195, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
    for (final gone in ['ملاءمة النص', 'صفحة كاملة', '100٪']) {
      expect(find.text(gone), findsNothing);
    }
    for (final label in ['استمع']) {
      expect(find.text(label), findsWidgets);
    }
    final page = find.byKey(const ValueKey('reading-page-2'));
    final before = tester.getSize(page);
    final left = await tester.startGesture(const Offset(140, 500), pointer: 1);
    final right = await tester.startGesture(const Offset(250, 500), pointer: 2);
    await left.moveTo(const Offset(60, 500));
    await right.moveTo(const Offset(330, 500));
    await left.up();
    await right.up();
    await tester.pumpAndSettle();
    expect(tester.getSize(page), before);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('mushaf_preferred_zoom'), isFalse);
    expect(prefs.containsKey('mushaf_reading_fit_text_v224'), isFalse);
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

      final source = mushafSafeFitBounds[page]!;

      expect(
        tester.widget<MushafVectorView>(vector).readingBounds,
        source,
      );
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
    expect(tester.getTopLeft(page).dy, greaterThanOrEqualTo(tester.getBottomLeft(find.byTooltip('استمع للسورة')).dy));
    await tester.tapAt(const Offset(422, 200));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byTooltip('فواصل المصحف'), findsNothing);
    expect(tester.getTopLeft(page), before);
    await tester.dragFrom(const Offset(422, 300), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(page).dy, lessThan(before.dy));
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
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pumpAndSettle();
    final last = find.byKey(const ValueKey('mushaf-ayah-1-7'));
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    expect(find.descendant(of: last, matching: find.textContaining(File('assets/data/quran-uthmani.txt')
        .readAsLinesSync().firstWhere((line) => line.startsWith('1|7|')).substring(4))), findsOneWidget);
    expect(find.byKey(const ValueKey('mushaf-ayah-1-8')), findsNothing);
    await tester.tap(last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mushaf-mark-place-reading')));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(60, 400), const Offset(280, 0));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('qcf4_bookmark_page'), 1);
    expect(prefs.getInt('qcf4_bookmark_verse'), 7);
    // Words shaded with the pen stay on their pages: the index opens at the surahs.
    await prefs.setString('mushaf_review_marks_v1',
        jsonEncode([for (var word = 1; word < 4; word++)
          MushafReviewMark(page: 1, surah: 1, verse: 2, word: word, color: MushafReviewColor.red).toJson()]));
    await tester.tap(find.byTooltip('البحث والفهرس'));
    await tester.pumpAndSettle();
    expect(find.textContaining('علامات المراجعة'), findsNothing);
    expect(find.textContaining('الفاتحة'), findsWidgets);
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
    await tester.tap(find.byKey(const ValueKey('mushaf-mark-edit-reading')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إزالة الفاصل من موضعه'));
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
    expect(find.text('لم يوضع بعد'), findsNWidgets(4));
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

