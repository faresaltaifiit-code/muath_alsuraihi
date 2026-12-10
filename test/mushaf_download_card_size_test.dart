import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/features/mushaf/data/mushaf_download_controller.dart';
import '../lib/features/mushaf/data/mushaf_remote_store.dart';
import '../lib/features/mushaf/data/mushaf_remote_appearance_store.dart';
import '../lib/features/mushaf/presentation/mushaf_download_card.dart';

class TestDownloadController extends MushafDownloadController {
  TestDownloadController({
    required bool full,
    this.savedBytes = 0,
  }) : super(
          MushafRemoteStore.instance,
          appearanceStore: full ? MushafRemoteAppearanceStore.instance : null,
        ) {
    ready = true;
  }

  final int savedBytes;

  @override
  int get verifiedBytes => savedBytes;

  @override
  Future<void> refresh() async {}
}

void main() {
  testWidgets('legacy download shows original size', (tester) async {
    final model = TestDownloadController(full: false);

    addTearDown(model.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MushafDownloadCard(controller: model),
        ),
      ),
    );

    expect(find.textContaining('466.0 MB'), findsWidgets);
    expect(find.textContaining('507.0 MB'), findsNothing);
  });

  testWidgets('full download shows all appearances and remaining bytes',
      (tester) async {
    final model = TestDownloadController(
      full: true,
      savedBytes: 1000000,
    );

    addTearDown(model.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MushafDownloadCard(controller: model),
        ),
      ),
    );

    expect(find.textContaining('507.0 MB'), findsOneWidget);
    expect(find.textContaining('506.0 MB'), findsOneWidget);
    expect(find.textContaining('/ 1208'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });

  testWidgets('management retains details for a partial download', (tester) async {
    final model = TestDownloadController(full: true, savedBytes: 1000000);
    addTearDown(model.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: SingleChildScrollView(child: MushafDownloadCard(controller: model, management: true)),
    )));
    expect(find.textContaining('/ 1208'), findsOneWidget);
    expect(find.textContaining('مساحة التحميل الكامل'), findsOneWidget);
    expect(find.textContaining('مساحة القراءة المؤقتة'), findsOneWidget);
  });
}
