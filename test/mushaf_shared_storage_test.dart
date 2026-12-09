import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../lib/features/mushaf/data/mushaf_remote_store.dart';
import '../lib/features/mushaf/data/mushaf_remote_appearance_store.dart';

void main() {
  test('approved appearances share permanent directory setup', () async {
    final root = await Directory.systemTemp.createTemp(
      'mushaf-shared-storage-',
    );

    addTearDown(() => root.delete(recursive: true));

    var setupCalls = 0;

    Future<Directory> cache() async => Directory('${root.path}/cache');

    final original = MushafRemoteStore(
      directory: cache,
      permanentDirectory: () async {
        setupCalls++;

        final folder = Directory('${root.path}/saved');

        await folder.create(recursive: true);

        return folder;
      },
    );

    final appearances = MushafRemoteAppearanceStore(
      directory: cache,
      permanentDirectory: original.offlineDirectory,
    );

    await original.verifiedPermanent(1);

    for (final theme in MushafRemoteAppearanceStore.approvedThemes) {
      await appearances.verifiedPermanent(1, theme);
    }

    expect(setupCalls, 1);

    final folder = await original.offlineDirectory();

    expect(await folder.exists(), isTrue);

    await original.deletePermanent();

    expect(await folder.exists(), isFalse);

    await appearances.verifiedPermanent(1, 'ivory');

    expect(setupCalls, 2);
    expect(await folder.exists(), isTrue);
  });
}
