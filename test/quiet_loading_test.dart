import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/utils/ready_preferences.dart';
import 'package:muath_alsuraihi/widgets/quiet_loading.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('a short load shows no circle, a long one does', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: QuietLoading()));
    double opacity() => tester.widget<FadeTransition>(find.ancestor(
        of: find.byType(CircularProgressIndicator), matching: find.byType(FadeTransition)).first).opacity.value;
    await tester.pump(const Duration(milliseconds: 300));
    expect(opacity(), 0);
    await tester.pump(const Duration(milliseconds: 400));
    expect(opacity(), 1);
  });

  test('saved settings are ready before the first screen', () async {
    SharedPreferences.setMockInitialValues({'x': 7});
    await prepareReadyPreferences();
    expect(readyPreferences?.getInt('x'), 7);
    readyPreferences = null;
  });
}
