import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/data/qcf4_engine.dart';
// The test replaces the existing path-provider platform, without adding a package.
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _LocalPathProvider extends PathProviderPlatform {
  _LocalPathProvider(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled QCF4 contains data and fonts for the four preview pages',
      () async {
    final base = await Directory.systemTemp.createTemp('mushaf_qcf4_check_');
    addTearDown(() async {
      if (!await base.exists()) return;
      final target = (await base.resolveSymbolicLinks()).toLowerCase();
      final root = (await Directory.systemTemp.resolveSymbolicLinks()).toLowerCase();
      if (target.startsWith('$root${Platform.pathSeparator}mushaf_qcf4_check_')) {
        await base.delete(recursive: true);
      }
    });
    PathProviderPlatform.instance = _LocalPathProvider(base.path);
    final engine = Qcf4PreviewEngine();
    await engine.initialize();
    for (var page = 1; page <= 4; page++) {
      await engine.preparePage(page);
      final blocks = engine.pageBlocks(page);
      expect(blocks, isNotEmpty);
      expect(blocks.whereType<Qcf4Line>(), isNotEmpty);
      final verses = blocks.whereType<Qcf4Line>()
          .expand((line) => line.words)
          .map((word) => word.verse).toSet();
      final ranges = [(1, 7), (1, 5), (6, 16), (17, 24)];
      final range = ranges[page - 1];
      expect(verses, containsAll(List.generate(
          range.$2 - range.$1 + 1, (i) => range.$1 + i)));
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
