import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/siraj/data/dear.dart';
import 'package:muath_alsuraihi/features/siraj/presentation/dear_form.dart';
import 'package:muath_alsuraihi/features/siraj/presentation/departed_screen.dart';
import 'package:muath_alsuraihi/features/siraj/presentation/siraj_keeper.dart';
import 'package:muath_alsuraihi/features/siraj/presentation/siraj_question.dart';
import 'package:muath_alsuraihi/features/siraj/presentation/siraj_screen.dart';
import 'package:muath_alsuraihi/features/siraj/presentation/tree_screen.dart';
import 'package:muath_alsuraihi/features/siraj/presentation/unseen_screen.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_fonts.dart';

final _now = DateTime(2027, 1, 2, 16, 30);

Dear _dear(int slot, SirajSection section, String name, Bond bond, {int? last, Wish wish = Wish.any}) => Dear(
    slot: slot, section: section, name: name, bond: bond, wish: wish, every: Every.week,
    since: DateTime(2026, 12), last: last == null ? null : DateTime(2027, 1, 2 - last));

void main() {
  setUpAll(loadAppFonts);
  setUp(() => sirajClock = () => _now);

  Future<void> show(WidgetTester tester, Widget page, {Siraj siraj = const Siraj(),
      Size size = const Size(393, 852), double text = 1}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    SharedPreferences.setMockInitialValues({});
    await siraj.write(await SharedPreferences.getInstance());
    await sirajKeeper.load();
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => PrayerTimesProvider(clock: () => _now),
      child: MaterialApp(theme: AppTheme.light, home: page,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: Directionality(textDirection: TextDirection.rtl, child: child!))),
    ));
    await tester.pumpAndSettle();
  }

  final full = Siraj(people: [
    for (var slot = 0; slot < 12; slot++)
      _dear(slot, SirajSection.tree, 'عبدالرحمن', Bond.kin[slot], last: slot),
    for (var slot = 20; slot < 26; slot++) _dear(slot, SirajSection.unseen, 'خالد', Bond.friend, wish: Wish.ill),
    for (var slot = 30; slot < 39; slot++) _dear(slot, SirajSection.departed, 'محمد', Bond.friend, last: slot - 30),
  ]);

  for (final (name, page) in <(String, Widget)>[
    ('the three ways', const SirajScreen()), ('the tree', const TreeScreen()),
    ('the unseen', const UnseenScreen()), ('the lamps', const DepartedScreen()),
    ('a relative', const KinScreen(slot: 3)), for (final section in SirajSection.values)
      ('the form of ${section.name}', DearForm(section: section)), ('a wish', const WishScreen(slot: 20)),
    ('one who died', const DepartedOneScreen(slot: 30)),
  ]) {
    testWidgets('$name fits small phones and large words, full and empty', (tester) async {
      for (final text in const [1.0, 1.6]) {
        await show(tester, page, siraj: full, size: const Size(320, 568), text: text);
        expect(tester.takeException(), isNull);
      }
      await show(tester, page, size: const Size(320, 568));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a branch is planted, reached, and the reach undone', (tester) async {
    await show(tester, const TreeScreen());
    await tester.tap(find.text('اغرس أول غصن'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'أحمد');
    await tester.tap(find.text('خال'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اغرس'));
    await tester.pumpAndSettle();
    expect(sirajKeeper.value.people.single.title, 'خالي أحمد');

    await tester.tap(find.byKey(const ValueKey('kin-0')));
    await tester.pumpAndSettle();
    // Only how to reach them: no supplication has a place on this page.
    expect(find.textContaining('دعاء'), findsNothing);
    expect(find.textContaining('بظهر الغيب'), findsNothing);
    await tester.tap(find.byKey(const ValueKey(Reach.visit)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('وصلتُه'));
    await tester.pumpAndSettle();
    expect(find.text('اخضرّ غصن خالك أحمد'), findsOneWidget);
    final reached = Siraj.read(await SharedPreferences.getInstance()).people.single;
    expect((daysBetween(reached.last!, _now), reached.reach), (0, Reach.visit));

    await tester.tap(find.text('تراجع'));
    await tester.pumpAndSettle();
    expect(sirajKeeper.value.people.single.last, isNull);
    expect(find.text('صلة اليوم: خالي أحمد'), findsOneWidget);
  });

  Future<void> ask(WidgetTester tester, int slot, {bool again = false}) async {
    askOfSiraj(tester.element(find.text('home')), slot, again: again);
    await tester.pumpAndSettle();
  }

  const home = Scaffold(body: Text('home'));

  testWidgets('the question fits small phones and large words', (tester) async {
    for (final text in const [1.0, 1.6]) {
      for (final dear in [full.people[0].copyWith(phone: () => '050'), full.people[13], full.people[20]]) {
        await show(tester, home, siraj: Siraj(people: [dear]), size: const Size(320, 568), text: text);
        await ask(tester, dear.slot);
        expect(find.byType(Dialog), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('yes is kept in its section, which can be opened from there', (tester) async {
    await show(tester, home, siraj: Siraj(later: {0: _now}, people: [
      _dear(0, SirajSection.tree, 'أحمد', Bond.maternalUncle),
      _dear(1, SirajSection.unseen, 'خالد', Bond.friend, wish: Wish.ill),
    ]));
    await ask(tester, 0);
    expect(find.text('هل وصلت خالك أحمد؟'), findsOneWidget);
    await tester.tap(find.text('نعم، وصلته'));
    await tester.pumpAndSettle();
    expect(find.text('اخضرّ غصن خالك أحمد'), findsOneWidget);
    expect(sirajKeeper.value.later, isEmpty);
    await tester.tap(find.text('الحمد لله'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);

    await ask(tester, 1);
    expect(find.text('هل دعوت لـ خالد؟'), findsOneWidget);
    await tester.tap(find.textContaining('نعم، '));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('افتح '));
    await tester.pumpAndSettle();
    expect(find.byType(UnseenScreen), findsOneWidget);
    expect(find.text('دعوت اليوم'), findsOneWidget);
    final kept = Siraj.read(await SharedPreferences.getInstance());
    expect([for (final dear in kept.people) daysBetween(dear.last!, _now)], [0, 0]);
  });

  testWidgets('later is once, and whoever was deleted is not asked about', (tester) async {
    await show(tester, home, siraj: Siraj(people: [_dear(0, SirajSection.tree, 'سارة', Bond.sister)]));
    await ask(tester, 0);
    await tester.tap(find.text('ليس بعد، ذكّرني لاحقًا'));
    await tester.pumpAndSettle();
    expect(sirajKeeper.value.later, {0: laterThan(_now)});
    expect(find.textContaining('نذكّرك الساعة'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 6));

    await sirajKeeper.value.copyWith(later: {}).write(await SharedPreferences.getInstance());
    await ask(tester, 0, again: true);
    expect(find.text('ليس بعد، ذكّرني لاحقًا'), findsNothing);
    await tester.tap(find.text('ليس بعد'));
    await tester.pumpAndSettle();
    expect(sirajKeeper.value.later, isEmpty);
    await ask(tester, 7);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('the day of the month and the hour are chosen for a relative', (tester) async {
    for (final text in const [1.6, 1.0]) {
      await show(tester, const TreeScreen(), size: const Size(320, 568), text: text,
          siraj: Siraj(people: [_dear(0, SirajSection.tree, 'أحمد', Bond.maternalUncle).copyWith(every: Every.month)]));
      openDearForm(tester.element(find.byType(TreeScreen)), SirajSection.tree, dear: sirajKeeper.of(0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('موعد التذكير'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('موعد التذكير'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('15'));
      await tester.pumpAndSettle();
      if (text > 1) {
        await tester.pumpWidget(const SizedBox());
        continue;
      }
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.textContaining('يوم 15 · '), findsOneWidget);
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(sirajKeeper.of(0)!.monthDay, 15);
    }
  });

  testWidgets('the phone gives one contact, or the name is written by hand', (tester) async {
    const channel = MethodChannel('com.faresaltaifi.muath_alsuraihi/screen');
    Object? answer = {'name': 'فهد', 'phone': '0500000000'};
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (answer is Exception) throw PlatformException(code: 'no_contacts');
      return answer;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await show(tester, const TreeScreen());
    await tester.tap(find.text('اغرس أول غصن'));
    await tester.pumpAndSettle();
    final pick = find.text('اختره من جهات الاتصال');
    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect(find.text('فهد'), findsOneWidget);
    answer = null;
    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect(find.text('فهد'), findsOneWidget);
    answer = Exception();
    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect(find.textContaining('اكتب الاسم بنفسك'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 6));
  });

  testWidgets('parents need no name, and praying for them is kept', (tester) async {
    await show(tester, const UnseenScreen());
    await tester.tap(find.text('ابدأ بوالديك'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('اليوم'), findsOneWidget);
    await tester.tap(find.text('والداي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('دعوت لهما'));
    await tester.pumpAndSettle();
    expect(find.text('اليوم'), findsNothing);
    expect(daysBetween(sirajKeeper.value.people.single.last!, _now), 0);
    await tester.pumpAndSettle(const Duration(seconds: 6));
  });

  testWidgets('a lamp is lit by a supplication, and its page goes with a deletion', (tester) async {
    await show(tester, const DepartedScreen(),
        siraj: Siraj(people: [_dear(0, SirajSection.departed, 'مريم', Bond.grandmother)]));
    await tester.tap(find.byKey(const ValueKey('gone-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('دعوت لها'));
    await tester.pumpAndSettle();
    expect(find.text('غفر الله لها ورحمها'), findsOneWidget);
    expect(lampIsLit(sirajKeeper.value.people.single, _now), isTrue);
    await tester.tap(find.text('الحمد لله'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('gone-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('تعديل'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('حذف'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('احذف'));
    await tester.pumpAndSettle();
    expect(sirajKeeper.value.people, isEmpty);
    expect(find.byType(DepartedScreen), findsOneWidget);
    expect(find.byType(DepartedOneScreen), findsNothing);
  });
}
