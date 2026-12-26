import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/azkar/azkar_screen.dart';
import 'package:muath_alsuraihi/features/calendar/presentation/calendar_leaf.dart';
import 'package:muath_alsuraihi/features/calendar/presentation/calendar_screen.dart';
import 'package:muath_alsuraihi/features/home/presentation/dhikr_ribbon.dart';
import 'package:muath_alsuraihi/features/home/presentation/home_screen.dart';
import 'package:muath_alsuraihi/features/home/presentation/kahf_button.dart';
import 'package:muath_alsuraihi/features/home/presentation/living_brand.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/prayer_times_screen.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_screen.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/prayer_times_provider.dart';
import 'package:muath_alsuraihi/providers/recitations_provider.dart';
import 'package:muath_alsuraihi/widgets/app_design_widgets.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_fonts.dart';

/// Riyadh, at a chosen moment.
Future<PrayerTimesProvider> _at(DateTime now) async {
  SharedPreferences.setMockInitialValues({
    'prayer_latitude': 24.7136, 'prayer_longitude': 46.6753, 'prayer_location_label': 'الرياض',
  });
  final provider = PrayerTimesProvider(clock: () => now);
  await provider.load();
  return provider;
}

/// Ten in the morning in Riyadh, wherever the test is run.
DateTime _morning(int day) => DateTime.utc(2026, 12, day, 7).toLocal();

void main() {
  setUpAll(loadAppFonts);
  test('al-Kahf is offered from maghrib on Thursday to maghrib on Friday', () async {
    const second = Duration(seconds: 1);
    final thursday = DateTime(2026, 12, 17), friday = DateTime(2026, 12, 18);
    Future<DateTime> maghrib(DateTime day) async => (await _at(day)).today!.timeFor(PrayerName.maghrib);
    Future<bool> shown(DateTime now) async => (await _at(now)).isKahfTime;
    final opens = await maghrib(thursday), closes = await maghrib(friday);
    expect(await shown(opens.subtract(second)), isFalse);
    expect(await shown(opens), isTrue);
    expect(await shown(friday), isTrue);
    expect(await shown(closes.subtract(second)), isTrue);
    expect(await shown(closes), isFalse);
    for (final day in [14, 15, 16, 19, 20]) {
      expect(await shown(DateTime(2026, 12, day, 20)), isFalse, reason: '$day');
    }
    // No city yet.
    SharedPreferences.setMockInitialValues({});
    for (final (now, open) in [
      (DateTime(2026, 12, 17, 17), false), (DateTime(2026, 12, 17, 19), true),
      (DateTime(2026, 12, 18, 12), true), (DateTime(2026, 12, 18, 18), false),
    ]) {
      final provider = PrayerTimesProvider(clock: () => now);
      await provider.load();
      expect(provider.isKahfTime, open, reason: '$now');
    }
  });

  for (final (width, scale) in [(390.0, 1.0), (320.0, 2.0)]) {
    testWidgets('al-Kahf is a button on Friday at $width and text $scale', (tester) async {
      tester.view.physicalSize = Size(width, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var opened = 0;
      for (final (day, open) in [(18, true), (19, false)]) {
        final prayers = await _at(_morning(day));
        await tester.pumpWidget(MultiProvider(
          key: ValueKey(day),
          providers: [
            ChangeNotifierProvider(create: (_) => PlayerProvider()),
            ChangeNotifierProvider.value(value: prayers),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: Directionality(textDirection: TextDirection.rtl, child: child!),
            ),
            home: HomeScreen(onOpenKahf: () => opened++),
          ),
        ));
        await tester.pump(const Duration(milliseconds: 100));
        final line = find.textContaining('سورة الكهف');
        expect(line, open ? findsOneWidget : findsNothing);
        if (open) {
          await tester.tap(line);
          expect(opened, 1);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        prayers.dispose();
      }
    });
  }

  testWidgets('home header shows the app identity', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => PlayerProvider()),
          ChangeNotifierProvider(create: (_) => PrayerTimesProvider()),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: HomeScreen(),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('رفيقك في الطاعة'), findsOneWidget);
    expect(find.text('مُعين المسلم'), findsOneWidget);
    expect(find.text('القارئ'), findsNothing);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    for (final gone in ['ابدأ القراءة', 'أكمل القراءة', 'ابدأ الاستماع', 'تابع الاستماع',
      'القرآن الكريم', 'ختمتي', 'ورد اليوم']) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    await tester.pumpWidget(const SizedBox());
  });

  for (final (width, scale) in [(440.0, 1.0), (320.0, 1.0), (375.0, 2.0)]) {
    testWidgets('home sections fit a $width pt phone at text $scale', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final player = PlayerProvider();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PlayerProvider>.value(value: player),
            ChangeNotifierProvider(create: (_) => PrayerTimesProvider()),
            ChangeNotifierProvider(create: (_) => RecitationsProvider()),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: child!,
              ),
            ),
            home: const HomeScreen(),
          ),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.takeException(), isNull);
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      final order = [
        for (final part in [find.byType(LivingBrand), find.text('تسميع'),
          find.text('مِشكاة رمضان'), find.byKey(const ValueKey('dhikr-ribbon'))]) top(part),
      ];
      expect(order, [...order]..sort());

      Future<void> settle() async {
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      }
      await tester.tap(find.text('زادك اليومي'));
      await settle();
      // The adhkar open at once, with no page in between.
      expect(find.byType(AzkarScreen), findsOneWidget);
      expect(find.text('اتجاه القبلة'), findsNothing);
      await tester.pageBack();
      await settle();
      await tester.tap(find.text('تسميع'));
      await settle();
      expect(find.byType(TasmeeScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      player.dispose();
    });
  }

  testWidgets('a light passes over the mark and the name, and rests with less motion', (tester) async {
    Future<void> show({required bool still}) => tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: const Directionality(textDirection: TextDirection.rtl,
                child: Scaffold(body: Center(child: SizedBox(width: 260, child: LivingBrand())))),
          ),
        ));
    await show(still: false);
    final light = find.byKey(const ValueKey('brand-light'));
    final mark = tester.getRect(find.byType(BrandMark)), name = tester.getRect(find.byType(AppNameText));
    expect(tester.getRect(light), mark);
    for (final moment in [1000, 1200, 800, 1500]) {
      await tester.pump(Duration(milliseconds: moment));
      expect(tester.takeException(), isNull);
      // Only light moves.
      expect(tester.getRect(find.byType(AppNameText)), name);
    }
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(const SizedBox());
    await show(still: true);
    expect(light, findsNothing);
    expect(find.byType(ShaderMask), findsNothing);
    expect(tester.getRect(find.byType(AppNameText)), name);
    expect(tester.hasRunningAnimations, isFalse);
  });

  // Between the top of the phone and the bar of the tabs, with the clock above.
  for (final (size, top) in const [
    (Size(430, 818), 59.0), (Size(390, 730), 47.0), (Size(412, 811), 24.0),
    (Size(360, 672), 24.0), (Size(375, 587), 20.0), (Size(320, 488), 20.0),
  ]) {
    for (final day in [25, 26]) {
      testWidgets('Home is one page at $size on ${day == 25 ? 'Friday' : 'Saturday'}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.view.padding = FakeViewPadding(top: top);
        addTearDown(tester.view.reset);
        final prayers = await _at(_morning(day)), player = PlayerProvider();
        await tester.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: player),
            ChangeNotifierProvider.value(value: prayers),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Directionality(textDirection: TextDirection.rtl, child: HomeScreen(onOpenKahf: () {})),
          ),
        ));
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
        expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.maxScrollExtent, 0);
        final last = day == 25 ? find.byType(KahfButton) : find.byType(DhikrRibbon);
        expect(tester.getBottomLeft(last).dy, lessThanOrEqualTo(size.height));
        expect(find.byType(KahfButton), day == 25 ? findsOneWidget : findsNothing);
        // The name and the leaf stand under the clock and above the words of the sky,
        // and the city under the name.
        final words = tester.getRect(find.text(day == 25 ? 'بقي على الجمعة' : 'بقي على الظهر'));
        final city = tester.getRect(find.text('الرياض'));
        expect(city.top, greaterThanOrEqualTo(tester.getRect(find.byType(LivingBrand)).bottom));
        expect(city.bottom, lessThanOrEqualTo(words.top));
        expect(city.left, greaterThan(tester.getRect(find.byType(CalendarLeaf)).right));
        for (final part in [find.byType(LivingBrand), find.byType(CalendarLeaf)]) {
          final place = tester.getRect(part);
          expect(place.top, greaterThanOrEqualTo(top));
          expect(place.bottom, lessThanOrEqualTo(words.top));
        }
        expect(find.byIcon(Icons.search_rounded), findsNothing);
        await tester.pumpWidget(const SizedBox());
        prayers.dispose();
        player.dispose();
      });
    }
  }

  testWidgets('a tap on the sky opens the prayer times, and the leaf its calendar', (tester) async {
    final prayers = await _at(_morning(26)), player = PlayerProvider();
    addTearDown(prayers.dispose);
    addTearDown(player.dispose);
    tester.view.physicalSize = const Size(390, 730);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> tap(Finder part, Type page, {bool low = false}) async {
      await tester.pumpWidget(MultiProvider(
        key: UniqueKey(),
        providers: [
          ChangeNotifierProvider<PlayerProvider>.value(value: player),
          ChangeNotifierProvider<PrayerTimesProvider>.value(value: prayers),
        ],
        child: const MaterialApp(
          home: Directionality(textDirection: TextDirection.rtl, child: HomeScreen())),
      ));
      await tester.pump();
      final place = tester.getRect(part);
      await tester.tapAt(low ? place.bottomCenter - const Offset(0, 4) : place.center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(page), findsOneWidget);
    }
    await tap(find.byType(BrandMark), PrayerTimesScreen);
    await tap(find.text('بقي على الظهر'), PrayerTimesScreen);
    await tap(find.byKey(const ValueKey('calendar-leaf')), CalendarScreen);
    await tap(find.byKey(const ValueKey('calendar-leaf')), CalendarScreen, low: true);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the ribbon says the whole dhikr, and rests with less motion', (tester) async {
    Future<void> show({required bool still}) => tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: const Scaffold(body: Center(child: DhikrRibbon(height: 62))),
          ),
        ));
    await show(still: false);
    expect(find.bySemanticsLabel(RegExp('سُبْحَانَ اللهِ، وَالْحَمْدُ لِلهِ، وَلَا إِلَهَ إِلَّا اللهُ، '
        'وَاللهُ أَكْبَرُ، وَلَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللهِ')), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(seconds: 20));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await show(still: true);
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.takeException(), isNull);
  });
}
