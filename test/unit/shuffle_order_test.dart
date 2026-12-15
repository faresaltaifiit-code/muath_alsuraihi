import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/shuffle_order.dart';

void main() {
  final items = [for (var i = 1; i <= 114; i++) 'surah_$i'];

  test('hears every recitation once before repeating any', () {
    for (var seed = 0; seed < 50; seed++) {
      final order = RecitationShuffle(random: Random(seed))..start(items, 'surah_18');
      final heard = ['surah_18'];
      for (var i = 0; i < 113; i++) {
        final next = order.upcoming.first;
        order.moveTo(next);
        heard.add(next);
      }
      expect(heard.toSet(), hasLength(114));
      // The next round starts by itself and never repeats the last one heard.
      expect(order.upcoming, hasLength(114));
      expect(order.upcoming.first, isNot(heard.last));
    }
  });

  test('previous returns to what was actually heard, then continues', () {
    final order = RecitationShuffle(random: Random(1))..start(items, 'surah_1');
    expect(order.previous, isNull);
    final second = order.upcoming.first;
    order.moveTo(second);
    final third = order.upcoming.first;
    order.moveTo(third);
    expect(order.previous, second);
    order.stepBack();
    expect(order.previous, 'surah_1');
    expect(order.upcoming.first, third);
  });

  test('a chosen recitation joins the order and is not repeated later', () {
    final order = RecitationShuffle(random: Random(2))..start(items, 'surah_1');
    final chosen = order.upcoming[40];
    order.moveTo(chosen);
    expect(order.previous, 'surah_1');
    expect(order.upcoming, isNot(contains(chosen)));
    expect(order.upcoming, hasLength(112));
  });

  test('one recitation and unknown items are safe', () {
    final order = RecitationShuffle()..start(['only'], 'only');
    expect(order.upcoming, isEmpty);
    order.moveTo('missing');
    expect(order.previous, isNull);
    expect(order.covers(['only']), isTrue);
    expect(order.covers(['only', 'other']), isFalse);
  });
}
