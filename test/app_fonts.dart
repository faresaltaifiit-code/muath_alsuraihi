import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the fonts of the app, for tests of what fits on a screen. The test
/// font draws each letter as a square, much wider than any real one.
Future<void> loadAppFonts() async {
  for (final (family, files) in const [
    ('Amiri', ['Amiri-Regular.ttf', 'Amiri-Bold.ttf']),
    ('Thmanyah', ['ThmanyahSans-Regular.otf', 'ThmanyahSans-Medium.otf', 'ThmanyahSans-Bold.otf']),
    ('ThmanyahDisplay', ['ThmanyahSerifDisplay-Regular.otf', 'ThmanyahSerifDisplay-Bold.otf']),
  ]) {
    final loader = FontLoader(family);
    for (final file in files) {
      final bytes = File('assets/fonts/$file').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}
