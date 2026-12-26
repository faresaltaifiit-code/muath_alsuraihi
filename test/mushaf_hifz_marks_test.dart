import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/hifz_repeat.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_full_catalog.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_marks.dart';
import 'package:muath_alsuraihi/features/mushaf/hifz/hifz_card.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_hub_screen.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_trial_index_sheet.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_strip.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'mushaf_tools.dart';

class _Player extends PlayerProvider {
  HifzPlan? plan;
  bool playing = true;
  final calls = <String>[];
  @override
  HifzPlan? get hifzPlan => plan;
  @override
  bool get hifzPlaying => playing;

  void show(HifzState? state) {
    hifz.value = state;
    notifyListeners();
  }

  @override
  Future<void> toggleHifz() async { playing = !playing; notifyListeners(); }
  @override
  Future<void> stepHifz(int by) async => calls.add('step $by');
  @override
  void holdHifz(bool held) => show(hifz.value!.copyWith(held: held));
  @override
  Future<void> stopHifz() async { plan = null; show(null); }
}

const _mulk = HifzPlan(surah: 67, name: 'الملك', first: 1, last: 30);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'qcf4_last_page': 562}));

  Future<_Player> open(WidgetTester tester, {List<HifzPlan>? plans, List<int>? recited, void Function(RecitalInMushaf)? recite, ThemeData? theme, Size size = const Size(390, 844)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final player = _Player();
    await tester.pumpWidget(ChangeNotifierProvider<PlayerProvider>.value(value: player,
      child: MaterialApp(theme: theme ?? AppTheme.light,
        builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
        home: ProfessionalMushafScreen(catalog: fullMushafCatalog,
          pageBuilder: (_, page) => Center(child: Text('page $page')),
          onListen: (_) async => null,
          onRecitePage: (recital) async { recited?.add(recital.page); recite?.call(recital); },
          onRepeat: (plan) async {
            plans?.add(plan);
            player.plan = plan;
            player.show(HifzState(surah: plan.surah, ayah: plan.first));
            return null;
          }))));
    await tester.pumpAndSettle();
    addTearDown(player.dispose);
    addTearDown(() => tester.pumpWidget(const SizedBox()));
    return player;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }
  Finder key(String name) => find.byKey(ValueKey(name));

  testWidgets('a range is chosen, repeated and remembered', (tester) async {
    final plans = <HifzPlan>[];
    await open(tester, plans: plans);
    await tap(tester, find.byTooltip('استمع للسورة'));
    await tap(tester, find.text('كرّر للحفظ'));
    expect(find.text('سورة الملك'), findsOneWidget);
    // To ayah 10 by typing, then from ayah 4 by steps.
    await tap(tester, key('hifz-last'));
    await tester.enterText(find.byType(TextField), '٣١');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'تم')).onPressed, isNull);
    await tester.enterText(find.byType(TextField), '١٠');
    await tester.pump();
    await tap(tester, find.widgetWithText(FilledButton, 'تم'));
    for (var i = 0; i < 3; i++) {
      await tap(tester, key('hifz-first-more'));
    }
    await tap(tester, key('hifz-each-5'));
    await tap(tester, key('hifz-rounds-3'));
    await tap(tester, key('hifz-pause-short'));
    await tap(tester, find.text('ابدأ'));
    final plan = plans.single;
    expect((plan.surah, plan.first, plan.last, plan.each, plan.rounds, plan.pause),
        (67, 4, 10, 5, 3, HifzPause.short));
    expect(find.text('الملك · الآيات 4 إلى 10'), findsOneWidget);

    // The same range and choices when changing it.
    await tap(tester, find.byTooltip('تغيير التكرار'));
    await tap(tester, find.text('ابدأ'));
    expect((plans.last.first, plans.last.last, plans.last.each, plans.last.rounds), (4, 10, 5, 3));
  });

  testWidgets('from and to never cross', (tester) async {
    final plans = <HifzPlan>[];
    await open(tester, plans: plans);
    await tap(tester, find.byTooltip('استمع للسورة'));
    await tap(tester, find.text('كرّر للحفظ'));
    for (var i = 0; i < 4; i++) {
      await tap(tester, key('hifz-last-less'));
    }
    expect(tester.widget<IconButton>(key('hifz-last-less')).onPressed, isNull);
    await tap(tester, key('hifz-first-more'));
    await tap(tester, find.text('ابدأ'));
    expect((plans.single.first, plans.single.last), (2, 2));
    expect(find.text('الملك · الآية 2'), findsOneWidget);
  });

  testWidgets('the page follows the recitation until the reader leaves it', (tester) async {
    final player = await open(tester);
    player.plan = _mulk;
    player.show(const HifzState(surah: 67, ayah: 12));
    await tester.pumpAndSettle();
    expect(find.text('page 562'), findsOneWidget);
    player.show(const HifzState(surah: 67, ayah: 13));
    await tester.pumpAndSettle();
    expect(find.text('page 563'), findsOneWidget);
    // Back to the first ayah in the next round.
    player.show(const HifzState(surah: 67, ayah: 1, round: 2));
    await tester.pumpAndSettle();
    expect(find.text('page 562'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('page 563'), findsOneWidget);
    player.show(const HifzState(surah: 67, ayah: 2, round: 2));
    await tester.pumpAndSettle();
    expect(find.text('page 563'), findsOneWidget);
  });

  testWidgets('the card controls the repetition and closes', (tester) async {
    final player = await open(tester);
    player.plan = _mulk;
    player.show(const HifzState(surah: 67, ayah: 3, time: 2, round: 4));
    await tester.pumpAndSettle();
    expect(find.text('الآية 3 · المرة 2 من 3 · الجولة 4'), findsOneWidget);
    final page = tester.getRect(find.byType(PageView));
    await tester.tapAt(page.center);
    await tester.pumpAndSettle();
    expect(find.byTooltip('الآية التالية'), findsNothing);
    expect(find.byTooltip('إيقاف مؤقت').hitTestable(), findsOneWidget, reason: 'one line stays');
    expect(tester.getRect(find.byType(PageView)), page, reason: 'the page keeps its size');
    await showMushafTools(tester);
    await tap(tester, find.byTooltip('الآية التالية'));
    await tap(tester, find.byTooltip('الآية السابقة'));
    expect(player.calls, ['step 1', 'step -1']);
    await tap(tester, find.byTooltip('كرّر هذه الآية'));
    expect(find.text('الآية 3 · تتكرر حتى توقفها'), findsOneWidget);
    await tap(tester, find.byTooltip('إيقاف مؤقت'));
    expect(find.byTooltip('تشغيل'), findsOneWidget);
    await tap(tester, find.byTooltip('إنهاء التكرار'));
    expect(key('hifz-card'), findsNothing);
  });

  for (final (name, size) in [('small', const Size(320, 568)), ('landscape', const Size(700, 340))]) {
    testWidgets('nothing overflows on a $name screen with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final player = await open(tester, size: size, theme: AppTheme.dark);
      player.plan = const HifzPlan(surah: 2, name: 'البقرة', first: 255, last: 286, each: 10, rounds: 10);
      player.show(const HifzState(surah: 2, ayah: 255, time: 10, round: 10));
      await tester.pumpAndSettle();
      player.show(const HifzState(surah: 2, ayah: 255, failed: true));
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('فواصل المصحف'));
      Navigator.of(tester.element(find.text('القراءة'))).pop();
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('استمع للسورة'));
      await tap(tester, find.text('كرّر للحفظ'));
      await tap(tester, key('hifz-pause-ayah'));
      Navigator.of(tester.element(find.text('ابدأ'))).pop();
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('استمع للسورة'));
      await tap(tester, find.text('استمع لنطاق'));
      await tap(tester, key('hifz-rounds-3'));
      Navigator.of(tester.element(find.text('استمع لنطاق'))).pop();
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('فواصل المصحف'));
      await tap(tester, key('mushaf-mark-edit-hifz'));
      await tap(tester, key('mushaf-mark-color-5'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a marker is placed at once, then given a name and a colour', (tester) async {
    await open(tester);
    final prefs = await SharedPreferences.getInstance();
    Color? shown() => tester.widget<Icon>(find.descendant(of: find.byTooltip('فواصل المصحف'),
        matching: find.byType(Icon))).color;
    await tap(tester, find.byTooltip('فواصل المصحف'));
    expect(find.text('الاستماع'), findsNothing);
    await tap(tester, key('mushaf-mark-place-custom'));
    expect(MushafMark.custom.read(prefs, fullMushafCatalog)!.page, 562);
    expect(MushafMark.reading.read(prefs, fullMushafCatalog), isNull);
    expect(shown(), mushafMarkColors[3].$1);

    // Every marker can be changed, and the sheet stays open and shows it.
    await tap(tester, find.byTooltip('فواصل المصحف'));
    for (final mark in MushafMark.values) {
      expect(key('mushaf-mark-edit-${mark.name}'), findsOneWidget);
    }
    await tap(tester, key('mushaf-mark-edit-custom'));
    expect(tester.testTextInput.isVisible, isFalse, reason: 'the keyboard waits for a tap');
    await tester.enterText(find.byType(TextField), 'ورد الفجر');
    await tap(tester, key('mushaf-mark-color-4'));
    await tap(tester, find.text('حفظ'));
    expect(find.text('ورد الفجر'), findsOneWidget);
    await tap(tester, key('mushaf-mark-edit-reading'));
    await tester.enterText(find.byType(TextField), 'وردي');
    await tap(tester, find.text('إلغاء'));
    expect(MushafMark.reading.label(prefs), 'القراءة');
    await tap(tester, key('mushaf-mark-edit-reading'));
    await tester.enterText(find.byType(TextField), 'وردي');
    await tap(tester, find.text('حفظ'));
    expect(MushafMark.reading.label(prefs), 'وردي');
    Navigator.of(tester.element(find.text('وردي'))).pop();
    await tester.pumpAndSettle();
    expect(shown(), mushafMarkColors[4].$1);

    await tester.drag(find.byType(PageView), const Offset(300, 0));
    await tester.pumpAndSettle();
    await showMushafTools(tester);
    await tap(tester, find.byTooltip('فواصل المصحف'));
    await tap(tester, find.descendant(of: key('mushaf-mark-custom'), matching: find.byIcon(Icons.bookmark)));
    expect(find.text('page 562'), findsOneWidget);

    // An empty name brings back its own.
    await tap(tester, find.byTooltip('فواصل المصحف'));
    await tap(tester, key('mushaf-mark-edit-custom'));
    await tester.enterText(find.byType(TextField), '');
    await tap(tester, find.text('حفظ'));
    expect(MushafMark.custom.label(prefs), 'مخصص');
    await tap(tester, key('mushaf-mark-edit-custom'));
    await tap(tester, find.text('إزالة الفاصل من موضعه'));
    expect(MushafMark.custom.read(prefs, fullMushafCatalog), isNull);
  });

  testWidgets('a keyboard over the page does not change its size', (tester) async {
    await open(tester);
    final before = tester.getSize(find.byType(PageView));
    tester.view.viewInsets = const FakeViewPadding(bottom: 330);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(PageView)), before);
  });

  testWidgets('the page is recited from its foot, with the bar and not without it', (tester) async {
    final recited = <int>[];
    final button = find.byTooltip('سمّع من المصحف');
    for (final width in [320.0, 390.0, 844.0]) {
      await open(tester, recited: recited, size: Size(width, 700));
      expect(tester.takeException(), isNull);
      for (final tip in ['سمّع من المصحف', 'استمع للسورة', 'لون المصحف',
          'البحث والفهرس', 'فواصل المصحف']) {
        final rect = tester.getRect(find.byTooltip(tip));
        expect(rect.left >= 0 && rect.right <= width && rect.width >= 40, isTrue, reason: '$tip at $width');
      }
      expect(tester.getRect(button).overlaps(tester.getRect(find.text('٥٦٢'))), isFalse);
      await tap(tester, button);
      expect(button, findsNothing);
      if (width < 800) await tester.pumpWidget(const SizedBox());
    }
    expect(recited, [562, 562, 562]);
    await tester.tapAt(const Offset(422, 350));
    await tester.pumpAndSettle();
    expect(button, findsOneWidget);
  });

  testWidgets('the Mushaf opens where the recitation came to', (tester) async {
    await open(tester, recite: (recital) => recital
      ..page = 603
      ..message = 'تعذر بدء التسميع.');
    await tap(tester, find.byTooltip('سمّع من المصحف'));
    expect(find.text('page 603'), findsOneWidget);
    expect(find.text('تعذر بدء التسميع.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('a range is heard from one surah to another', (tester) async {
    final plans = <HifzPlan>[];
    final player = await open(tester, plans: plans);
    await tap(tester, find.byTooltip('استمع للسورة'));
    await tap(tester, find.text('استمع لنطاق'));
    // The end starts at the last ayah of the surah on the page.
    expect(find.text('30'), findsOneWidget);
    await tap(tester, key('hifz-last-surah'));
    expect(find.text('سورة الفاتحة'), findsNothing, reason: 'the end is never before the start');
    await tap(tester, find.text('سورة القلم'));
    expect(find.text('52'), findsOneWidget);
    await tap(tester, key('hifz-last'));
    await tester.enterText(find.byType(TextField), '10');
    await tester.pump();
    await tap(tester, find.widgetWithText(FilledButton, 'تم'));
    await tap(tester, key('hifz-rounds-3'));
    await tap(tester, find.widgetWithText(FilledButton, 'استمع'));
    final plan = plans.single;
    expect((plan.surah, plan.first, plan.lastSurah, plan.last, plan.rounds, plan.flows), (67, 1, 68, 10, 3, true));
    expect(find.text('من الملك 1 إلى القلم 10'), findsOneWidget);
    player.show(const HifzState(surah: 68, ayah: 2, round: 2));
    await tester.pumpAndSettle();
    expect(find.text('سورة القلم · الآية 2 · الجولة 2 من 3'), findsOneWidget);

    // Changing it shows the same range; a later start moves the end.
    await tap(tester, find.byTooltip('تغيير النطاق'));
    expect(find.text('القلم'), findsOneWidget);
    await tap(tester, key('hifz-first-surah'));
    await tester.scrollUntilVisible(find.text('سورة المعارج'), 300, scrollable: find.byType(Scrollable).last);
    await tap(tester, find.text('سورة المعارج'));
    await tap(tester, find.widgetWithText(FilledButton, 'استمع'));
    expect((plans.last.surah, plans.last.first, plans.last.lastSurah, plans.last.last), (70, 1, 70, 44));
  });

  test('the bookmark of earlier versions is the reading marker', () async {
    SharedPreferences.setMockInitialValues(
        {'qcf4_bookmark_page': 562, 'mushaf_bookmark_surah': 67, 'qcf4_bookmark_verse': 5});
    final prefs = await SharedPreferences.getInstance();
    final place = MushafMark.reading.read(prefs, fullMushafCatalog)!;
    expect((place.page, place.surah, place.verse), (562, 67, 5));
    await MushafMark.hifz.write(prefs, const MushafIndexTarget(2));
    expect(prefs.getInt('qcf4_bookmark_page'), 562);
  });

  testWidgets('the hub lists and opens the markers', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(
        {'qcf4_bookmark_page': 9, 'mushaf_mark_review_page': 293});
    MushafIndexTarget? opened;
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light,
      home: Directionality(textDirection: TextDirection.rtl, child: MushafHubScreen(
        onResume: () {}, onOpenPage: (_) {}, onOpenKhatma: () {}, onOpenTarget: (target) => opened = target))));
    await tester.pumpAndSettle();
    expect(find.text('فاصلان'), findsOneWidget);
    await tap(tester, find.text('فواصل المصحف'));
    expect(key('mushaf-mark-place-review'), findsNothing);
    await tap(tester, find.descendant(of: key('mushaf-mark-review'), matching: find.byIcon(Icons.bookmark)));
    expect(opened!.page, 293);
  });

  test('speeds are written without a needless zero', () {
    expect(HifzCard.speedLabel(1), contains('×1\u2069'));
    expect(HifzCard.speedLabel(1.25), contains('×1.25'));
  });

  testWidgets('the tools stand at the foot, سمّع the first of them, and go together', (tester) async {
    for (final (size, top, bottom) in const [
      (Size(393, 852), 59.0, 34.0), (Size(375, 667), 20.0, 0.0), (Size(360, 640), 24.0, 48.0),
    ]) {
      SharedPreferences.setMockInitialValues({'qcf4_last_page': 3});
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = size
        ..padding = tester.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        home: ProfessionalMushafScreen(
          catalog: fullMushafCatalog,
          pageBuilder: (_, page) => Center(child: Text('page $page')),
          onListen: (_) async => null,
          onRecitePage: (_) async {},
        ),
      ));
      await tester.pumpAndSettle();
      final page = tester.getRect(find.byType(PageView));
      final listen = tester.getRect(find.byTooltip('استمع للسورة'));
      final recite = tester.getRect(find.byTooltip('سمّع من المصحف'));
      final search = tester.getRect(find.byTooltip('البحث والفهرس'));
      // In one row, so that no word of the page is under it.
      expect(recite.center.dy, listen.center.dy);
      expect(recite.height, listen.height);
      expect(recite.overlaps(listen), isFalse);
      // Above the buttons of the phone, and below the page's middle.
      expect(listen.bottom, lessThanOrEqualTo(size.height - (bottom == 48 ? 48 : 0)));
      expect(listen.top, greaterThan(size.height * .8));
      // The heading ends where the first line begins, and is not a small target.
      expect(search.height, greaterThanOrEqualTo(38));
      expect(search.bottom, lessThanOrEqualTo(page.top + 9));
      await tester.tapAt(search.topCenter + const Offset(0, 3));
      await tester.pumpAndSettle();
      expect(find.byTooltip('استمع للسورة').hitTestable(), findsNothing, reason: 'the index opened');
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();

      await tester.tapAt(size.center(Offset.zero));
      await tester.pumpAndSettle();
      for (final tip in ['استمع للسورة', 'سمّع من المصحف', 'البحث والفهرس']) {
        expect(find.byTooltip(tip), findsNothing);
      }
      expect(tester.getRect(find.byType(PageView)), page, reason: 'the page never moves');
      await tester.tapAt(size.center(Offset.zero));
      await tester.pumpAndSettle();
      expect(find.byTooltip('سمّع من المصحف').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
