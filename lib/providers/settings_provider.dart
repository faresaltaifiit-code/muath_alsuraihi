import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How large the words of the app are. The Mushaf is apart from it.
enum TextSize {
  small('صغير', .9),
  normal('عادي', 1),
  large('كبير', 1.15),
  huge('كبير جدًا', 1.35);

  const TextSize(this.label, this.factor);
  final String label;
  final double factor;
}

class SettingsProvider extends ChangeNotifier {
  static const _themeKey = 'theme_mode';
  static const _textSizeKey = 'text_size';
  static const _welcomeKey = 'has_seen_welcome';
  static const _welcomeVersionKey = 'welcome_version';
  /// Raised when the pages tell something new, to show them once more.
  static const _welcomeVersion = 11;
  ThemeMode _themeMode = ThemeMode.system;
  TextSize _textSize = TextSize.normal;
  bool _hasSeenWelcome = false;
  bool _isLoaded = false;
  ThemeMode get themeMode => _themeMode;
  TextSize get textSize => _textSize;
  bool get hasSeenWelcome => _hasSeenWelcome;
  bool get isLoaded => _isLoaded;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    _themeMode = switch (preferences.getString(_themeKey)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    _textSize = TextSize.values.asNameMap()[preferences.getString(_textSizeKey)] ?? TextSize.normal;
    _hasSeenWelcome = (preferences.getInt(_welcomeVersionKey) ?? 0) >= _welcomeVersion;
    _isLoaded = true;
    notifyListeners();
  }

  Future<void> completeWelcome() async {
    _hasSeenWelcome = true;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_welcomeKey, true);
    await preferences.setInt(_welcomeVersionKey, _welcomeVersion);
  }

  Future<void> setThemeMode(ThemeMode value) async {
    _themeMode = value;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_themeKey, value.name);
  }

  Future<void> setTextSize(TextSize value) async {
    if (value == _textSize) return;
    _textSize = value;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_textSizeKey, value.name);
  }
}

