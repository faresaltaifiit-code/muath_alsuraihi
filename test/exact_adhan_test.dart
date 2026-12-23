import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/prayer_notifications_service.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/exact_adhan.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('dexterous.com/flutter/local_notifications');

void main() {
  late bool allowed, allows;
  late List<String> calls;

  setUp(() {
    allowed = false;
    allows = true;
    calls = [];
    SharedPreferences.setMockInitialValues({});
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'initialize' => true,
        'canScheduleExactNotifications' => allowed,
        'requestExactAlarmsPermission' => allowed = allows,
        'pendingNotificationRequests' => <Object>[],
        _ => null,
      };
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, null));

  Future<void> open(WidgetTester tester, Widget child, {Size? size}) async {
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      builder: (_, app) =>
          Directionality(textDirection: TextDirection.rtl, child: app!),
      home: Scaffold(body: child),
    ));
    await tester.pumpAndSettle();
  }

  Widget button() => Builder(
        builder: (context) => TextButton(
          onPressed: () => askForExactAdhan(context),
          child: const Text('open'),
        ),
      );

  test('Google Play: only the permission that is not for alarm clocks', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, isNot(contains('android.permission.USE_EXACT_ALARM')));
    expect(
      manifest,
      contains('<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" />'),
    );
  });

  testWidgets('a phone that allows it is never asked', (tester) async {
    allowed = true;
    await open(tester, Column(children: [button(), const ExactAdhanTile()]));
    expect(find.text('الأذان في وقته بالضبط'), findsNothing);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('السماح'), findsNothing);
    expect(calls, isNot(contains('requestExactAlarmsPermission')));
  });

  testWidgets('yes opens the setting, then schedules again', (tester) async {
    await open(tester, button());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('السماح'));
    await tester.pumpAndSettle();
    final asked = calls.indexOf('requestExactAlarmsPermission');
    expect(asked, isNonNegative);
    expect(calls.sublist(asked), contains('pendingNotificationRequests'));
  });

  testWidgets('later leaves the phone as it is', (tester) async {
    await open(tester, button());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('لاحقًا'));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('requestExactAlarmsPermission')));
    expect(find.text('السماح'), findsNothing);
  });

  testWidgets('the row leaves once it is allowed, stays when refused',
      (tester) async {
    allows = false;
    await open(tester, const ExactAdhanTile());
    final row = find.text('الأذان في وقته بالضبط');
    Future<void> allow() async {
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tap(find.text('السماح'));
      await tester.pumpAndSettle();
      // Coming back from the settings of the phone.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
    }

    await allow();
    expect(row, findsOneWidget);
    allows = true;
    await allow();
    expect(row, findsNothing);
  });

  testWidgets('allowing it in the settings of the phone removes the row',
      (tester) async {
    await open(tester, const ExactAdhanTile());
    expect(find.text('الأذان في وقته بالضبط'), findsOneWidget);
    allowed = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('الأذان في وقته بالضبط'), findsNothing);
  });

  testWidgets('everything fits a small phone', (tester) async {
    await open(tester, button(), size: const Size(320, 568));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getBottomLeft(find.text('لاحقًا')).dy, lessThan(568));
    expect(tester.getTopLeft(find.text('الأذان في وقته بالضبط').first).dy, isNonNegative);
  });

  test('without Android the question does not exist', () async {
    IOSFlutterLocalNotificationsPlugin.registerWith();
    expect(await prayerNotificationsService.needsExactPermission(), isFalse);
  });
}
