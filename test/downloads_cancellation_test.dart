import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/providers/downloads_provider.dart';

SurahModel _surah(String id) => SurahModel(
      id: id, number: 1, name: id, reciterName: '', durationSeconds: 0,
      durationText: '', audioPath: '', available: true, fileSizeBytes: 1,
      fileSizeText: '', remoteAudioUrl: 'https://example.com/$id',
    );

void main() {
  test('individual download does not undo bulk cancellation', () async {
    final started = Completer<void>();
    final continueBulk = Completer<void>();
    final attempted = <String>[];
    final saved = <String>{};
    final provider = DownloadsProvider(
      downloadAudio: (surah, {required onProgress}) async {
        attempted.add(surah.id);
        if (surah.id == 'first') {
          started.complete();
          await continueBulk.future;
          onProgress(1, 2);
        }
        saved.add(surah.id);
      },
      localFileFor: (id) async => saved.contains(id) ? File('fake.mp3') : null,
      storageUsageBytes: () async => saved.length,
    );
    addTearDown(provider.dispose);

    final bulk = provider.downloadAll([_surah('first'), _surah('second')]);
    await started.future;
    provider.cancelDownloadAll();
    await provider.download(_surah('individual'));
    continueBulk.complete();
    await bulk;

    expect(attempted, ['first', 'individual']);
    expect(provider.isDownloaded(_surah('individual')), isTrue);
    expect(provider.isDownloadingAll, isFalse);
    expect(provider.error, isNull);
  });
}
