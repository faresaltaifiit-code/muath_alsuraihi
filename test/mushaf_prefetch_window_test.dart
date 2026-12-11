import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_prefetch_window.dart';

void main() {
  test('prefetch adapts to measured download speed within bounds', () {
    const elapsed = Duration(seconds: 1);
    expect(mushafPrefetchWindow(0, Duration.zero), 6);
    expect(mushafPrefetchWindow(50000, elapsed), 2);
    expect(mushafPrefetchWindow(200000, elapsed), 4);
    expect(mushafPrefetchWindow(500000, elapsed), 6);
    expect(mushafPrefetchWindow(1500000, elapsed), 8);
    expect(mushafPrefetchWindow(3000000, elapsed), 10);
  });
}
