import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

/// The fonts of the app, named here alone.
abstract final class AppFonts {
  /// Words, numbers and buttons.
  static const text = 'Thmanyah';

  /// Titles and names.
  static const title = 'ThmanyahDisplay';

  /// The Quran, the adhkar and the supplications: the only one of the three
  /// with every sign they need.
  static const sacred = 'Amiri';
}

/// The sizes of the words of the whole app, one for each use. Apart from them
/// are only the Mushaf, the texts that are read, large numbers and the name of
/// the app.
abstract final class AppText {
  /// The name of a page or of a sheet.
  static const page = 24.0;

  /// A heading inside a page.
  static const section = 21.0;

  /// The name of a card, a surah or a juz.
  static const card = 19.0;

  /// The name of a row, and the word of a button.
  static const row = 16.0;
  static const body = 14.0;

  /// The line under a name.
  static const small = 13.0;
}

abstract final class AppTheme {
  static ThemeData get light => _theme(
        brightness: Brightness.light,
        scaffoldBackground: AppColors.lightBackground,
        surface: AppColors.lightSurface,
        text: AppColors.lightText,
        mutedText: AppColors.lightMutedText,
        accent: AppColors.goldAccent,
        border: AppColors.lightBorder,
      );

  static ThemeData get dark => _theme(
        brightness: Brightness.dark,
        scaffoldBackground: AppColors.darkBackground,
        surface: AppColors.darkSurface,
        text: AppColors.darkText,
        mutedText: AppColors.darkMutedText,
        accent: AppColors.softGold,
        border: AppColors.darkBorder,
      );

  static ThemeData _theme({
    required Brightness brightness,
    required Color scaffoldBackground,
    required Color surface,
    required Color text,
    required Color mutedText,
    required Color accent,
    required Color border,
  }) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.emerald,
      brightness: brightness,
      primary: AppColors.emerald,
      onPrimary: Colors.white,
      secondary: accent,
      surface: surface,
    );

    final baseTextTheme =
        ThemeData(brightness: brightness, fontFamily: AppFonts.text, fontFamilyFallback: const [AppFonts.sacred]).textTheme;
    final textTheme = baseTextTheme.copyWith(
      displaySmall: baseTextTheme.displaySmall?.copyWith(
        color: text,
        fontFamily: AppFonts.title,
        fontSize: 36,
        fontWeight: FontWeight.w700,
      ),
      headlineSmall: baseTextTheme.headlineSmall?.copyWith(
        color: text,
        fontFamily: AppFonts.title,
        fontSize: 30,
        fontWeight: FontWeight.w700,
      ),
      titleLarge: baseTextTheme.titleLarge?.copyWith(
        color: text,
        fontFamily: AppFonts.title,
        fontSize: AppText.page,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: baseTextTheme.titleMedium?.copyWith(
        color: text,
        fontFamily: AppFonts.title,
        fontSize: AppText.section,
        fontWeight: FontWeight.w700,
      ),
      bodyLarge: baseTextTheme.bodyLarge?.copyWith(
        color: text,
        fontSize: AppText.body,
        height: 1.6,
      ),
      bodyMedium: baseTextTheme.bodyMedium?.copyWith(
        color: mutedText,
        fontSize: AppText.small,
        fontWeight: FontWeight.w500,
        height: 1.5,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: AppFonts.text,
      // For a sign the font lacks, such as the blessing on the Prophet.
      fontFamilyFallback: const [AppFonts.sacred],
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBackground,
      // Android fades through a colour between two pages. It must be the colour
      // of the pages themselves, or every page change shines white.
      pageTransitionsTheme: PageTransitionsTheme(builders: {
        ...const PageTransitionsTheme().builders,
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(
            backgroundColor: scaffoldBackground),
      }),
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBackground,
        foregroundColor: text,
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: textTheme.titleLarge,
      ),
      // Every sheet and dialog is the colour of the pages.
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scaffoldBackground,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scaffoldBackground,
        surfaceTintColor: Colors.transparent,
      ),
      timePickerTheme: _timePicker(
        dark: brightness == Brightness.dark,
        background: scaffoldBackground,
        surface: surface,
        text: text,
        border: border,
        title: textTheme.titleMedium,
      ),
      // Off is the quiet colour of the cards, not the grey of the system.
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? null
                : brightness == Brightness.dark
                    ? AppColors.darkSecondarySurface
                    : AppColors.lightSecondarySurface),
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? null : mutedText),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? null : border),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shadowColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: border, width: 1.2),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          backgroundColor: accent,
          foregroundColor: brightness == Brightness.dark
              ? AppColors.darkBackground
              : Colors.white,
          textStyle: textTheme.titleMedium,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(99),
          ),
        ),
      ),
      // The identity's deeper green: white on emerald is too faint to read.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.forestGreen,
          foregroundColor: Colors.white,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: brightness == Brightness.dark
            ? AppColors.darkSecondarySurface
            : AppColors.lightSecondarySurface,
        hintStyle: textTheme.bodyMedium,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: const BorderSide(color: AppColors.emerald, width: 1.2),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 64,
        backgroundColor: scaffoldBackground,
        indicatorColor: Colors.transparent,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? AppColors.goldAccent
                  : mutedText,
            )),
        labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => textTheme.bodySmall?.copyWith(
                  color: states.contains(WidgetState.selected)
                      ? AppColors.goldAccent
                      : mutedText,
                  fontWeight: states.contains(WidgetState.selected)
                      ? FontWeight.w600
                      : FontWeight.w400,
                )),
      ),
      dividerColor: border,
      dividerTheme: DividerThemeData(
        color: border,
        space: 1,
      ),
      iconTheme: IconThemeData(color: accent, size: 22),
    );
  }

  /// The clock that a reminder is set with.
  static TimePickerThemeData _timePicker({
    required bool dark,
    required Color background,
    required Color surface,
    required Color text,
    required Color border,
    required TextStyle? title,
  }) {
    Color pick(Set<WidgetState> states, Color on, Color off) =>
        states.contains(WidgetState.selected) ? on : off;
    final action = dark ? AppColors.softGold : AppColors.forestGreen;
    return TimePickerThemeData(
      backgroundColor: background,
      dialBackgroundColor: surface,
      dialHandColor: AppColors.forestGreen,
      dialTextColor: WidgetStateColor.resolveWith(
          (states) => pick(states, Colors.white, text)),
      hourMinuteColor: WidgetStateColor.resolveWith(
          (states) => pick(states, AppColors.forestGreen, surface)),
      hourMinuteTextColor: WidgetStateColor.resolveWith(
          (states) => pick(states, Colors.white, text)),
      dayPeriodColor: WidgetStateColor.resolveWith(
          (states) => pick(states, AppColors.softGold, surface)),
      dayPeriodTextColor: WidgetStateColor.resolveWith(
          (states) => pick(states, AppColors.lightText, text)),
      dayPeriodBorderSide: BorderSide(color: border),
      entryModeIconColor: AppColors.goldAccent,
      helpTextStyle: title,
      cancelButtonStyle: TextButton.styleFrom(foregroundColor: action),
      confirmButtonStyle: TextButton.styleFrom(
        backgroundColor: AppColors.forestGreen,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 26),
      ),
    );
  }
}
