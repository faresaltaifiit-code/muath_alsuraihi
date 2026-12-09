import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/mushaf_appearance.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('automatic follows app brightness and preserves explicit choices', () {
    expect(resolveMushafAppearance(MushafAppearance.system, Brightness.light),
        MushafAppearance.ivory);
    expect(resolveMushafAppearance(MushafAppearance.system, Brightness.dark),
        MushafAppearance.emerald);
    for (final value in mushafAvailableAppearances
        .where((value) => value != MushafAppearance.system)) {
      expect(resolveMushafAppearance(value, Brightness.dark), value);
      expect(resolveMushafAppearance(value, Brightness.light), value);
    }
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
