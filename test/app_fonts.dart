import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the fonts of the app, for tests of what fits on a screen. The test
/// font draws each letter as a square, much wider than any real one.
Future<void> loadAppFonts() async {
  for (final (family, weights) in const [
    ('Amiri', ['Regular', 'Bold']),
    ('Tajawal', ['Regular', 'Medium', 'Bold']),
  ]) {
    final loader = FontLoader(family);
    for (final weight in weights) {
      final bytes = File('assets/fonts/$family-$weight.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}
