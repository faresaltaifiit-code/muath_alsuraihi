import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_remote_store.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/mushaf_remote_page.dart';

void main() {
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
