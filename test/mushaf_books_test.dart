import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/more/presentation/quran_sources_screen.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_appearance.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_books.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_marker_geometry.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_safe_fit_bounds.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_tajweed.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_ayah_bar.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_meaning_overlay.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_review_overlay.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_tafsir_sheet.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_trial_index_sheet.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final books = MushafBooks.decode([
    for (final name in ['tafsir', 'word-meanings'])
      File('assets/data/$name.json.gz').readAsBytesSync(),
  ]);
  late MushafMarkerGeometry markers;
  setUpAll(() async => markers = await MushafMarkerGeometry.load());

  test('every ayah has its explanation, and nothing outside the Quran has', () {
    var count = 0;
    for (final page in fullMushafCatalog.pages) {
      for (final range in page.ranges) {
        for (var ayah = range.firstVerse; ayah <= range.lastVerse; ayah++, count++) {
          expect(books.tafsir(range.surah, ayah)?.trim(), isNotEmpty, reason: '${range.surah}:$ayah');
        }
      }
    }
    expect(count, 6236);
    for (final (surah, ayah) in [(0, 1), (115, 1), (1, 0), (1, 8), (114, 7)]) {
      expect(books.tafsir(surah, ayah), isNull);
    }
    expect(books.tafsir(112, 1), contains('الله'));
  });

  test('every unusual word stands on its own ayah and its own page', () {
    var count = 0;
    for (final MapEntry(key: page, value: words) in books.words.entries) {
      final marker = markers.pages[page]!;
      final ranges = fullMushafCatalog.page(page)!.ranges;
      for (final word in words) {
        count++;
        final where = '$page ${word.surah}:${word.ayah} ${word.word}';
        expect(word.word, isNotEmpty, reason: where);
        expect(word.meaning, isNotEmpty, reason: where);
        expect(ranges.any((r) => r.surah == word.surah && word.ayah >= r.firstVerse && word.ayah <= r.lastVerse),
            isTrue, reason: where);
        expect(word.boxes, isNotEmpty, reason: where);
        // Between the number of the ayah before it and its own.
        final end = marker.find(word.surah, word.ayah)!.pdfRect;
        final start = marker.find(word.surah, word.ayah - 1)?.pdfRect;
        for (final box in word.boxes) {
          expect(marker.media.contains(box.center), isTrue, reason: where);
          expect(box.width, inInclusiveRange(4, 310), reason: where);
          expect(box.height, inInclusiveRange(3, 40), reason: where);
          expect(box.center.dy, lessThan(marker.media.bottom - end.center.dy + 14), reason: where);
          if (start != null) {
            expect(box.center.dy, greaterThan(marker.media.bottom - start.center.dy - 14), reason: where);
          }
        }
      }
    }
    expect(count, 6109);
  });

  group('the Mushaf', () {
    const phone = Size(390, 844);
    Map<String, Object> saved = {};

    Future<void> open(WidgetTester tester, {Size size = phone, bool dark = false, bool ownMessenger = false}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'qcf4_last_page': 558,
        if (dark) MushafAppearancePreferences.key: MushafAppearance.emerald.name, ...saved});
      final screen = ProfessionalMushafScreen(
        catalog: fullMushafCatalog,
        booksLoader: () async => books,
        reviewMarkerForPage: (page) => markers.pages[page],
        reviewGeometryLoader: (_) async => null,
        pageBuilder: (_, page) => SizedBox.expand(key: ValueKey('page $page')),
        onListen: (_) async => null,
        onRecite: (_, _, _) {},
      );
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
        home: ownMessenger ? ScaffoldMessenger(child: screen) : screen,
      ));
      await tester.pumpAndSettle();
    }

    Rect place(WidgetTester tester, String word) {
      final page = tester.getRect(find.byKey(const ValueKey('page 558')));
      final at = markers.pages[558]!.placement(page.size, readingBounds: mushafSafeFitBounds[558])!;
      final box = books.words[558]!.firstWhere((item) => item.word.contains(word)).boxes.first;
      return (page.topLeft + at.origin + box.topLeft * at.scale & box.size * at.scale)
          .translate(0, at.shiftAt(box.center));
    }

    int shaded(WidgetTester tester) => tester
        .widget<MushafMeaningOverlay>(find.ancestor(
            of: find.byKey(const ValueKey('page 558')), matching: find.byType(MushafMeaningOverlay)))
        .words.length;
    final card = find.byKey(const ValueKey('mushaf-meaning-card'));
    final toggle = find.text('معاني الكلمات');

    setUp(() => saved = {});

    testWidgets('has no shades until the reader asks for them, and remembers', (tester) async {
      await open(tester);
      expect(shaded(tester), 0);
      await tester.tapAt(place(tester, 'عَدْلٍ').center);
      await tester.pumpAndSettle();
      expect(card, findsNothing);
      expect(toggle, findsNothing, reason: 'the tap reached the page, which hid its tools');
      await tester.tapAt(place(tester, 'عَدْلٍ').center);
      await tester.pumpAndSettle();

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(shaded(tester), books.words[558]!.length);
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getBool(mushafMeaningsKey), isTrue);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(shaded(tester), 0);
      expect(preferences.getBool(mushafMeaningsKey), isFalse);

      await tester.tap(find.text('التجويد'));
      await tester.pumpAndSettle();
      expect(preferences.getBool('mushaf_tajweed_colours'), isTrue);
    });

    for (final (size, dark) in [
      (phone, false), (phone, true), (const Size(320, 568), false), (const Size(844, 390), false),
      (const Size(667, 375), false),
    ]) {
      testWidgets('says what the colours of tajweed mean, $size dark: $dark', (tester) async {
        await open(tester, size: size, dark: dark);
        final colours = find.byKey(const ValueKey('mushaf-tajweed-card'));
        final button = find.text('التجويد');
        expect(colours, findsNothing);
        await tester.tap(button);
        await tester.pumpAndSettle();
        for (final rule in MushafTajweedRule.values) {
          expect(find.descendant(of: colours, matching: find.text(rule.label)), findsOneWidget);
        }
        expect((Offset.zero & size).contains(tester.getRect(colours).topLeft), isTrue);
        expect(tester.getRect(colours).overlaps(tester.getRect(button)), isFalse);

        // A tap on the page puts it away, and the tools stay.
        await tester.tapAt(Offset(size.width / 2, tester.getRect(colours).top - 12));
        await tester.pumpAndSettle();
        expect(colours, findsNothing);
        expect(button, findsOneWidget);

        // It comes back with the colours, and goes with them.
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(colours, findsNothing);
        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.tap(find.descendant(of: colours, matching: find.byTooltip('إغلاق')));
        await tester.pumpAndSettle();
        expect(colours, findsNothing);
        expect((await SharedPreferences.getInstance()).getBool(mushafTajweedKey), isTrue);
        expect(tester.takeException(), isNull);
      });
    }

    for (final (size, dark) in [
      (phone, false), (phone, true), (const Size(320, 568), false), (const Size(844, 390), false),
    ]) {
      testWidgets('tells the meaning of a word without covering it, $size dark: $dark', (tester) async {
        saved = {mushafMeaningsKey: true};
        await open(tester, size: size, dark: dark);
        final page = Offset.zero & size;
        for (final word in books.words[558]!) {
          final at = place(tester, word.word);
          if (!page.deflate(20).contains(at.bottomCenter) || at.top < 125) continue;
          await tester.tapAt(at.center);
          await tester.pumpAndSettle();
          expect(card, findsOneWidget, reason: word.text);
          expect(find.descendant(of: card, matching: find.text(word.meaning)), findsOneWidget);
          expect(tester.getRect(card).overlaps(at), isFalse, reason: word.text);
          await tester.tap(find.descendant(of: card, matching: find.byTooltip('إغلاق')));
          await tester.pumpAndSettle();
          expect(card, findsNothing);
          expect(toggle, findsNothing, reason: 'the tools would lie over the page');
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('puts the meaning away when the page is tapped or turned', (tester) async {
      saved = {mushafMeaningsKey: true};
      await open(tester);
      final word = place(tester, 'عَدْلٍ').center;
      await tester.tapAt(word);
      await tester.pumpAndSettle();
      expect(card, findsOneWidget);
      await tester.tapAt(Offset(195, tester.getRect(find.byKey(const ValueKey('page 558'))).top + 12));
      await tester.pumpAndSettle();
      expect(card, findsNothing);
      expect(toggle, findsNothing, reason: 'the tools would lie over the page');

      await tester.tapAt(word);
      await tester.pumpAndSettle();
      await tester.fling(find.byType(PageView), const Offset(300, 0), 1500);
      await tester.pumpAndSettle();
      expect(card, findsNothing);
      expect(find.textContaining('صفحة 559'), findsOneWidget);
    });

    testWidgets('puts the meaning away when the phone is turned back', (tester) async {
      saved = {mushafMeaningsKey: true};
      await open(tester);
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      await tester.tapAt(place(tester, 'أَحْصُوا').center);
      await tester.pumpAndSettle();
      expect(card, findsOneWidget);
      tester.view.physicalSize = phone;
      await tester.pumpAndSettle();
      expect(card, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('takes the menu of the ayah along when it is covered or left', (tester) async {
      for (final (leave, own) in [(false, false), (true, false), (false, true), (true, true)]) {
        await open(tester, ownMessenger: own);
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await tester.pumpAndSettle();
        final page = tester.getRect(find.byKey(const ValueKey('page 558')));
        final marker = markers.pages[558]!;
        await tester.tapAt(page.topLeft + marker.project(marker.find(65, 1)!, page.size,
            readingBounds: mushafSafeFitBounds[558])!.center);
        await tester.pumpAndSettle();
        expect(find.byType(MushafAyahBar), findsOneWidget);
        final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
        final other = MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('another page')));
        unawaited(leave ? navigator.pushReplacement(other) : navigator.push(other));
        await tester.pumpAndSettle();
        expect(find.text('another page'), findsOneWidget);
        expect(find.byType(MushafAyahBar), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    }, skip: !const bool.fromEnvironment('MUSHAF_MARKER_PREVIEW'));
  });

  testWidgets('waits for the letters where they must be cut out of the colour', (tester) async {
    final word = books.words[558]!.first;
    final ink = Completer<MushafReviewPageGeometry?>();
    MushafWordMeaning? tapped;
    await tester.pumpWidget(Directionality(textDirection: TextDirection.rtl, child: Center(child: SizedBox(
      width: 390, height: 600,
      child: MushafMeaningOverlay(
        page: 558, markerPage: markers.pages[558], words: books.words[558]!,
        readingBounds: mushafSafeFitBounds[558], cutInk: true, inkLoader: (_) => ink.future,
        onTap: (word, _) => tapped = word, child: const SizedBox.expand())))));
    final shades = find.descendant(of: find.byType(MushafMeaningOverlay), matching: find.byType(CustomPaint));
    await tester.pump();
    expect(shades, findsNothing);
    // Without the letters the colour is still shown.
    ink.complete(null);
    await tester.pump();
    await tester.pump();
    expect(shades, findsOneWidget);
    final area = tester.getRect(shades);
    final at = markers.pages[558]!.placement(area.size, readingBounds: mushafSafeFitBounds[558])!;
    final center = word.boxes.first.center;
    await tester.tapAt(area.topLeft + at.origin + center * at.scale + Offset(0, at.shiftAt(center)));
    expect(tapped, word);
    expect(tester.takeException(), isNull);
  });

  group('the explanation', () {
    MushafIndexTarget at(int surah, int ayah) => MushafIndexTarget(
        fullMushafCatalog.pages.firstWhere((page) => page.ranges.any((r) =>
            r.surah == surah && ayah >= r.firstVerse && ayah <= r.lastVerse)).page,
        surah: surah, verse: ayah);

    Future<List<MushafIndexTarget>> open(WidgetTester tester, MushafIndexTarget ayah,
        {Size size = const Size(390, 844), double scale = 1, ThemeData? theme}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final moves = <MushafIndexTarget>[];
      await tester.pumpWidget(MaterialApp(
        theme: theme ?? AppTheme.light,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: Directionality(textDirection: TextDirection.rtl, child: child!)),
        home: Scaffold(body: Builder(builder: (context) => TextButton(
          onPressed: () => showMushafTafsir(context,
              books: books, ayah: ayah,
              surahName: (ayah) => 'سورة ${ayah.surah}',
              next: (ayah, step) => ayah.verse! + step < 1 || ayah.verse! + step > 4
                  ? null : at(ayah.surah!, ayah.verse! + step),
              onMove: moves.add),
          child: const Text('open')))),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      return moves;
    }

    testWidgets('fits every phone and moves between the ayahs', (tester) async {
      for (final (size, scale, theme) in [
        (const Size(320, 568), 1.4, AppTheme.light), (const Size(844, 390), 1.0, AppTheme.dark),
        (const Size(390, 844), 1.0, AppTheme.light),
      ]) {
        final moves = await open(tester, at(65, 1), size: size, scale: scale, theme: theme);
        expect(find.text(books.tafsir(65, 1)!), findsOneWidget);
        await tester.tap(find.text('معاني الكلمات'));
        await tester.pumpAndSettle();
        expect(find.textContaining('مُسْتَقْبِلَاتٍ', findRichText: true), findsOneWidget);
        await tester.tap(find.text('السابقة'));
        expect(moves, isEmpty, reason: 'nothing before the first');
        await tester.tap(find.text('التالية'));
        await tester.pumpAndSettle();
        expect((moves.single.surah, moves.single.verse, moves.single.page), (65, 2, 558));
        expect(find.textContaining('صَاحِبَيْ عَدَالَةِ', findRichText: true), findsOneWidget);
        await tester.tap(find.text('التفسير'));
        await tester.pumpAndSettle();
        expect(find.text(books.tafsir(65, 2)!), findsOneWidget);
        await tester.tap(find.byTooltip('إغلاق'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('mushaf-tafsir-sheet')), findsNothing);
      }
    });

    testWidgets('has no tab for words where the ayah has none', (tester) async {
      final ayah = [
        for (var i = 1; i <= 176; i++) if (books.wordsOf(at(4, i).page, 4, i).isEmpty) at(4, i),
      ].first;
      await open(tester, ayah);
      expect(find.text(books.tafsir(4, ayah.verse!)!), findsOneWidget);
      expect(find.text('معاني الكلمات'), findsNothing);
    });

    testWidgets('starts in the menu of the ayah on every phone', (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var opened = 0;
      for (final (size, scale) in [(const Size(320, 568), 1.6), (const Size(390, 844), 1.0), (const Size(844, 390), 1.0)]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
            child: Scaffold(body: Align(alignment: Alignment.bottomCenter, child: MushafAyahBar(
              surah: 'البقرة', ayah: 282, tafsir: books.tafsir(2, 282), onTafsir: () => opened++,
              onListen: () {}, onRecite: () {}, onRepeat: () {}, onMark: () {}, onClose: () {})))),
        )));
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(MushafAyahBar)).height, lessThan(size.height * .75));
        await tester.tap(find.text('اقرأ التفسير كامل'));
      }
      expect(opened, 3);
    });
  });

  testWidgets('the sources are in one place, on one page', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const Directionality(
        textDirection: TextDirection.rtl, child: QuranSourcesScreen())));
    for (final text in [
      'مجمع الملك فهد لطباعة المصحف الشريف', 'tanzil.net · الإصدار 1.1',
      'المختصر في تفسير القرآن الكريم', 'مركز تفسير للدراسات القرآنية', 'QuranEnc.com · الإصدار 1.0.0',
      'السراج في بيان غريب القرآن', 'محمد الخضيري', 'QuranEnc.com · الإصدار 1.0.1', 'Quran.ws',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(tester.takeException(), isNull);
  });

  test('the files are packed as the tool writes them', () {
    final raw = jsonDecode(utf8.decode(gzip.decode(
        File('assets/data/tafsir.json.gz').readAsBytesSync()))) as List;
    expect(raw, hasLength(114));
    expect(File('assets/data/tafsir.json.gz').lengthSync() +
        File('assets/data/word-meanings.json.gz').lengthSync(), lessThan(900000));
  });
}
