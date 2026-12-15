// On iPhone, pass the same consented mono 16 kHz signed little-endian PCM16
// sample as TASMEE_PCM (base64, short clips) via --dart-define-from-file, or
// for longer clips serve the raw file on the local network and pass its
// address as TASMEE_URL.
// Set SURAH, FIRST and LAST to the annotated passage. Compare emitted word
// indices and confirmed/resolved errors to its human transcript and timings.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show consolidateHttpClientResponseBytes;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const input = String.fromEnvironment('TASMEE_PCM');
  const url = String.fromEnvironment('TASMEE_URL');
  testWidgets('compare Lite and Full on identical PCM', (tester) async {
    final Uint8List bytes;
    if (url.isEmpty) {
      bytes = base64Decode(input);
    } else {
      final client = HttpClient();
      final response = await (await client.getUrl(Uri.parse(url))).close();
      expect(response.statusCode, HttpStatus.ok);
      bytes = await consolidateHttpClientResponseBytes(response);
      client.close();
    }
    expect(bytes.length, greaterThan(0));
    expect(bytes.length.isEven, isTrue);
    final pcm = ByteData.sublistView(bytes);
    for (final tier in [TilawaTier.lite, TilawaTier.full]) {
      final loading = Stopwatch()..start();
      final engine = await Tilawa.create(
        TilawaOptions(models: 'v3', tier: tier, telemetry: false),
      );
      print(
        '${tier.name} model=${engine.model.id} sha256=${engine.model.sha256} '
        'backend=${engine.model.backend} load=${loading.elapsedMilliseconds}ms',
      );
      // Guards against silently comparing one model with itself.
      expect(engine.model.tier, tier.name);
      try {
        final session = await engine.startMemorization(
          const Passage(
            surah: int.fromEnvironment('SURAH', defaultValue: 1),
            fromAyah: int.fromEnvironment('FIRST', defaultValue: 1),
            toAyah: int.fromEnvironment('LAST', defaultValue: 7),
          ),
          policy: const SessionPolicy(
            confirm: Confirm.nextWord,
            minConfidence: .8,
            countSelfCorrections: false,
          ),
        );
        final clock = Stopwatch()..start();
        void report(TilawaEvent e) {
          print('${tier.name} ${clock.elapsedMilliseconds}ms ${e.json}');
        }

        final events = session.events.listen(report);
        try {
          for (var offset = 0; offset < bytes.length; offset += 3200) {
            final size = ((bytes.length - offset) ~/ 2).clamp(0, 1600);
            final frame = Float32List.fromList(
              List.generate(
                size,
                (i) => pcm.getInt16(offset + 2 * i, Endian.little) / 32768,
              ),
            );
            await session.pushAudio(frame);
            final wait =
                (offset ~/ 32 + size ~/ 16) - clock.elapsedMilliseconds;
            if (wait > 0)
              await Future<void>.delayed(Duration(milliseconds: wait));
          }
          for (final e in await session.end()) {
            report(e);
          }
        } finally {
          await events.cancel();
          await session.dispose();
        }
      } finally {
        await engine.dispose();
      }
    }
  }, skip: input.isEmpty && url.isEmpty, timeout: const Timeout(Duration(minutes: 30)));
}
