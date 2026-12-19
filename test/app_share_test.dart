import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/widgets/app_share.dart';

void main() {
  const channel = MethodChannel('dev.fluttercommunity.plus/share');

  Future<List<MethodCall>> page(WidgetTester tester, {double top = 0, bool fails = false, String? image}) async {
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (fails) throw PlatformException(code: 'error');
      return 'done';
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Stack(children: [
      Positioned(top: top, left: 40, child: Builder(builder: (button) => SizedBox(width: 120, height: 60,
        child: TextButton(key: const Key('share'), onPressed: () => shareFrom(button, text: image == null ? 'ذكر' : null, image: image), child: const Text('مشاركة'))))),
    ]))));
    return calls;
  }

  Rect origin(MethodCall call) => Rect.fromLTWH(call.arguments['originX'], call.arguments['originY'], call.arguments['originWidth'], call.arguments['originHeight']);

  testWidgets('tells the phone where the button is, for a text and an image', (tester) async {
    for (final image in [null, 'surah.png']) {
      final calls = await page(tester, top: 100, image: image);
      await tester.tap(find.byKey(const Key('share')));
      await tester.pump();
      expect(calls.single.method, image == null ? 'share' : 'shareFiles');
      expect(origin(calls.single), const Rect.fromLTWH(40, 100, 120, 60));
      expect(find.byType(SnackBar), findsNothing);
    }
  });

  testWidgets('a button partly or wholly off the screen still has a place on it', (tester) async {
    final screen = Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
    for (final top in [-30.0, screen.height - 10, screen.height + 50, -200.0]) {
      final calls = await page(tester, top: top);
      tester.widget<TextButton>(find.byKey(const Key('share'), skipOffstage: false)).onPressed!();
      await tester.pump();
      final place = origin(calls.single);
      expect(place.isEmpty, isFalse, reason: '$top');
      expect(place.intersect(screen), place, reason: '$top');
    }
  });

  testWidgets('says so when the phone cannot share', (tester) async {
    await page(tester, top: 100, fails: true);
    await tester.tap(find.byKey(const Key('share')));
    await tester.pump(); await tester.pump();
    expect(find.text('تعذّرت المشاركة الآن. حاول مرة أخرى.'), findsOneWidget);
  });
}
