import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('official pages contain named optional content groups', (tester) async {
    for (var page = 1; page <= 4; page++) {
      final path = 'assets/mushaf-vector/${page.toString().padLeft(3, '0')}.aiz';
      final data = await rootBundle.load(path);
      final bytes = zlib.decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      final content = latin1.decode(bytes);
      for (final group in ['Ornaments', 'Aya No.', 'Quran Text']) {
        expect(content, contains('/Name($group)/Type/OCG'), reason: 'page $page');
      }
    }
  });

  testWidgets('the four bundled pages match the original official files', (tester) async {
    const hashes = [
      '78aa4f5dcfab4fcf4b4b8fa8814990233320bca72520dc0982f92034cdaaf58f',
      'c48ba58f26f34e964dde19a2c49a53dbb9c380fc66d063e23e9f8e9da8544450',
      '375b1fc9284e724029d9da86dcb3779f4e6afdec9ca117dba9cb58a2d9575182',
      'c883936e3fc9a617d9492e9e11659177063de600a7501837f5f76a36b32f93ef',
    ];
    for (var i = 1; i <= hashes.length; i++) {
      final path = 'assets/mushaf-vector/${i.toString().padLeft(3, '0')}.aiz';
      final data = await rootBundle.load(path);
      final bytes = zlib.decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      expect(sha256.convert(bytes).toString(), hashes[i - 1]);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    }
  });
}
