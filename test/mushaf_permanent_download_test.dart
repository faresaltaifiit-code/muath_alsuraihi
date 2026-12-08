import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import '../lib/features/mushaf/data/mushaf_remote_store.dart';
import '../lib/features/mushaf/data/mushaf_download_controller.dart';

void main() {
  late Directory root;
  late Uint8List sample;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('mushaf-permanent-');
    sample = await File('assets/mushaf-vector/001.aiz').readAsBytes();
  });
  tearDown(() async => root.delete(recursive: true));
  Future<Directory> cache() async => Directory('${root.path}/cache');
  Future<Directory> saved() async => Directory('${root.path}/saved');
  test('permanent download reuses verified cache and survives cache deletion', () async {
    var calls = 0;
    final store = MushafRemoteStore(directory: cache, permanentDirectory: saved,
      fetch: (uri, size) async { calls++; return sample; });
    await store.pageFile(1);
    await store.savePermanently(1);
    expect(calls, 1);
    await (await cache()).delete(recursive: true);
    final offline = MushafRemoteStore(directory: cache, permanentDirectory: saved,
      fetch: (uri, size) async => throw StateError('offline'));
    expect(await (await offline.pageFile(1)).readAsBytes(), sample);
    expect(await offline.storageBytes(permanent: true), sample.length);
  });
  test('corrupt permanent page is never counted as available', () async {
    final folder = await saved(); await folder.create();
    await File('${folder.path}/001.aiz').writeAsBytes([0, 1, 2]);
    final store = MushafRemoteStore(directory: cache, permanentDirectory: saved,
      fetch: (uri, size) async => sample);
    expect(await store.verifiedPermanent(1), isNull);
    await store.savePermanently(1);
    expect(await store.verifiedPermanent(1), isNotNull);
  });
  test('full download pauses after current page and restores verified progress', () async {
    var calls = 0;
    late MushafDownloadController model;
    final store = MushafRemoteStore(directory: cache, permanentDirectory: saved,
      fetch: (uri, size) async { calls++; model.pause(); return sample; });
    model = MushafDownloadController(store);
    await model.downloadAll();
    expect(calls, 1); expect(model.completed, 1); expect(model.complete, false);
    final restarted = MushafDownloadController(store);
    await restarted.refresh(); expect(restarted.completed, 1);
    await restarted.removeDownload(); expect(restarted.completed, 0);
    expect(await store.storageBytes(permanent: false), 0);
    model.dispose(); restarted.dispose();
  });
}
