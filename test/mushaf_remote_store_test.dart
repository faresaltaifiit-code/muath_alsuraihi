import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import '../lib/features/mushaf/data/mushaf_remote_manifest.dart';
import '../lib/features/mushaf/data/mushaf_remote_store.dart';

void main() {
  late Directory folder;
  late Uint8List sample;
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('mushaf-remote-test-');
    sample = await File('assets/mushaf-vector/001.aiz').readAsBytes();
  });
  tearDown(() async { await folder.delete(recursive: true); });
  test('pinned manifest covers 604 pages', () {
    expect(mushafRemotePages.keys.toSet(), List.generate(604, (i) => i + 1).toSet());
    expect(mushafRemotePages.values.fold<int>(0, (sum, e) => sum + e.$1), 466034971);
  });
  test('verified download is shared and can be read offline', () async {
    var calls = 0;
    final store = MushafRemoteStore(directory: () async => folder,
      fetch: (uri, size) async { calls++; expect(uri.path, '/v1/pages/001.aiz');
        expect(size, sample.length); return sample; });
    final results = await Future.wait([store.pageFile(1), store.pageFile(1)]);
    expect(calls, 1);
    expect(await results.first.readAsBytes(), sample);
    final offline = MushafRemoteStore(directory: () async => folder,
      fetch: (_, __) async => throw StateError('offline'));
    expect(await (await offline.pageFile(1)).readAsBytes(), sample);
  });
  test('rejects altered bytes, leaves no cache, permits retry', () async {
    var calls = 0;
    final store = MushafRemoteStore(directory: () async => folder,
      fetch: (_, __) async { calls++; final data = Uint8List.fromList(sample);
        if (calls == 1) data[0] ^= 1; return data; });
    await expectLater(store.pageFile(1), throwsFormatException);
    expect(await folder.list().toList(), isEmpty);
    expect(await (await store.pageFile(1)).readAsBytes(), sample);
    expect(calls, 2);
  });
  test('corrupt cached file is replaced only with verified bytes', () async {
    await File('${folder.path}/001.aiz').writeAsBytes([1, 2, 3]);
    final store = MushafRemoteStore(directory: () async => folder,
      fetch: (_, __) async => sample);
    expect(await (await store.pageFile(1)).readAsBytes(), sample);
    await expectLater(store.pageFile(605), throwsArgumentError);
  });
}


