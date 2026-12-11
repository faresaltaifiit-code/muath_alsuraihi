import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/welcome/presentation/opening_splash.dart';

void main() {
  testWidgets('shows on opening and background return without rebuilding child', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body:
      OpeningSplash(child: Text('reader')))));
    expect(find.text('reader'), findsOneWidget);
    expect(find.text('تلاوات القارئ معاذ السريحي'), findsOneWidget);
    expect(find.text('﴿لِتَقْرَأَهُ'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 4500));
    await tester.pump();
    expect(find.text('تلاوات القارئ معاذ السريحي'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('تلاوات القارئ معاذ السريحي'), findsOneWidget);
    expect(find.text('reader'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 4500));
    await tester.pump();
    expect(find.text('تلاوات القارئ معاذ السريحي'), findsNothing);
  });
}
