import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:muath_alsuraihi/features/mushaf/data/mushaf_remote_appearance_store.dart';

void main() {
  for (final stop in [false, true]) {
    test(
      stop
          ? 'appearance prefetch stops when reader closes'
          : 'latest appearance survives obsolete request failure',
      () async {
        final directory =
            await Directory.systemTemp.createTemp(
          'mushaf-appearance-prefetch-',
        );

        addTearDown(() async {
          if (await directory.exists()) {
            await directory.delete(recursive: true);
          }
        });

        final calls = <String>[];
        final started = Completer<void>();
        final release = Completer<void>();

        final store = MushafRemoteAppearanceStore(
          directory: () async => directory,
          permanentDirectory: () async => directory,
          fetch: (uri, expected) async {
            final name = uri.pathSegments.last;
            calls.add(name);

            if (name == '001.ivory.mud') {
              if (!started.isCompleted) {
                started.complete();
              }

              await release.future;
            }

            throw const FormatException(
              'Simulated unavailable appearance',
            );
          },
        );

        store.prefetchAfter(1, 'ivory');

        await started.future.timeout(
          const Duration(seconds: 10),
        );

        if (stop) {
          store.stopPrefetch();
        } else {
          store.prefetchAfter(1, 'emerald');
        }

        final idle = store.prefetchIdle;
        release.complete();

        await idle.timeout(const Duration(seconds: 10));

        expect(
          calls,
          stop
              ? ['001.ivory.mud']
              : ['001.ivory.mud', '001.emerald.mud'],
        );
      },
    );
  }
}