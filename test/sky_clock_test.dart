import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/prayer_sky.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/sky_clock.dart';

import 'app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);
  DateTime at(int hour, [int minute = 0, int day = 26]) => DateTime.utc(2026, 12, day, hour, minute);
  List<DateTime> timesOf(int day) => [at(5, 38, day), at(6, 58, day), at(12, 24, day),
    at(15, 28, day), at(17, 49, day), at(19, 19, day)];
  final times = timesOf(26);

  test('the sun goes from the sunrise to maghrib, the moon from maghrib to the sunrise', () {
    var way = skyWayAt(at(6, 58), times)!;
    expect((way.day, way.gone), (true, 0.0));
    way = skyWayAt(at(12, 24), times)!;
    expect(way.day, isTrue);
    expect(way.gone, closeTo(.5, .01));
    expect(way.adhans.first, way.gone, reason: 'the sun stands on the star of dhuhr at its adhan');
    way = skyWayAt(at(15, 28), times)!;
    expect(way.adhans.last, way.gone);
    expect(skyWayAt(at(17, 48), times)!.gone, greaterThan(.99));
    way = skyWayAt(at(17, 49), times)!;
    expect((way.day, way.gone), (false, 0.0));
    way = skyWayAt(at(19, 19), times)!;
    expect(way.adhans.first, way.gone);
    way = skyWayAt(at(5, 38), times)!;
    expect(way.day, isFalse);
    expect(way.adhans.last, way.gone);
    expect(skyWayAt(at(6, 57), times)!.gone, greaterThan(.99));
  });

  test('the moon does not jump at midnight or when the times of tomorrow come', () {
    final before = skyWayAt(at(23, 59), times)!, after = skyWayAt(at(0, 0, 27), timesOf(27))!;
    expect(after.gone - before.gone, inInclusiveRange(0, .002));
    final tomorrow = skyWayAt(at(23, 59), timesOf(27))!;
    expect(tomorrow.day, isFalse);
    expect(tomorrow.gone, closeTo(before.gone, .002));
  });

  test('without a sunrise or without times there is no sun and no moon', () {
    expect(skyWayAt(at(12), List.filled(6, null)), isNull);
    expect(skyWayAt(at(12), <DateTime?>[...times]..[1] = null), isNull);
  });

  test('the clock has its place between the dates and the mosque', () {
    for (final (clear, sky) in [(108.0, 56.0), (108.0, 62.0), (135.0, 150.0), (147.0, 240.0)]) {
      final place = skyClockPlace(390, clear + sky, clear);
      expect(place.top, greaterThan(clear));
      expect(place.height, greaterThan(24));
      expect(place.top + place.height, lessThan(clear + sky));
      expect(place.x - place.height / SkyClock.tall * SkyClock.reach, greaterThanOrEqualTo(3.9));
    }
  });

  Widget clock(DateTime now, {bool still = false, List<DateTime?>? of}) => MediaQuery(
        data: MediaQueryData(disableAnimations: still, textScaler: const TextScaler.linear(2)),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Center(child: SkyClock(now: now, times: of ?? times, size: 60)),
        ),
      );
  CustomPainter hands(WidgetTester tester) => tester
      .widget<CustomPaint>(find.byKey(const ValueKey('sky-clock-hands'))).painter!;

  testWidgets('the hands follow the time, and the sun gives way to the moon', (tester) async {
    await tester.pumpWidget(clock(at(17, 48)));
    expect(find.byKey(const ValueKey(true)), findsOneWidget);
    final old = hands(tester);
    await tester.pumpWidget(clock(at(17, 48).add(const Duration(seconds: 1))));
    expect(hands(tester).shouldRepaint(old), isTrue);
    final same = hands(tester);
    await tester.pumpWidget(clock(at(17, 48).add(const Duration(seconds: 1))));
    expect(hands(tester).shouldRepaint(same), isFalse);

    await tester.pumpWidget(clock(at(17, 49)));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey(true)), findsOneWidget, reason: 'one fades into the other');
    expect(find.byKey(const ValueKey(false)), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(true)), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('it changes at once for who asked for less motion, and stands without times', (tester) async {
    await tester.pumpWidget(clock(at(17, 48), still: true));
    await tester.pumpWidget(clock(at(17, 49), still: true));
    await tester.pump();
    expect(find.byKey(const ValueKey(true)), findsNothing);
    await tester.pumpWidget(clock(at(17, 49), of: List.filled(6, null)));
    expect(find.byKey(const ValueKey('sky-clock-hands')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
