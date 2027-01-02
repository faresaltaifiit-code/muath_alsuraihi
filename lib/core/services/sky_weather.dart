import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/app_urls.dart';
import '../utils/ready_preferences.dart';

/// What the sky over a city is like, in the order of the file.
enum SkyWeather { clear, cloud, rain, storm, dust }

/// The weather of all the places, as one file that is the same for everyone.
/// The city is looked for here on the phone, so nobody is told where it is.
class SkyReport {
  const SkyReport(this.at, this.places, [this.wind = const []]);

  final DateTime at;

  /// How strong the wind is over each of the [places]: 0 calm, 1 light, 2 such
  /// as carries leaves. Empty in a file that does not tell of it.
  final List<int> wind;
  final List<({double latitude, double longitude, SkyWeather weather})> places;

  /// It is written every half hour. An old one says nothing of the sky now.
  static const _lasts = Duration(minutes: 100);

  /// A place further than this has a sky of its own.
  static const _near = 45.0;

  static SkyReport? read(String? text) {
    if (text == null) return null;
    try {
      final file = jsonDecode(text) as Map<String, dynamic>;
      return SkyReport(DateTime.fromMillisecondsSinceEpoch((file['at'] as int) * 1000), [
        for (final [num latitude, num longitude, int weather] in (file['places'] as List).cast<List<dynamic>>())
          (
            latitude: latitude.toDouble(),
            longitude: longitude.toDouble(),
            weather: SkyWeather.values.elementAtOrNull(weather) ?? SkyWeather.clear,
          ),
      ], [if (file['wind'] case final List<dynamic> wind) for (final strong in wind) strong is int ? strong.clamp(0, 2) : 0]);
    } catch (_) {
      return null;
    }
  }

  SkyWeather over(({double latitude, double longitude})? city, DateTime now) =>
      places.elementAtOrNull(_nearest(city, now))?.weather ?? SkyWeather.clear;

  int windOver(({double latitude, double longitude})? city, DateTime now) =>
      wind.elementAtOrNull(_nearest(city, now)) ?? 0;

  /// Which of the [places] the city is at, past the last where it is at none.
  int _nearest(({double latitude, double longitude})? city, DateTime now) {
    var best = places.length, least = _near;
    if (city == null || now.difference(at).abs() > _lasts) return best;
    for (final (index, place) in places.indexed) {
      final up = (place.latitude - city.latitude) * 111;
      final across = (place.longitude - city.longitude) * 111 * math.cos(city.latitude * math.pi / 180);
      final far = math.sqrt(up * up + across * across);
      if (far < least) {
        least = far;
        best = index;
      }
    }
    return best;
  }
}

final skyWeather = SkyWeatherKeeper();

/// Keeps the last report, and brings a new one while the app is open. Without
/// the net the sky stays as the hour has it.
class SkyWeatherKeeper extends ValueNotifier<SkyReport?> with WidgetsBindingObserver {
  SkyWeatherKeeper({http.Client? client}) : _client = client, super(null);

  final http.Client? _client;
  static const _key = 'sky_weather_v1', _every = Duration(minutes: 20), _again = Duration(minutes: 3);
  Timer? _timer;

  void start() {
    if (_timer != null) return;
    value = SkyReport.read(readyPreferences?.getString(_key));
    WidgetsBinding.instance.addObserver(this);
    _wake();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _wake();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  /// Asks when the one at hand is old, and sets the next time.
  Future<void> _wake() async {
    _timer?.cancel();
    final asked = _asked;
    final wait = asked == null ? Duration.zero : _every - DateTime.now().difference(asked);
    final got = wait <= Duration.zero ? await refresh() : true;
    _timer?.cancel();
    _timer = Timer(got ? (wait > Duration.zero ? wait : _every) : _again, _wake);
  }

  DateTime? _asked;

  /// Whether a report was brought.
  Future<bool> refresh() async {
    final client = _client ?? http.Client();
    try {
      final answer = await client.get(Uri.parse(AppUrls.weatherUrl)).timeout(const Duration(seconds: 10));
      if (answer.statusCode != 200) return false;
      final text = utf8.decode(answer.bodyBytes);
      final report = SkyReport.read(text);
      if (report == null) return false;
      _asked = DateTime.now();
      value = report;
      await (await SharedPreferences.getInstance()).setString(_key, text);
      return true;
    } catch (_) {
      return false;
    } finally {
      if (_client == null) client.close();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
