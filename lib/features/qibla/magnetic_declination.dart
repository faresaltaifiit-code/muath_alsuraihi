import 'dart:math' as math;

/// Degrees from true north to magnetic north (positive towards the east).
double magneticDeclination(double latitude, double longitude, DateTime when) =>
    earthField(latitude, longitude, when).declination;

/// The magnetic field of the earth: where its north is from the true one, in
/// degrees, and how strong it is along the ground and downwards, in microtesla.
///
/// Uses the public World Magnetic Model 2025 of NOAA/BGS at sea level, valid
/// from 2025 to 2030. It drifts slowly after that.
({double declination, double level, double down}) earthField(double latitude, double longitude, DateTime when) {
  const radians = math.pi / 180;
  final start = DateTime.utc(when.year), end = DateTime.utc(when.year + 1);
  final years = when.year - 2025 +
      when.difference(start).inMinutes / end.difference(start).inMinutes;

  // Geodetic to geocentric latitude on the WGS84 ellipsoid.
  final phi = latitude.clamp(-89.99, 89.99) * radians;
  const a = 6378.137, b = 6356.7523142, reference = 6371.2;
  const e2 = 1 - (b * b) / (a * a);
  final normal = a / math.sqrt(1 - e2 * math.sin(phi) * math.sin(phi));
  final p = normal * math.cos(phi), z = normal * (1 - e2) * math.sin(phi);
  final radius = math.sqrt(p * p + z * z);
  final sine = z / radius, cosine = p / radius;
  final lambda = longitude * radians;

  // Schmidt semi-normalised Legendre functions and their slopes.
  final legendre = List.generate(13, (_) => List.filled(13, 0.0));
  final slope = List.generate(13, (_) => List.filled(13, 0.0));
  legendre[0][0] = 1;
  var north = 0.0, east = 0.0, down = 0.0, row = 0;
  for (var n = 1; n <= 12; n++) {
    final scale = math.pow(reference / radius, n + 2).toDouble();
    for (var m = 0; m <= n; m++, row += 4) {
      if (n == m) {
        final k = n == 1 ? 1.0 : math.sqrt((2 * n - 1) / (2 * n));
        legendre[n][n] = k * cosine * legendre[n - 1][n - 1];
        slope[n][n] = k *
            (cosine * slope[n - 1][n - 1] - sine * legendre[n - 1][n - 1]);
      } else {
        final k = math.sqrt(n * n - m * m);
        final back = n < 2 ? 0.0 : math.sqrt(math.max(0, (n - 1) * (n - 1) - m * m));
        final p2 = n < 2 ? 0.0 : legendre[n - 2][m];
        final d2 = n < 2 ? 0.0 : slope[n - 2][m];
        legendre[n][m] =
            ((2 * n - 1) * sine * legendre[n - 1][m] - back * p2) / k;
        slope[n][m] = ((2 * n - 1) *
                    (sine * slope[n - 1][m] + cosine * legendre[n - 1][m]) -
                back * d2) /
            k;
      }
      final g = _wmm2025[row] + years * _wmm2025[row + 2];
      final h = _wmm2025[row + 1] + years * _wmm2025[row + 3];
      final cos = math.cos(m * lambda), sin = math.sin(m * lambda);
      north -= scale * (g * cos + h * sin) * slope[n][m];
      east += scale * m * (g * sin - h * cos) * legendre[n][m] / cosine;
      down -= scale * (n + 1) * (g * cos + h * sin) * legendre[n][m];
    }
  }
  final tilt = math.atan2(z, p) - phi;
  final x = north * math.cos(tilt) - down * math.sin(tilt);
  return (
    declination: math.atan2(east, x) / radians,
    level: math.sqrt(x * x + east * east) / 1000,
    down: (north * math.sin(tilt) + down * math.cos(tilt)) / 1000,
  );
}

// g, h, yearly change of g, yearly change of h. The comment is degree,order.
const _wmm2025 = <double>[
  -29351.8, 0.0, 12.0, 0.0, // 1,0
  -1410.8, 4545.4, 9.7, -21.5, // 1,1
  -2556.6, 0.0, -11.6, 0.0, // 2,0
  2951.1, -3133.6, -5.2, -27.7, // 2,1
  1649.3, -815.1, -8.0, -12.1, // 2,2
  1361.0, 0.0, -1.3, 0.0, // 3,0
  -2404.1, -56.6, -4.2, 4.0, // 3,1
  1243.8, 237.5, 0.4, -0.3, // 3,2
  453.6, -549.5, -15.6, -4.1, // 3,3
  895.0, 0.0, -1.6, 0.0, // 4,0
  799.5, 278.6, -2.4, -1.1, // 4,1
  55.7, -133.9, -6.0, 4.1, // 4,2
  -281.1, 212.0, 5.6, 1.6, // 4,3
  12.1, -375.6, -7.0, -4.4, // 4,4
  -233.2, 0.0, 0.6, 0.0, // 5,0
  368.9, 45.4, 1.4, -0.5, // 5,1
  187.2, 220.2, 0.0, 2.2, // 5,2
  -138.7, -122.9, 0.6, 0.4, // 5,3
  -142.0, 43.0, 2.2, 1.7, // 5,4
  20.9, 106.1, 0.9, 1.9, // 5,5
  64.4, 0.0, -0.2, 0.0, // 6,0
  63.8, -18.4, -0.4, 0.3, // 6,1
  76.9, 16.8, 0.9, -1.6, // 6,2
  -115.7, 48.8, 1.2, -0.4, // 6,3
  -40.9, -59.8, -0.9, 0.9, // 6,4
  14.9, 10.9, 0.3, 0.7, // 6,5
  -60.7, 72.7, 0.9, 0.9, // 6,6
  79.5, 0.0, -0.0, 0.0, // 7,0
  -77.0, -48.9, -0.1, 0.6, // 7,1
  -8.8, -14.4, -0.1, 0.5, // 7,2
  59.3, -1.0, 0.5, -0.8, // 7,3
  15.8, 23.4, -0.1, 0.0, // 7,4
  2.5, -7.4, -0.8, -1.0, // 7,5
  -11.1, -25.1, -0.8, 0.6, // 7,6
  14.2, -2.3, 0.8, -0.2, // 7,7
  23.2, 0.0, -0.1, 0.0, // 8,0
  10.8, 7.1, 0.2, -0.2, // 8,1
  -17.5, -12.6, 0.0, 0.5, // 8,2
  2.0, 11.4, 0.5, -0.4, // 8,3
  -21.7, -9.7, -0.1, 0.4, // 8,4
  16.9, 12.7, 0.3, -0.5, // 8,5
  15.0, 0.7, 0.2, -0.6, // 8,6
  -16.8, -5.2, -0.0, 0.3, // 8,7
  0.9, 3.9, 0.2, 0.2, // 8,8
  4.6, 0.0, -0.0, 0.0, // 9,0
  7.8, -24.8, -0.1, -0.3, // 9,1
  3.0, 12.2, 0.1, 0.3, // 9,2
  -0.2, 8.3, 0.3, -0.3, // 9,3
  -2.5, -3.3, -0.3, 0.3, // 9,4
  -13.1, -5.2, 0.0, 0.2, // 9,5
  2.4, 7.2, 0.3, -0.1, // 9,6
  8.6, -0.6, -0.1, -0.2, // 9,7
  -8.7, 0.8, 0.1, 0.4, // 9,8
  -12.9, 10.0, -0.1, 0.1, // 9,9
  -1.3, 0.0, 0.1, 0.0, // 10,0
  -6.4, 3.3, 0.0, 0.0, // 10,1
  0.2, 0.0, 0.1, -0.0, // 10,2
  2.0, 2.4, 0.1, -0.2, // 10,3
  -1.0, 5.3, -0.0, 0.1, // 10,4
  -0.6, -9.1, -0.3, -0.1, // 10,5
  -0.9, 0.4, 0.0, 0.1, // 10,6
  1.5, -4.2, -0.1, 0.0, // 10,7
  0.9, -3.8, -0.1, -0.1, // 10,8
  -2.7, 0.9, -0.0, 0.2, // 10,9
  -3.9, -9.1, -0.0, -0.0, // 10,10
  2.9, 0.0, 0.0, 0.0, // 11,0
  -1.5, 0.0, -0.0, -0.0, // 11,1
  -2.5, 2.9, 0.0, 0.1, // 11,2
  2.4, -0.6, 0.0, -0.0, // 11,3
  -0.6, 0.2, 0.0, 0.1, // 11,4
  -0.1, 0.5, -0.1, -0.0, // 11,5
  -0.6, -0.3, 0.0, -0.0, // 11,6
  -0.1, -1.2, -0.0, 0.1, // 11,7
  1.1, -1.7, -0.1, -0.0, // 11,8
  -1.0, -2.9, -0.1, 0.0, // 11,9
  -0.2, -1.8, -0.1, 0.0, // 11,10
  2.6, -2.3, -0.1, 0.0, // 11,11
  -2.0, 0.0, 0.0, 0.0, // 12,0
  -0.2, -1.3, 0.0, -0.0, // 12,1
  0.3, 0.7, -0.0, 0.0, // 12,2
  1.2, 1.0, -0.0, -0.1, // 12,3
  -1.3, -1.4, -0.0, 0.1, // 12,4
  0.6, -0.0, -0.0, -0.0, // 12,5
  0.6, 0.6, 0.1, -0.0, // 12,6
  0.5, -0.1, -0.0, -0.0, // 12,7
  -0.1, 0.8, 0.0, 0.0, // 12,8
  -0.4, 0.1, 0.0, -0.0, // 12,9
  -0.2, -1.0, -0.1, -0.0, // 12,10
  -1.3, 0.1, -0.0, 0.0, // 12,11
  -0.7, 0.2, -0.1, -0.1, // 12,12
];
