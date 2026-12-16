import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';

void main() {
  test('pages change through their own colour, never through white', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final android = theme.pageTransitionsTheme.builders[TargetPlatform.android];
      expect((android as FadeForwardsPageTransitionsBuilder).backgroundColor, theme.scaffoldBackgroundColor);
      expect(theme.pageTransitionsTheme.builders[TargetPlatform.iOS], const PageTransitionsTheme().builders[TargetPlatform.iOS]);
    }
  });
}
