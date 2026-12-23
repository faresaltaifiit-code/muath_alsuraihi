import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/providers/settings_provider.dart';
import 'package:muath_alsuraihi/widgets/text_size_choice.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('the words follow the choice and the phone, the Mushaf only the phone', (tester) async {
    double? words, mushaf;
    Future<void> show(TextSize size, double phone) => tester.pumpWidget(MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(phone)),
          child: AppTextSize(
            size: size,
            child: Builder(builder: (context) {
              words = MediaQuery.textScalerOf(context).scale(20);
              return AppTextSize.withoutIt(context, child: Builder(builder: (context) {
                mushaf = MediaQuery.textScalerOf(context).scale(20);
                return const SizedBox();
              }));
            }),
          ),
        ));
    for (final phone in const [1.0, 1.3]) {
      for (final size in TextSize.values) {
        await show(size, phone);
        expect(words, closeTo(20 * phone * size.factor, .001));
        expect(mushaf, closeTo(20 * phone, .001));
      }
    }
  });

  testWidgets('the choice opens over the page and takes effect at once', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsProvider();
    await settings.load();
    addTearDown(settings.dispose);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: settings,
      child: Consumer<SettingsProvider>(
        builder: (context, settings, _) => MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => AppTextSize(size: settings.textSize, child: child!),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(onPressed: () => showTextSizeChoice(context), child: const Text('سبحان الله')),
            ),
          ),
        ),
      ),
    ));
    final usual = tester.getSize(find.text('سبحان الله')).height;
    await tester.tap(find.text('سبحان الله'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('كبير'));
    await tester.pumpAndSettle();
    // The sheet stays, with the page changed behind it.
    expect(find.text('حجم الخط'), findsOneWidget);
    expect(tester.getSize(find.text('سبحان الله')).height, greaterThan(usual));
    expect((await SharedPreferences.getInstance()).getString('text_size'), 'large');
    expect(tester.takeException(), isNull);
  });
}
