import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/welcome/presentation/opening_splash.dart';

void main() {
  testWidgets('shows on cold start only without rebuilding child', (tester) async {
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => OpeningSplash(child: child!),
      home: const Scaffold(body: Text('reader'))));
    expect(find.text('reader'), findsOneWidget);
    expect(find.text('مُعين المسلم'), findsOneWidget);
    expect(find.text('رفيقك في الطاعة'), findsOneWidget);
    expect(find.textContaining('سورة الفاتحة'), findsNothing);
    expect(find.textContaining('﴿'), findsNothing);
    expect(
      tester.widget<Text>(find.text('مُعين المسلم')).style!.fontSize,
      greaterThan(tester.widget<Text>(find.text('رفيقك في الطاعة')).style!.fontSize! * 2));
    expect(find.byWidgetPredicate((w) => w is AnnotatedRegion<SystemUiOverlayStyle> &&
      w.value == SystemUiOverlayStyle.light), findsOneWidget);
    expect(find.text('تخطي'), findsOneWidget);
    final wordContext = tester.element(find.text('رفيقك في الطاعة'));
    final nameContext = tester.element(find.text('مُعين المسلم'));
    expect(DefaultTextStyle.of(wordContext).style.decoration, isNot(TextDecoration.underline));
    expect(DefaultTextStyle.of(nameContext).style.decoration, isNot(TextDecoration.underline));
    expect(Material.maybeOf(wordContext), isNotNull);
    await tester.pump(const Duration(milliseconds: 4500));
    await tester.pump();
    expect(find.text('مُعين المسلم'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('مُعين المسلم'), findsNothing);
    expect(find.text('reader'), findsOneWidget);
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

  for (final size in const [Size(320, 568), Size(390, 844), Size(430, 932), Size(844, 390)]) {
    testWidgets('all eight services show in a round circle at $size', (tester) async {
      tester.view.physicalSize = size; tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(MaterialApp(builder: (context, child) => OpeningSplash(child: child!),
        home: const SizedBox()));
      await tester.pump(const Duration(milliseconds: 2800));
      expect(tester.takeException(), isNull);
      final places = [for (final service in ['مصحف', 'تفسير', 'تلاوات', 'أذكار', 'رقية', 'تسميع', 'ختمتي', 'أذان'])
        tester.getRect(find.text(service))];
      for (final place in places) {
        expect((Offset.zero & size).contains(place.topLeft) && (Offset.zero & size).contains(place.bottomRight), isTrue);
      }
      // The third and the seventh are the sides, the first and the fifth the top and the bottom.
      final width = places[2].center.dx - places[6].center.dx;
      final height = places[4].center.dy - places[0].center.dy;
      expect(width / height, closeTo(1, .02));
      await tester.pump(const Duration(seconds: 3));
    });
  }
}
