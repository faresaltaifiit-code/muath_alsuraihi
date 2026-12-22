import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/app_colors.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/widgets/app_layout.dart';

import 'app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  test('every window and colour of the app is its own', () {
    final plain = RegExp(
        r'\bAlertDialog\(|showLicensePage\(|Colors\.(redAccent|orange)\b');
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      expect(plain.hasMatch(file.readAsStringSync()), isFalse,
          reason: file.path);
    }
  });

  Future<BuildContext> open(WidgetTester tester, ThemeData theme,
      {Size size = const Size(320, 568), double scale = 1}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      theme: theme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: Directionality(
            textDirection: TextDirection.rtl, child: child!),
      ),
      home: Scaffold(body: Builder(builder: (inner) {
        context = inner;
        return const SizedBox.expand();
      })),
    ));
    return context;
  }

  for (final (name, theme) in [
    ('day', AppTheme.light),
    ('night', AppTheme.dark)
  ]) {
    for (final (size, scale) in const [
      (Size(320, 568), 1.0),
      (Size(320, 568), 1.6),
      (Size(568, 320), 1.0),
    ]) {
      testWidgets('a window fits $size at $scale by $name', (tester) async {
        final context = await open(tester, theme, size: size, scale: scale);
        bool? answer;
        showDialog<bool>(
          context: context,
          builder: (context) => AppDialog(
            icon: Icons.delete_outline_rounded,
            title: 'حذف تنزيل سورة المؤمنون؟',
            content: const Text('سيُحذف الصوت المحفوظ على هذا الجهاز فقط.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('أكمل الاختبار')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('إلغاء الختمة')),
            ],
          ),
        ).then((value) => answer = value);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('إلغاء الختمة'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('إلغاء الختمة'));
        await tester.pumpAndSettle();
        expect(answer, isTrue);
      });
    }
  }

  testWidgets('the numbered choice opens at the present one', (tester) async {
    final context = await open(tester, AppTheme.light);
    int? chosen;
    Future<void> ask(int first, int selected) async {
      showAppNumberChoice(context,
          title: 'اختر السورة',
          first: first,
          last: 114,
          selected: selected,
          label: (number) => 'سورة $number',
          subtitle: (number) => 'عدد الآيات: $number')
        .then((value) => chosen = value);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('سورة $selected').hitTestable(), findsOneWidget);
    }

    await ask(1, 67);
    await tester.tap(find.text('سورة 68'));
    await tester.pumpAndSettle();
    expect(chosen, 68);
    await ask(1, 114);
    await tester.tap(find.text('سورة 114'));
    await tester.pumpAndSettle();
    expect(chosen, 114);
    await ask(67, 67);
    expect(find.text('سورة 66'), findsNothing);
  });

  testWidgets('the clock is in the colours of the app', (tester) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final clock = theme.timePickerTheme;
      expect(clock.backgroundColor, theme.scaffoldBackgroundColor);
      expect(clock.dialHandColor, AppColors.forestGreen);
      final context = await open(tester, theme);
      showTimePicker(
          context: context, initialTime: const TimeOfDay(hour: 21, minute: 30));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
