import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';

void main() {
  test('display hides year while original model and serialization stay unchanged', () {
    for (final title in ['تلاوة الخسوف 1447هـ', 'تلاوة الخسوف ١٤٤٧ هـ']) {
      final item = SurahModel.fromJson({'number': 0, 'title': title});
      expect(item.displayName, 'تلاوة الخسوف');
      expect(item.name, title);
      expect(item.toJson()['name'], title);
    }
    expect(SurahModel.fromJson({'name': 'البقرة', 'number': 2}).displayName, 'البقرة');
  });
}
