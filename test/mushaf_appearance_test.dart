import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_appearance.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('whoever followed the look of the app keeps the colour they see', () async {
    for (final (theme, colour) in [
      ('light', MushafAppearance.ivory), ('dark', MushafAppearance.emerald),
      // The test phone is in its light look.
      (null, MushafAppearance.ivory),
    ]) {
      SharedPreferences.setMockInitialValues({
        MushafAppearancePreferences.key: 'system', 'theme_mode': ?theme,
      });
      final prefs = await SharedPreferences.getInstance();
      expect(savedMushafAppearance(prefs), colour, reason: '$theme');
      expect(prefs.getString(MushafAppearancePreferences.key), colour.name);
      // It is their own from now on, whatever the app looks like later.
      await prefs.setString('theme_mode', theme == 'dark' ? 'light' : 'dark');
      expect(await MushafAppearancePreferences().read(), colour);
    }
  });

  test('the three colours are those that were approved', () {
    expect(mushafAvailableAppearances, [
      MushafAppearance.daytime, MushafAppearance.ivory, MushafAppearance.emerald,
    ]);
    expect(mushafNightPalettes[MushafAppearance.emerald]!.ink,
        const Color(0xfff1ebdd));
    expect(mushafNightPalettes[MushafAppearance.black]!.background,
        const Color(0xff080808));
    expect(mushafNightPalettes[MushafAppearance.white]!.ink,
        const Color(0xff202020));
    expect(mushafNightPalettes[MushafAppearance.ivory]!.background,
        const Color(0xffe5d3af));
  });

  test('appearance preference is stored and unknown values safely fall back',
      () async {
    final store = MushafAppearancePreferences();
    expect(await store.read(), MushafAppearance.daytime);
    for (final value in mushafAvailableAppearances) {
      await store.write(value);
      expect(await MushafAppearancePreferences().read(), value);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(MushafAppearancePreferences.key, 'gray');
    expect(await store.read(), MushafAppearance.ivory);
    await prefs.setString(MushafAppearancePreferences.key, 'brown');
    expect(await store.read(), MushafAppearance.ivory);
    await prefs.setString(MushafAppearancePreferences.key, 'white');
    expect(await store.read(), MushafAppearance.ivory);
    await prefs.setString(MushafAppearancePreferences.key, 'black');
    expect(await store.read(), MushafAppearance.emerald);
    await prefs.setString(MushafAppearancePreferences.key, 'daytime');
    expect(await store.read(), MushafAppearance.daytime);
    await prefs.setString(MushafAppearancePreferences.key, 'unknown');
    expect(await store.read(), MushafAppearance.daytime);
  });
}
