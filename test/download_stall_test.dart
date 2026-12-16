import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:muath_alsuraihi/core/services/audio_download_service.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';

/// Sends two bytes and goes silent, then answers the rest when asked again.
class _Client extends http.BaseClient {
  final ranges = <String?>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    ranges.add(request.headers[HttpHeaders.rangeHeader]);
    if (ranges.length == 1) {
      final silent = StreamController<List<int>>()..add([1, 2]);
      return http.StreamedResponse(silent.stream, 200, contentLength: 4);
    }
    return http.StreamedResponse(Stream.value([3, 4]), 206, contentLength: 2);
  }
}

void main() {
  test('a silent connection stops, and the next try goes on from there', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final directory = await Directory.systemTemp.createTemp('download-stall-');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => directory.path);
    addTearDown(() async {
      messenger.setMockMethodCallHandler(channel, null);
      await directory.delete(recursive: true);
    });
    final surah = SurahModel(
      id: 'one', number: 1, name: 'one', reciterName: '', durationSeconds: 0,
      durationText: '', audioPath: '', available: true, fileSizeBytes: 4,
      fileSizeText: '', remoteAudioUrl: 'https://example.com/one',
      checksum: sha256.convert([1, 2, 3, 4]).toString(),
    );
    final client = _Client();
    Future<void> download() => AudioDownloadService.download(
      surah,
      onProgress: (_, __) {},
      client: client,
      stallTimeout: const Duration(milliseconds: 200),
    );
    await expectLater(download(), throwsA(isA<TimeoutException>()));
    expect(await AudioDownloadService.localFileFor('one'), isNull);
    await download();
    expect(client.ranges, [null, 'bytes=2-']);
    expect(await (await AudioDownloadService.localFileFor('one'))!.readAsBytes(), [1, 2, 3, 4]);
  });
}
