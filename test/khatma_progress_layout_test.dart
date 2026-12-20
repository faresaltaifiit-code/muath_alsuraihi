import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:muath_alsuraihi/core/utils/arabic_date.dart';
import 'package:muath_alsuraihi/features/khatma/data/khatma_store.dart';
import 'package:muath_alsuraihi/features/khatma/presentation/khatma_screen.dart';

void main() {
  void configureView(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1600);

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets(
    'khatma displays fractional completion percentage',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      configureView(tester);

      final store = await KhatmaStore.load();
      await store.start(30);
      await store.markPagesRead([1, 2, 3]);
      store.dispose();

      await tester.pumpWidget(
        MaterialApp(
          home: KhatmaScreen(onOpenPage: (_) async {}),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('0.5٪'), findsOneWidget);
    },
  );

  Future<void> open(WidgetTester tester) async {
    configureView(tester);
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: KhatmaScreen(onOpenPage: (_) async {}),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<KhatmaStore> saved() async {
    final store = await KhatmaStore.load();
    addTearDown(store.dispose);
    return store;
  }

  testWidgets('a plan is made by portion, by days or by date', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await open(tester);
    // A juz every day, unless something else is chosen.
    expect(find.text('نحو 20 صفحة كل يوم · 4 بعد كل صلاة'), findsOneWidget);
    await tester.tap(find.text('حزب'));
    await tester.pumpAndSettle();
    expect(find.text('نحو 10 صفحات كل يوم · 2 بعد كل صلاة'), findsOneWidget);
    await tester.tap(find.text('بالمدة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('7 أيام'));
    await tester.pumpAndSettle();
    expect(find.textContaining('نحو 86 صفحة'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '٢٠');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('khatma_start')));
    await tester.pumpAndSettle();
    final store = await saved();
    expect((store.isActive, store.duration, store.nextPage), (true, 20, 1));
    expect(find.text('ورد اليوم'), findsOneWidget);
    expect(find.text('أنت ماشٍ على خطتك'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the last day is chosen by either calendar', (tester) async {
    SharedPreferences.setMockInitialValues({});
    for (final size in const [Size(360, 640), Size(390, 844)]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('بالتاريخ'));
      await tester.tap(find.text('بالتاريخ'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('اضغط لتغيير التاريخ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('اضغط لتغيير التاريخ'));
      await tester.pumpAndSettle();
      // All of it is in sight, without scrolling.
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('متى تريد أن تختم؟')), findsOneWidget);
      final sheet = find.ancestor(of: find.byKey(const ValueKey('day_picker_done')), matching: find.byType(Scrollable)).first;
      expect(tester.state<ScrollableState>(sheet).position.maxScrollExtent, 0, reason: '$size');
      expect(find.textContaining(RegExp(r'^الموافق .* · 30 يومًا$')), findsOneWidget);
      for (final name in ['هجري', 'ميلادي']) {
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('الشهر التالي'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('الشهر السابق'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      final now = DateTime.now(), day = DateTime(now.year, now.month, now.day + 30);
      if (day.month != DateTime(now.year, now.month, now.day + 29).month) {
        await tester.tap(find.byTooltip('الشهر التالي'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.bySemanticsLabel(RegExp('^${RegExp.escape(arabicDayMonth(day, weekday: true))}،')));
      await tester.pumpAndSettle();
      expect(find.textContaining(' · 31 يومًا'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('day_picker_done')));
      await tester.pumpAndSettle();
      expect(find.textContaining(' · ${arabicDayMonth(day)}'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('the choices of a running khatma open from the bottom', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final seed = await KhatmaStore.load();
    await seed.start(30);
    seed.dispose();
    await open(tester);
    expect(find.textContaining('الموافق '), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('khatma_menu')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    for (final line in ['تعديل الخطة', 'المدة والورد والتذكير', 'ابدأ من الصفحة الأولى', 'إلغاء الختمة']) {
      expect(find.text(line), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('khatma_cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'إلغاء الختمة'));
    await tester.pumpAndSettle();
    expect((await saved()).isActive, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a plan can begin where the reader stopped', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await open(tester);
    await tester.tap(find.text('من مكان وقفت عنده'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('khatma_page')), '162');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('khatma_page_save')));
    await tester.pumpAndSettle();
    expect(find.text('الجزء 9 · صفحة 162'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('khatma_start')));
    await tester.pumpAndSettle();
    final store = await saved();
    expect((store.nextPage, store.pagesRead, store.pagesLate), (162, 161, 0));
    expect(find.text('الأعراف 88 ← الأنفال 40'), findsOneWidget);
    expect(find.text('أتممت 8 من 30'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('what was read on paper is recorded by its last page', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final seed = await KhatmaStore.load();
    await seed.start(30);
    seed.dispose();
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('khatma_log')));
    await tester.pumpAndSettle();
    expect(find.textContaining('ويكتمل ورد اليوم'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('khatma_page')), '5');
    await tester.pumpAndSettle();
    expect(find.text('سيُسجَّل لك 5 صفحات'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('khatma_page_save')));
    await tester.pumpAndSettle();
    final store = await saved();
    expect((store.pagesRead, store.nextPage), (5, 6));
    expect(find.text('أكمل من صفحة 6'), findsOneWidget);
  });

  testWidgets('a completed khatma offers the same plan again', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final seed = await KhatmaStore.load();
    await seed.start(30);
    await seed.markPagesRead(List.generate(604, (i) => i + 1));
    seed.dispose();
    await open(tester);
    expect(find.text('أتممت ختمة القرآن'), findsOneWidget);
    expect(find.text('الختمة الأولى'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('khatma_again')));
    await tester.pumpAndSettle();
    final store = await saved();
    expect((store.isActive, store.duration, store.history.length), (true, 30, 1));
    expect(find.text('سجل الختمات'), findsOneWidget);
    expect(find.text('ختمة واحدة'), findsOneWidget);
  });
}
