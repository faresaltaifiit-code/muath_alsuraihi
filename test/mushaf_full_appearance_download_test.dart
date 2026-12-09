import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../lib/features/mushaf/data/mushaf_remote_store.dart';
import '../lib/features/mushaf/data/mushaf_remote_appearance_store.dart';
import '../lib/features/mushaf/data/mushaf_download_controller.dart';

void main() {
  test('full download resumes originals and approved appearances', () async {
    final root = await Directory.systemTemp.createTemp('mushaf-full-');

    addTearDown(() => root.delete(recursive: true));

    Future<Directory> cache() async => Directory('${root.path}/cache');

    Future<Directory> saved() async => Directory('${root.path}/saved');

    var originalCalls = 0;
    var appearanceCalls = 0;

    late MushafDownloadController model;

    final originalStore = MushafRemoteStore(
      directory: cache,
      permanentDirectory: saved,
      fetch: (uri, size) async {
        originalCalls++;

        expect(uri.pathSegments.last, '001.aiz');

        return File(
          'assets/mushaf-vector/001.aiz',
        ).readAsBytes();
      },
    );

    final appearanceStore = MushafRemoteAppearanceStore(
      directory: cache,
      permanentDirectory: saved,
      fetch: (uri, size) async {
        appearanceCalls++;

        final name = uri.pathSegments.last;

        if (appearanceCalls == 1 || name == '001.emerald.mud') {
          model.pause();
        }

        return File(
          'assets/mushaf-vector/$name',
        ).readAsBytes();
      },
    );

    model = MushafDownloadController(
      originalStore,
      appearanceStore: appearanceStore,
    );

    expect(
      model.totalBytes,
      MushafRemoteStore.totalBytes + MushafRemoteAppearanceStore.approvedBytes,
    );

    await model.downloadAll();

    expect(model.error, isNull);
    expect(model.originalCompleted, 1);
    expect(model.appearanceCompleted, 1);
    expect(model.completed, 0);
    expect(model.complete, isFalse);

    final firstProgress = model.verifiedBytes;

    model.dispose();

    model = MushafDownloadController(
      originalStore,
      appearanceStore: appearanceStore,
    );

    await model.refresh();

    expect(model.verifiedBytes, firstProgress);

    await model.downloadAll();

    expect(model.error, isNull);
    expect(originalCalls, 1);
    expect(appearanceCalls, 2);
    expect(model.originalCompleted, 1);
    expect(model.appearanceCompleted, 2);
    expect(model.completed, 1);
    expect(model.complete, isFalse);

    expect(
      model.verifiedBytes,
      await originalStore.storageBytes(permanent: true),
    );

    final folder = await saved();

    // Legacy files may remain on disk but must not count
    // toward the new download progress.
    final legacy = File('${folder.path}/001.white.mud');

    await File('assets/mushaf-vector/001.white.mud').copy(legacy.path);

    await model.refresh();

    expect(model.appearanceTotal, 1208);
    expect(model.appearanceCompleted, 2);
    expect(model.completed, 1);
    expect(await legacy.exists(), isTrue);

    await File('${folder.path}/001.ivory.mud').writeAsBytes([0, 1, 2]);

    await model.refresh();

    expect(model.appearanceCompleted, 1);
    expect(model.completed, 0);

    final unrelated = File('${root.path}/reading-position.txt');
    await unrelated.writeAsString('293');

    await model.removeDownload();

    expect(model.originalCompleted, 0);
    expect(model.appearanceCompleted, 0);
    expect(model.verifiedBytes, 0);
    expect(await unrelated.readAsString(), '293');

    model.dispose();
  });
}
