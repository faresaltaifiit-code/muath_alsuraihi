import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saved separately from the application's own theme.
enum MushafAppearance { system, daytime, emerald, black, gray, brown }

class MushafAppearancePalette {
  const MushafAppearancePalette({
    required this.background,
    required this.ink,
    this.frame,
    this.gold,
  });

  final Color background;
  final Color ink;
  final Color? frame;
  final Color? gold;
}

/// The daytime page uses the original PDF's colors and has no override.
const mushafNightPalettes = <MushafAppearance, MushafAppearancePalette>{
  MushafAppearance.emerald: MushafAppearancePalette(
    background: Color(0xff0d211a),
    ink: Color(0xfff1ebdd),
    frame: Color(0xff284b3c),
    gold: Color(0xffc9a66b),
  ),
  MushafAppearance.black: MushafAppearancePalette(
    background: Color(0xff080808),
    ink: Color(0xffe5e2d8),
  ),
  MushafAppearance.gray: MushafAppearancePalette(
    background: Color(0xff222624),
    ink: Color(0xffe0dfd7),
  ),
  MushafAppearance.brown: MushafAppearancePalette(
    background: Color(0xff292219),
    ink: Color(0xffe9d7b1),
  ),
};

MushafAppearance resolveMushafAppearance(
    MushafAppearance selected, Brightness appBrightness) {
  if (selected != MushafAppearance.system) return selected;
  return appBrightness == Brightness.dark
      ? MushafAppearance.emerald
      : MushafAppearance.daytime;
}

class MushafAppearancePreferences {
  static const key = 'mushaf_appearance';

  Future<MushafAppearance> read() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(key);
    return MushafAppearance.values.firstWhere(
      (entry) => entry.name == value,
      orElse: () => prefs.getBool('mushaf_emerald_preview') == true
          ? MushafAppearance.emerald : MushafAppearance.system,
    );
  }

  Future<void> write(MushafAppearance value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value.name);
  }
}
