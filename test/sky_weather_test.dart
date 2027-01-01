import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:muath_alsuraihi/core/constants/app_urls.dart';
import 'package:muath_alsuraihi/core/services/sky_weather.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/prayer_sky.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2027, 1, 2, 12);
const _jeddah = (latitude: 21.5, longitude: 39.17);

String _file(int weather, {DateTime? at}) => jsonEncode({
      'at': (at ?? _now).millisecondsSinceEpoch ~/ 1000,
      'places': [[21.43, 39.83, 1], [21.5, 39.17, weather], [24.67, 46.69, 3]],
    });

void main() {
  test('the city finds its own weather, and no other is taken for it', () {
    final report = SkyReport.read(_file(2))!;
    expect(report.over(_jeddah, _now), SkyWeather.rain);
    expect(report.over((latitude: 21.44, longitude: 39.80), _now), SkyWeather.cloud);
    expect(report.over((latitude: 28.4, longitude: 36.5), _now), SkyWeather.clear);
    expect(report.over(null, _now), SkyWeather.clear);
  });

  test('an old file says nothing, and neither does a broken one', () {
    final report = SkyReport.read(_file(2))!;
    expect(report.over(_jeddah, _now.add(const Duration(minutes: 99))), SkyWeather.rain);
    expect(report.over(_jeddah, _now.add(const Duration(minutes: 101))), SkyWeather.clear);
    expect(SkyReport.read(_file(9))!.over(_jeddah, _now), SkyWeather.clear);
    for (final broken in [null, '', '{}', '[]', '{"at":1,"places":[[1,2]]}']) {
      expect(SkyReport.read(broken), isNull);
    }
  });

  test('it asks for the one file of everyone, and keeps what it had when that fails', () async {
    SharedPreferences.setMockInitialValues({});
    final asked = <http.Request>[];
    var answer = http.Response(_file(4), 200);
    final keeper = SkyWeatherKeeper(client: MockClient((request) async {
      asked.add(request);
      return answer;
    }));
    expect(await keeper.refresh(), isTrue);
    expect(keeper.value!.over(_jeddah, _now), SkyWeather.dust);
    // Nothing of the place goes with it.
    expect('${asked.single.url}', AppUrls.weatherUrl);
    expect(asked.single.url.hasQuery, isFalse);
    expect(asked.single.body, isEmpty);
    answer = http.Response('no', 500);
    expect(await keeper.refresh(), isFalse);
    answer = http.Response('<html>', 200);
    expect(await keeper.refresh(), isFalse);
    expect(keeper.value!.over(_jeddah, _now), SkyWeather.dust);
  });

  testWidgets('every weather is drawn in every sky, and changes while it is open', (tester) async {
    addTearDown(() => skyWeather.value = null);
    for (final sky in PrayerSky.values) {
      await tester.pumpWidget(Directionality(textDirection: TextDirection.rtl, child: Center(child: SizedBox(
          width: 390, height: 430, child: PrayerSkyView(sky: sky, ground: 370, clear: 140, place: _jeddah, now: _now)))));
      for (var weather = 0; weather < 5; weather++) {
        skyWeather.value = SkyReport.read(_file(weather));
        await tester.pump();
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(seconds: 3));
        }
        expect(tester.takeException(), isNull);
      }
    }
    await tester.pumpWidget(const SizedBox());
  });
}
