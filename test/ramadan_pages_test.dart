import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/notification_catalog.dart';
import 'package:muath_alsuraihi/core/services/notification_plan.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/core/services/umm_al_qura.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/khatma/data/khatma_store.dart';
import 'package:muath_alsuraihi/features/ramadan/data/ramadan_alerts.dart';
import 'package:muath_alsuraihi/features/ramadan/data/ramadan_duas.dart';
import 'package:muath_alsuraihi/features/ramadan/data/umrah_guide.dart';
import 'package:muath_alsuraihi/features/ramadan/presentation/duas_screen.dart';
import 'package:muath_alsuraihi/features/ramadan/presentation/khatma_journey_screen.dart';
import 'package:muath_alsuraihi/features/ramadan/presentation/ramadan_alerts_screen.dart';
import 'package:muath_alsuraihi/features/ramadan/presentation/umrah_screen.dart';
import 'package:muath_alsuraihi/features/ramadan/presentation/zakat_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_fonts.dart';

const _printed = HijriCalendar();
final _first = _printed.startOf(1448, 9)!;
final _length = _printed.lengthOf(1448, 9)!;
DateTime _day(int day, [int hour = 0]) => DateTime(_first.year, _first.month, _first.day + day - 1, hour);

List<PrayerDay> _days(int from, int count) => [
      for (var day = from; day < from + count; day++)
        PrayerDay(date: _day(day), ramadan: true, times: {
          PrayerName.fajr: _day(day, 5), PrayerName.dhuhr: _day(day, 12), PrayerName.asr: _day(day, 15),
          PrayerName.maghrib: _day(day, 18), PrayerName.isha: _day(day, 20),
        }),
    ];

List<NotificationCandidate> _told(int from, int count, {HijriCalendar calendar = _printed,
        RamadanAlerts alerts = const RamadanAlerts(), List<int> left = const []}) =>
    ramadanCandidates(days: _days(from, count), calendar: calendar, alerts: alerts,
        now: _day(from), pagesLeft: left);

void main() {
  setUpAll(loadAppFonts);

  group('reminders of Ramadan', () {
    test('no more than four a day, each with its own request', () {
      final all = _told(1, _length + 9, left: List.filled(40, 20));
      final days = <DateTime, int>{};
      for (final item in all) {
        final day = DateTime(item.time.year, item.time.month, item.time.day);
        days[day] = (days[day] ?? 0) + 1;
        expect(notificationScope(item.id), 'ramadan');
      }
      expect(days.values.every((count) => count <= 4), isTrue, reason: '$days');
      expect({for (final item in all) item.id}, hasLength(all.length));
    });

    test('an ordinary day, and the portion only while something is left of it', () {
      expect(_told(5, 1, left: [7]).map((item) => (item.time, item.title)), [
        (DateTime(_day(5).year, _day(5).month, _day(5).day, 4, 15), 'السحور'),
        (_day(5, 15).add(_days(5, 1).first.iqamaWait(PrayerName.asr)).add(const Duration(minutes: 30)), 'ورد اليوم'),
        (DateTime(_day(5).year, _day(5).month, _day(5).day, 17, 50), 'قبل الإفطار'),
      ]);
      expect(_told(5, 1, left: [7])[1].body, 'بقي من وردك اليوم 7 صفحات.');
      expect(_told(5, 1, left: [0]).map((item) => item.title), isNot(contains('ورد اليوم')));
    });

    test('the times are those that were chosen', () {
      const chosen = RamadanAlerts(beforeDawn: 90, beforeSunset: 20, portionAfter: PrayerName.isha);
      expect(_told(5, 1, alerts: chosen, left: [7]).map((item) => (item.time, item.title)), [
        (_day(5, 5).subtract(const Duration(minutes: 90)), 'السحور'),
        (_day(5, 22), 'ورد اليوم'),
        (_day(5, 18).subtract(const Duration(minutes: 20)), 'قبل الإفطار'),
      ]);
      // The zakat alone stays in the afternoon.
      expect(_told(27, 1, alerts: chosen).firstWhere((item) => item.title == 'زكاة الفطر').time.hour,
          lessThan(17));
      for (final after in RamadanAlerts.portionChoices) {
        final days = <(int, int), int>{};
        for (final item in _told(1, _length, left: List.filled(40, 20), alerts: RamadanAlerts(portionAfter: after))) {
          final day = (item.time.month, item.time.day);
          days[day] = (days[day] ?? 0) + 1;
        }
        expect(days.values.every((count) => count <= 4), isTrue, reason: '$after $days');
      }
    });

    test('the ten nights begin on the evening of the twentieth, the odd ones marked', () {
      final titles = _told(20, 3).map((item) => item.title).toList();
      expect(titles, containsAllInOrder(['العشر الأواخر', 'ليلة 21، من ليالي الوتر', 'ليلة 22 من رمضان',
        'ليلة 23، من ليالي الوتر']));
      expect(_told(20, 1).map((item) => item.title), isNot(contains('قبل الإفطار')));
      expect(_told(20, 1, alerts: const RamadanAlerts(nights: false)).map((item) => item.title),
          ['السحور', 'قبل الإفطار']);
    });

    test('the zakat is told of until it is given', () {
      final said = _told(27, 2, left: [5]).map((item) => item.body).toList();
      expect(said, contains('جهّز زكاة الفطر، واحسب مقدارها لأسرتك. بقي من وردك اليوم 5 صفحات.'));
      expect(said, contains('بدأ وقت جواز إخراج زكاة الفطر.'));
      final given = _told(27, 5, alerts: const RamadanAlerts(zakatGiven: 1448));
      expect(given.where((item) => item.body.contains('زكاة')), isEmpty);
      expect(given.where((item) => item.title.startsWith('صباح العيد')), isNotEmpty);
      // Of another year it is due again.
      expect(_told(27, 1, alerts: const RamadanAlerts(zakatGiven: 1447))
          .where((item) => item.body.contains('زكاة')), isNotEmpty);
    });

    test('Eid is not told of as certain before it is announced', () {
      final unknown = _told(29, 3).map((item) => item.title).toList();
      expect(unknown, contains('ليلة العيد إن ثبتت الرؤية'));
      expect(unknown, contains('صباح العيد إن ثبت'));
      expect(unknown, isNot(contains('ليلة العيد')));
      final shawwal = HijriCalendar.monthKey(1448, 10);
      final longer = HijriCalendar({shawwal: _length == 29 ? 1 : 0});
      final known = _told(29, 3, calendar: longer).map((item) => item.title).toList();
      expect(longer.lengthOf(1448, 9), 30);
      expect(known, containsAllInOrder(['ليلة 30 من رمضان', 'ليلة العيد', 'صباح العيد']));
      expect(known.where((title) => title.contains('إن ثبت')), isEmpty);
    });

    test('the switches', () {
      expect(_told(1, 40, alerts: const RamadanAlerts(day: false, nights: false, eid: false)), isEmpty);
      expect(_told(5, 1, alerts: const RamadanAlerts(day: false), left: [9]), isEmpty);
      final shawwal = _told(_length + 2, 1).single;
      expect(shawwal.body, 'ابدأ قضاءك أو ست شوال.');
      expect(shawwal.time.hour, 21);
    });
  });

  group('missed days of the Khatma', () {
    var now = DateTime(2027, 2, 8, 9);
    Future<KhatmaStore> store() async {
      final store = await KhatmaStore.load(now: () => now);
      addTearDown(store.dispose);
      return store;
    }

    Future<KhatmaStore> late() async {
      SharedPreferences.setMockInitialValues({});
      now = DateTime(2027, 2, 8, 9);
      final plan = await store();
      await plan.start(30);
      for (var day = 0; day < 8; day++) {
        now = DateTime(2027, 2, 8 + day, 9);
        await plan.markPagesRead([for (var i = 0; i < plan.todayTarget; i++) plan.todayStart + i]);
      }
      now = DateTime(2027, 2, 18, 9);
      return plan;
    }

    test('each day is done, missed, today or ahead, and is kept', () async {
      await late();
      final plan = await store();
      expect(plan.days, [
        ...List.filled(8, KhatmaDay.done), KhatmaDay.missed, KhatmaDay.missed, KhatmaDay.today,
        ...List.filled(19, KhatmaDay.ahead)]);
      expect(plan.daysLate, 2);
      expect(plan.pagesLate, inInclusiveRange(35, 41));
    });

    test('spread over the days left, nothing is late any more', () async {
      final plan = await late();
      await plan.makeUp(inTwoDays: false);
      expect(plan.pagesLate, 0);
      expect(plan.todayTarget, ((604 - plan.pagesRead) / 20).ceil());
      final kept = await store();
      expect(kept.pagesLate, 0);
      expect(kept.days.where((day) => day == KhatmaDay.missed), hasLength(2));
      now = DateTime(2027, 2, 19, 9);
      expect(kept.pagesLate, greaterThan(15));
    });

    test('made up in two days, the plan is even again', () async {
      final plan = await late();
      final missed = plan.pagesLate;
      await plan.makeUp(inTwoDays: true);
      expect(plan.pagesLate, 0);
      expect(plan.isRushing, isTrue);
      expect(plan.todayTarget, closeTo(604 / 30 + missed / 2, 1.5));
      final tomorrow = plan.widgetDays(2)[1]['target']! as int;
      await plan.markPagesRead([for (var i = 0; i < plan.todayTarget; i++) plan.todayStart + i]);
      expect(plan.widgetDays(2)[1]['target']! as int, lessThan(tomorrow));
      now = DateTime(2027, 2, 19, 9);
      final kept = await store();
      expect(kept.pagesLate, 0);
      expect(kept.todayTarget, closeTo(604 / 30 + missed / 2, 1.5));
      await kept.markPagesRead([for (var i = kept.todayTarget; i > 0; i--) kept.todayEnd - i + 1]);
      now = DateTime(2027, 2, 20, 9);
      expect(kept.isRushing, isFalse);
      expect(kept.pagesLate, 0);
      expect(kept.todayTarget, inInclusiveRange(20, 21));
    });

    test('a plan from before the days were written down', () async {
      SharedPreferences.setMockInitialValues({'khatma_plan_v1':
          '{"start":"2027-02-08T09:00:00.000","duration":30,"read":[${[for (var i = 1; i <= 201; i++) i].join(',')}]}'});
      now = DateTime(2027, 2, 18, 9);
      final plan = await store();
      expect(plan.pagesLate, 0);
      expect(plan.days.take(11), [...List.filled(10, KhatmaDay.done), KhatmaDay.today]);
    });

    test('reading ahead leaves no day missed', () async {
      SharedPreferences.setMockInitialValues({});
      now = DateTime(2027, 2, 8, 9);
      final plan = await store();
      await plan.start(30);
      await plan.markPagesRead([for (var i = 1; i <= 90; i++) i]);
      now = DateTime(2027, 2, 11, 9);
      expect(plan.days.take(4), [KhatmaDay.done, KhatmaDay.done, KhatmaDay.done, KhatmaDay.today]);
    });
  });

  test('every supplication has words and a source, none twice', () {
    final all = [for (final section in RamadanDuas.values) ...section.duas];
    expect(all.every((dua) => dua.text.isNotEmpty && dua.source.isNotEmpty), isTrue);
    expect({for (final dua in all) dua.text}, hasLength(all.length));
    expect(umrahPoints.keys, isNot(contains(UmrahPart.tawaf)));
  });

  Future<void> show(WidgetTester tester, Widget page, {Size size = const Size(390, 844), double scale = 1}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true, textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: page,
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('the rounds are counted, taken back, and stay when the app is left', (tester) async {
    SharedPreferences.setMockInitialValues({});
    var now = DateTime(2027, 2, 20, 10);
    Widget page() => UmrahScreen(key: UniqueKey(), clock: () => now);
    final next = find.byKey(const ValueKey('umrah-next')), ring = find.byKey(const ValueKey('umrah-ring'));
    await show(tester, page());
    await tester.tap(next);
    await tester.pumpAndSettle();
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(next, findsNothing);
    for (var i = 0; i < 4; i++) { await tester.tap(ring); await tester.pump(); }
    await tester.tap(find.text('تراجع عن آخر شوط'));
    await tester.pump();
    await show(tester, page());
    expect(find.text('4'), findsOneWidget);
    for (var i = 0; i < 6; i++) { await tester.tap(ring); await tester.pump(); }
    expect(find.text('أتممتها'), findsOneWidget);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('الخطوة 3 من 5'), findsOneWidget);
    // Another day is another Umrah.
    now = DateTime(2027, 2, 22, 10);
    await show(tester, page());
    expect(find.text('الخطوة 1 من 5'), findsOneWidget);
  });

  testWidgets('the zakat of a family, given and taken back', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await show(tester, ZakatScreen(clock: () => _day(28)));
    for (var i = 0; i < 4; i++) { await tester.tap(find.byTooltip('زِد فردًا')); await tester.pump(); }
    expect(find.text('15'), findsOneWidget);
    expect(find.text('آصُع'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('zakat-given')));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(RamadanAlerts.read(prefs).zakatGiven, 1448);
    await tester.tap(find.text('لم أخرجها بعد'));
    await tester.pumpAndSettle();
    expect(RamadanAlerts.read(prefs).zakatGiven, isNull);
    await show(tester, ZakatScreen(key: UniqueKey(), clock: () => DateTime(2026, 12, 30)));
    expect(find.byKey(const ValueKey('zakat-given')), findsNothing);
  });

  testWidgets('a switch of the reminders is kept', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await show(tester, const RamadanAlertsScreen());
    await tester.tap(find.byKey(const ValueKey('ramadan-ليالي العشر')));
    await tester.pumpAndSettle();
    final alerts = RamadanAlerts.read(await SharedPreferences.getInstance());
    expect((alerts.day, alerts.nights, alerts.eid), (true, false, true));
  });

  testWidgets('a time is chosen, kept and not lost with the zakat', (tester) async {
    SharedPreferences.setMockInitialValues({'ramadan_before_sunset': 7});
    await show(tester, const RamadanAlertsScreen());
    expect(find.text('قبل المغرب بـ10 دقائق'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ramadan-time-السحور')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('قبل الفجر بساعة'));
    await tester.pumpAndSettle();
    expect(find.text('قبل الفجر بساعة'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ramadan-time-بقي من وردك')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بعد المغرب'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    await RamadanAlerts.read(prefs).withZakat(1448).write(prefs);
    final alerts = RamadanAlerts.read(prefs);
    expect((alerts.beforeDawn, alerts.beforeSunset, alerts.portionAfter, alerts.zakatGiven),
        (60, 10, PrayerName.maghrib, 1448));
    // Closed with its switch.
    await tester.tap(find.byKey(const ValueKey('ramadan-يومك في رمضان')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ramadan-time-السحور')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('قبل الفجر بساعتين'), findsNothing);
  });

  testWidgets('a journey begun by mistake is begun anew or cancelled', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final plan = await KhatmaStore.load(now: () => _day(5, 9));
    await plan.start(25);
    await plan.markPagesRead([1, 2, 3]);
    plan.dispose();
    Future<void> choose(String option, String sure) async {
      await tester.ensureVisible(find.byKey(const ValueKey('journey-options')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('journey-options')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, sure));
      await tester.pumpAndSettle();
    }
    // A day was missed, so the page asks about it too.
    await show(tester, KhatmaJourneyScreen(clock: () => _day(6, 9)));
    expect(find.byKey(const ValueKey('journey-accept')), findsOneWidget);
    await choose('ابدأ من الصفحة الأولى', 'ابدأ من جديد');
    expect(find.textContaining('قرأت 0'), findsOneWidget);
    expect(find.byKey(const ValueKey('journey-accept')), findsNothing);
    await choose('إلغاء الختمة', 'إلغاء الختمة');
    expect(find.byKey(const ValueKey('journey-start')), findsOneWidget);
    final kept = KhatmaStore.read(await SharedPreferences.getInstance(), now: () => _day(6, 9));
    addTearDown(kept.dispose);
    expect(kept.isActive, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a journey is begun with the month', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await show(tester, KhatmaJourneyScreen(clock: () => _day(5, 9)));
    await tester.tap(find.byKey(const ValueKey('journey-start')));
    await tester.pumpAndSettle();
    expect(find.text('أيامك'), findsOneWidget);
    final plan = KhatmaStore.read(await SharedPreferences.getInstance(), now: () => _day(5, 9));
    addTearDown(plan.dispose);
    expect(plan.duration, _length - 4);
  });

  for (final (size, scale) in const [(Size(320, 568), 1.0), (Size(390, 844), 1.0), (Size(375, 812), 2.0)]) {
    testWidgets('every page holds at $size and text $scale', (tester) async {
      SharedPreferences.setMockInitialValues({'zakat_family': 11});
      for (final page in [
        KhatmaJourneyScreen(clock: () => _day(5)), const DuasScreen(), ZakatScreen(clock: () => _day(5)),
        const RamadanAlertsScreen(), const UmrahQuestionsScreen(),
      ]) {
        await show(tester, page, size: size, scale: scale);
        expect(tester.takeException(), isNull, reason: '$page');
      }
      for (final part in UmrahPart.values) {
        SharedPreferences.setMockInitialValues({'umrah_place_v1':
            ['${part.index}', '3', '3', '${_day(5).millisecondsSinceEpoch}']});
        await show(tester, UmrahScreen(key: UniqueKey(), clock: () => _day(5)), size: size, scale: scale);
        expect(find.text(part.title), findsWidgets);
        expect(tester.takeException(), isNull, reason: '$part');
      }
    });
  }
}
