import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('fit layouts leave one Flutter footer and preserve artwork slots', () {
    final native = File('packages/mushaf_vector_view/ios/Classes/Mushaf225Layout.swift').readAsStringSync();
    final bounds = File('lib/features/mushaf/data/mushaf_safe_fit_bounds.dart').readAsStringSync();
    final layouts = RegExp(r'^\s*(\d+): Mushaf225Layout\(.*footer: \[(.*?)\]\),', multiLine: true)
        .allMatches(native).toList();
    expect(layouts.length, 252);
    final layoutIds = <int>{};
    for (final layout in layouts) {
      layoutIds.add(int.parse(layout.group(1)!));
      final ys = RegExp(r'y: ([0-9.]+)').allMatches(layout.group(2)!).map((m) => double.parse(m.group(1)!)).toList();
      expect(ys.length, greaterThanOrEqualTo(2));
      expect(ys.last, inInclusiveRange(32.0, 34.0));
    }
    final pages = RegExp(r'(\d+): Rect.fromLTRB\(([^)]+)\)').allMatches(bounds).toList();
    expect(pages.length, 604);
    for (final page in pages) {
      if (!layoutIds.contains(int.parse(page.group(1)!))) {
        expect(double.parse(page.group(2)!.split(',')[1]), greaterThan(60));
      }
    }
    expect(native, contains('if i == layout.footer.count - 1 { continue }'));
  });
}
