import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:muath_alsuraihi/features/mushaf/data/mushaf_remote_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final failNeighbor in [false, true]) {
    test(
      failNeighbor
          ? 'latest prefetch survives an older neighbor failure'
          : 'latest prefetch survives an older page failure',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'mushaf-prefetch-test-',
        );

        addTearDown(() async {
          if (await directory.exists()) {
            await directory.delete(recursive: true);
          }
        });

        final started = Completer<void>();
        final release = Completer<void>();

        final calls = <String>[];

        final failingPage = failNeighbor ? '303.aiz' : '001.aiz';

        final store = MushafRemoteStore(
          directory: () async => directory,
          fetch: (uri, expected) async {
            final name = uri.pathSegments.last;

            calls.add(name);

            if (name == failingPage) {
              if (!started.isCompleted) {
                started.complete();
              }

              await release.future;

              throw const FormatException('Simulated download failure');
            }

            final data = await rootBundle.load(
              'assets/mushaf-vector/$name',
            );

            return data.buffer.asUint8List(
              data.offsetInBytes,
              data.lengthInBytes,
            );
          },
        );

        store.prefetchAfter(failNeighbor ? 302 : 1);

        await started.future.timeout(
          const Duration(seconds: 10),
        );

        store.prefetchAfter(604);

        final idle = store.prefetchIdle;

        release.complete();

        await idle.timeout(const Duration(seconds: 15));

        expect(calls, contains('604.aiz'));
        // One other request may already be in flight with the failed neighbor.
        expect(calls, isNot(contains('305.aiz')));
        if (!failNeighbor) expect(calls, isNot(contains('304.aiz')));
        expect(calls, isNot(contains('002.aiz')));

        final count = calls.length;

        final cached = await store.pageFile(604);

        expect(await cached.exists(), isTrue);
        expect(calls.length, count);
      },
    );
  }
}
