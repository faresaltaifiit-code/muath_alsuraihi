import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:muath_alsuraihi/features/more/presentation/update_notice.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const title = 'نسخة جديدة من التطبيق';
  final key = GlobalKey<NavigatorState>();
  final day = DateTime(2027, 2, 1);
  final offer = jsonEncode({
    'android': {'version': '1.2.0', 'points': [
      {'sign': 'qibla', 'text': 'القبلة أثبت وأدق'},
      {'sign': 'other', 'text': 'ثانٍ'}, {'text': 'ثالث'}, {'text': 'رابع'},
    ]},
    'ios': {'version': '1.1.1'},
  });
  late int asked;
  late List<Uri> opened;

  setUp(() {
    asked = 0;
    opened = [];
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(appName: 'x', packageName: 'x', version: '1.1.1', buildNumber: '1', buildSignature: '');
  });

  Future<void> open(WidgetTester tester, {String? body, int status = 200, bool free = true, DateTime? now, bool offline = false}) async {
    await tester.pumpWidget(MaterialApp(navigatorKey: key, home: const Scaffold()));
    tellOfUpdate(key.currentState!, free: () => free, now: now ?? day,
        open: (store) async => opened.add(store),
        client: MockClient((_) async {
          asked++;
          if (offline) throw http.ClientException('offline');
          return http.Response.bytes(utf8.encode(body ?? offer), status);
        }));
    await tester.pumpAndSettle();
  }

  test('a later version is told from the same and an earlier one', () {
    for (final (a, b, later) in [
      ('1.1.2', '1.1.1', true), ('1.10.0', '1.9.2', true), ('2', '1.9', true), ('1.2', '1.1.9', true),
      ('1.1.1', '1.1.1', false), ('1.1', '1.1.0', false), ('1.0.9', '1.1.0', false), ('', '1.1.1', false), ('next', '1.1.1', false),
    ]) {
      expect(isLaterVersion(a, b), later, reason: '$a, $b');
    }
  });

  testWidgets('leads to the store, with three lines at most', (tester) async {
    await open(tester);
    expect(find.text(title), findsOneWidget);
    expect(find.byIcon(Icons.explore_outlined), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
    expect(find.text('رابع'), findsNothing);
    await tester.tap(find.text('حدّث الآن'));
    await tester.pumpAndSettle();
    expect(opened.single.host, 'play.google.com');
  });

  testWidgets('later means a week without a word', (tester) async {
    await open(tester);
    await tester.tap(find.text('لاحقًا'));
    await tester.pumpAndSettle();
    expect(find.text(title), findsNothing);
    expect(opened, isEmpty);
    await open(tester, now: day.add(const Duration(days: 6)));
    expect(find.text(title), findsNothing);
    expect(asked, 1);
    await open(tester, now: day.add(const Duration(days: 7)));
    expect(find.text(title), findsOneWidget);
  });

  testWidgets('nobody is disturbed, and is told the next time', (tester) async {
    await open(tester, free: false);
    expect(find.text(title), findsNothing);
    await open(tester);
    expect(find.text(title), findsOneWidget);
  });

  testWidgets('each store has its own version', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await open(tester);
    debugDefaultTargetPlatformOverride = null;
    expect(asked, 1);
    expect(find.text(title), findsNothing);
  });

  testWidgets('whatever fails leaves the app as it is', (tester) async {
    await open(tester, offline: true);
    await open(tester, status: 404);
    for (final body in ['', '[]', '{}', '{"android":5}', '{"android":{}}', '{"android":{"version":"1.2.0","points":[5]}}']) {
      await open(tester, body: body);
    }
    expect(find.text(title), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
