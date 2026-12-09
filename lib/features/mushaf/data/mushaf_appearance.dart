import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saved separately from the application's own theme.
enum MushafAppearance { system, daytime, white, ivory, emerald, black }

/// Public choices. Legacy identifiers remain for safe migration.
const mushafAvailableAppearances = [
  MushafAppearance.system,
  MushafAppearance.ivory,
  MushafAppearance.emerald,
  MushafAppearance.daytime,
];

MushafAppearance normalizeMushafAppearance(MushafAppearance value) =>
    switch (value) {
      MushafAppearance.white => MushafAppearance.ivory,
      MushafAppearance.black => MushafAppearance.emerald,
      _ => value,
    };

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
  MushafAppearance.white: MushafAppearancePalette(
    background: Color(0xffffffff),
    ink: Color(0xff202020),
  ),
  MushafAppearance.ivory: MushafAppearancePalette(
    background: Color(0xffe5d3af),
    ink: Color(0xff503b25),
  ),
};

MushafAppearance resolveMushafAppearance(
    MushafAppearance selected, Brightness appBrightness) {
  if (selected != MushafAppearance.system) {
    return normalizeMushafAppearance(selected);
  }
  return appBrightness == Brightness.dark
      ? MushafAppearance.emerald
      : MushafAppearance.ivory;
}

/// Preserve the user's selected legacy theme when upgrading from Build 223.
String? migrateMushafAppearanceName(String? value) => switch (value) {
      'gray' || 'white' || 'brown' => 'ivory',
      'black' => 'emerald',
      _ => value,
    };

class MushafAppearancePreferences {
  static const key = 'mushaf_appearance';

  Future<MushafAppearance> read() async {
    final prefs = await SharedPreferences.getInstance();
    final value = migrateMushafAppearanceName(prefs.getString(key));
    return MushafAppearance.values.firstWhere(
      (entry) => entry.name == value,
      orElse: () => prefs.getBool('mushaf_emerald_preview') == true
          ? MushafAppearance.emerald
          : MushafAppearance.daytime,
    );
  }

  Future<void> write(MushafAppearance value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, normalizeMushafAppearance(value).name);
  }
}
