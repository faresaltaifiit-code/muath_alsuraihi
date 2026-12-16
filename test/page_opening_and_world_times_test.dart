import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:muath_alsuraihi/core/services/prayer_times_service.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_remote_store.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_remote_page.dart';

void main() {
  test('prayer times use the method of the country and its own time zone', () async {
    late Uri asked;
    final service = PrayerTimesService(client: MockClient((request) async {
      asked = request.url;
      String at(String time) => '2027-06-21T$time:00+01:00';
      return http.Response(jsonEncode({'data': [{
        'timings': {
          'Fajr': at('02:31'), 'Sunrise': at('04:43'), 'Dhuhr': at('13:02'),
          'Asr': at('17:25'), 'Maghrib': at('21:22'), 'Isha': at('23:27'),
        },
        'date': {'gregorian': {'date': '21-06-2027'}},
      }]}), 200);
    }));
    final day = (await service.fetchMonth(year: 2027, month: 6, latitude: 51.5074, longitude: -0.1278)).single;
    expect(asked.queryParameters.containsKey('method'), isFalse);
    expect(asked.queryParameters['latitude'], '51.51');
    expect(day.timeFor(PrayerName.isha).toUtc(), DateTime.utc(2027, 6, 21, 22, 27));
  });

  test('a page is ready at once only after its content was checked', () async {
    final folder = await Directory.systemTemp.createTemp('mushaf-ready');
    addTearDown(() => folder.delete(recursive: true));
    final packed = await File('assets/mushaf-vector/001.aiz').readAsBytes();
    var downloads = 0;
    final store = MushafRemoteStore(directory: () async => folder,
        fetch: (_, __) async { downloads++; return packed; });
    expect(store.readyFile(1), isNull);
    final file = await store.pageFile(1);
    expect(store.readyFile(1)?.path, file.path);
    await file.delete();
    expect(store.readyFile(1), isNull);
    await store.pageFile(1);
    expect(downloads, 2);
  });

  testWidgets('a page that opens quickly never shows a loading indicator', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MushafPageWaiting()));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
