import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../lib/features/mushaf/data/mushaf_remote_appearance_store.dart';

void main() {
  late Directory root;
  late Uint8List sample;

  setUp(() async {
    root = await Directory.systemTemp.createTemp(
      'mushaf-appearance-test-',
    );

    sample = await File(
      'assets/mushaf-vector/001.white.mud',
    ).readAsBytes();
  });

  tearDown(() async {
    await root.delete(recursive: true);
  });

  Future<Directory> cache() async => Directory('${root.path}/cache');

  Future<Directory> saved() async => Directory('${root.path}/saved');

  test('trusted appearance accepts only matching files', () {
    expect(
      MushafRemoteAppearanceStore.isValid(
        '001.white.mud',
        sample,
      ),
      isTrue,
    );

    expect(
      MushafRemoteAppearanceStore.isValid(
        '001.black.mud',
        sample,
      ),
      isFalse,
    );

    final corrupt = Uint8List.fromList(sample);
    corrupt[corrupt.length - 1] ^= 1;

    expect(
      MushafRemoteAppearanceStore.isValid(
        '001.white.mud',
        corrupt,
      ),
      isFalse,
    );
  });

  test('verified cache avoids repeated network requests', () async {
    var calls = 0;

    final store = MushafRemoteAppearanceStore(
      directory: cache,
      permanentDirectory: saved,
      fetch: (uri, size) async {
        calls++;

        expect(
          uri.path,
          '/v1/appearances/white/001.white.mud',
        );

        expect(size, sample.length);

        return sample;
      },
    );

    await store.pageFile(1, 'white');
    await store.pageFile(1, 'white');

    expect(calls, 1);
  });

  test('permanent appearance survives cache deletion', () async {
    var calls = 0;

    final store = MushafRemoteAppearanceStore(
      directory: cache,
      permanentDirectory: saved,
      fetch: (uri, size) async {
        calls++;
        return sample;
      },
    );

    await store.pageFile(1, 'white');
    await store.savePermanently(1, 'white');

    expect(calls, 1);

    await (await cache()).delete(recursive: true);

    final offline = MushafRemoteAppearanceStore(
      directory: cache,
      permanentDirectory: saved,
      fetch: (uri, size) async {
        throw StateError('Offline');
      },
    );

    final file = await offline.pageFile(1, 'white');

    expect(await file.readAsBytes(), sample);
  });

  test('invalid download is rejected and never saved', () async {
    final store = MushafRemoteAppearanceStore(
      directory: cache,
      permanentDirectory: saved,
      fetch: (uri, size) async => Uint8List.fromList([1, 2, 3]),
    );

    await expectLater(
      store.savePermanently(1, 'white'),
      throwsA(isA<FormatException>()),
    );

    expect(
      await store.verifiedPermanent(1, 'white'),
      isNull,
    );
  });

  test('invalid page and appearance are rejected', () async {
    expect(
      () => MushafRemoteAppearanceStore.fileName(605, 'white'),
      throwsArgumentError,
    );

    expect(
      () => MushafRemoteAppearanceStore.fileName(1, 'unknown'),
      throwsArgumentError,
    );
  });
}
