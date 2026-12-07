import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/khatma/data/khatma_store.dart';
import 'package:muath_alsuraihi/features/khatma/presentation/khatma_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('starting and opening a page does not claim it was read', (tester) async {
    SharedPreferences.setMockInitialValues({});
    var opened = 0;
    await tester.pumpWidget(MaterialApp(home: KhatmaScreen(onOpenPage: (page) async { opened = page; })));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('ابدأ الختمة'));
    await tester.tap(find.text('ابدأ الختمة'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('أكمل القراءة'));
    await tester.tap(find.text('أكمل القراءة'));
    await tester.pumpAndSettle();
    expect(opened, 1);
    final before = await KhatmaStore.load();
    expect(before.pagesRead, 0);
    before.dispose();
    await tester.ensureVisible(find.text('تأكيد إتمام صفحة 1'));
    await tester.tap(find.text('تأكيد إتمام صفحة 1'));
    await tester.pumpAndSettle();
    final after = await KhatmaStore.load();
    expect(after.pagesRead, 1);
    after.dispose();
  });
}
