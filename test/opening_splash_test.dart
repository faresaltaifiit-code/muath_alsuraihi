import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/welcome/presentation/opening_splash.dart';

void main() {
  testWidgets('shows on opening and background return without rebuilding child', (tester) async {
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => OpeningSplash(child: child!),
      home: const Scaffold(body: Text('reader'))));
    expect(find.text('reader'), findsOneWidget);
    expect(find.text('تلاوات القارئ معاذ السريحي'), findsOneWidget);
    expect(find.text('﴿لِتَقْرَأَهُ'), findsOneWidget);
    expect(find.text('تخطي'), findsOneWidget);
    final wordContext = tester.element(find.text('﴿لِتَقْرَأَهُ'));
    final nameContext = tester.element(find.text('تلاوات القارئ معاذ السريحي'));
    expect(DefaultTextStyle.of(wordContext).style.decoration, isNot(TextDecoration.underline));
    expect(DefaultTextStyle.of(nameContext).style.decoration, isNot(TextDecoration.underline));
    expect(Material.maybeOf(wordContext), isNotNull);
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
  testWidgets('skip dismisses splash without rebuilding its child', (tester) async {
    await tester.pumpWidget(MaterialApp(builder: (context, child) => OpeningSplash(child: child!),
      home: const Scaffold(body: Text('reader'))));
    await tester.tap(find.text('تخطي'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('تخطي'), findsNothing);
    expect(find.text('reader'), findsOneWidget);
  });
}
