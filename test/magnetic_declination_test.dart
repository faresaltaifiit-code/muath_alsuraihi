import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/qibla/magnetic_declination.dart';
import 'package:muath_alsuraihi/features/qibla/qibla_screen.dart';

void main() {
  // Rows of the official WMM2025 test file below 40 km, away from the poles:
  // year, height, latitude, longitude, declination.
  const official = <(double, double, double, double, double)>[
    (2025.0, 39, -59, -8, -15.75),
    (2025.0, 3, -50, -103, 27.96),
    (2025.0, 18, 0, 21, 1.29),
    (2025.5, 6, -36, -137, 20.28),
    (2025.5, 8, -52, -75, 14.91),
    (2025.5, 22, -37, 140, 9.28),
    (2025.5, 40, -12, -129, 10.76),
    (2026.0, 33, -3, -147, 9.71),
    (2026.0, 34, -19, 43, -14.98),
    (2026.5, 14, 0, 80, -3.10),
    (2026.5, 12, 33, -145, 11.96),
    (2026.5, 14, -33, -114, 18.12),
    (2026.5, 19, 29, 66, 2.24),
    (2027.0, 12, -63, 178, 57.87),
    (2027.0, 38, 27, -169, 8.48),
    (2027.5, 8, 62, 53, 19.39),
    (2027.5, 34, -29, -107, 15.64),
    (2027.5, 0, -13, -59, -17.49),
    (2028.0, 30, -36, -64, -4.65),
    (2028.0, 21, 6, -32, -14.34),
    (2028.0, 11, -22, -21, -23.24),
    (2028.5, 28, 54, -120, 15.43),
    (2028.5, 39, -65, -88, 29.45),
    (2028.5, 27, -23, 81, -13.27),
    (2028.5, 11, 34, 0, 1.57),
    (2029.0, 19, 46, -22, -5.65),
    (2029.5, 31, 13, -132, 9.04),
    (2029.5, 26, -65, 55, -63.48),
    (2029.5, 18, 9, -172, 9.24),
    (2029.5, 33, 17, 5, 0.89),
  ];
  test('declination matches the official WMM2025 test values', () {
    expect(official, isNotEmpty);
    for (final (year, height, latitude, longitude, expected) in official) {
      final start = DateTime.utc(year.floor()), end = DateTime.utc(year.floor() + 1);
      final when = start.add(Duration(
          minutes: ((year - year.floor()) * end.difference(start).inMinutes).round()));
      expect(magneticDeclination(latitude, longitude, when), closeTo(expected, height == 0 ? 0.02 : 0.2),
          reason: '$year $latitude $longitude');
    }
  });

  test('a magnetic heading is corrected and a true one is left alone', () {
    Map<String, Object> event(double heading, {bool magnetic = false, double accuracy = 10}) =>
        {'ready': true, 'heading': heading, 'accuracy': accuracy, 'magnetic': magnetic};
    expect(qiblaTrueHeading(event(100), 4), 100);
    expect(qiblaTrueHeading(event(100, magnetic: true), 4), 104);
    expect(qiblaTrueHeading(event(358, magnetic: true), 4), closeTo(2, 1e-9));
    expect(qiblaTrueHeading(event(2, magnetic: true), -4), closeTo(358, 1e-9));
    expect(qiblaTrueHeading(event(100, accuracy: -1), 4), isNull);
    expect(qiblaTrueHeading({'ready': false, 'accuracy': -1.0}, 4), isNull);
    expect(qiblaTrueHeading({'ready': true, 'heading': double.nan, 'accuracy': 5}, 4), isNull);
  });
}
