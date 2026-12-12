import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/qibla/qibla_screen.dart';

void main() {
  test('great-circle direction and relative heading wrap correctly', () {
    expect(qiblaBearing(24.7136, 46.6753), closeTo(243, 2));
    expect(qiblaBearing(51.5074, -0.1278), closeTo(119, 2));
    expect(qiblaRelativeAngle(2, 358), closeTo(4, 0.001));
    expect(qiblaRelativeAngle(358, 2), closeTo(-4, 0.001));
    expect(() => qiblaBearing(91, 0), throwsArgumentError);
    expect(() => qiblaBearing(21.422487, 39.826206), throwsStateError);
  });
}
