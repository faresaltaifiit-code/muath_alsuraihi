import 'package:flutter/foundation.dart';
import 'dart:io';

import '../core/services/audio_download_service.dart';
import '../core/constants/retired_audio.dart';
import '../data/models/surah_model.dart';

class DownloadsProvider extends ChangeNotifier {
  DownloadsProvider({
    Future<void> Function(SurahModel, {required void Function(int, int?) onProgress})? downloadAudio,
    Future<File?> Function(String)? localFileFor,
    Future<int> Function()? storageUsageBytes,
  }) : _downloadAudio = downloadAudio ?? AudioDownloadService.download,
       _localFileFor = localFileFor ?? AudioDownloadService.localFileFor,
       _storageUsageBytes = storageUsageBytes ?? AudioDownloadService.storageUsageBytes;

  final Future<void> Function(SurahModel, {required void Function(int, int?) onProgress}) _downloadAudio;
  final Future<File?> Function(String) _localFileFor;
  final Future<int> Function() _storageUsageBytes;
  final Map<String, _DownloadProgress> _progress = {};
  Set<String> _downloadedIds = {};
  String? _error;
  int _storageBytes = 0;
  bool _isDownloadingAll = false;
  bool _cancelDownloadAll = false;
  int _downloadAllTotal = 0;
  int _downloadAllCompleted = 0;
  int _downloadAllExpectedBytes = 0;
  int _downloadAllCurrentReceived = 0;
  int? _downloadAllCurrentTotal;

  bool get isReady => _ready;
  bool _ready = false;
  String? get error => _error;
  int get storageBytes => _storageBytes;
  bool get isDownloadingAll => _isDownloadingAll;
  double? get downloadAllProgress {
    if (_downloadAllTotal == 0) return null;
    final currentFraction =
        _downloadAllCurrentTotal == null || _downloadAllCurrentTotal == 0
            ? 0.0
            : _downloadAllCurrentReceived / _downloadAllCurrentTotal!;
    return ((_downloadAllCompleted + currentFraction) / _downloadAllTotal)
        .clamp(0.0, 1.0)
        .toDouble();
  }

  int get downloadAllTotal => _downloadAllTotal;
  int get downloadAllCompleted => _downloadAllCompleted;
  int get downloadAllExpectedBytes => _downloadAllExpectedBytes;
  void cancelDownloadAll() {
    _cancelDownloadAll = true;
    notifyListeners();
  }

  bool isDownloaded(SurahModel surah) => _downloadedIds.contains(surah.id);
  bool isDownloading(SurahModel surah) => _progress.containsKey(surah.id);
  double? progressFor(SurahModel surah) => _progress[surah.id]?.fraction;

  Future<void> load() async {
    _downloadedIds = await AudioDownloadService.downloadedAudioIds();
    for (final id in kRetiredAudioIds.intersection(_downloadedIds)) {
      try {
        await AudioDownloadService.delete(id);
      } catch (_) {
        /* Its space is freed at a later launch. */
      }
      _downloadedIds = {..._downloadedIds}..remove(id);
    }
    _storageBytes = await AudioDownloadService.storageUsageBytes();
    _ready = true;
    notifyListeners();
  }

  Future<void> download(
    SurahModel surah, {
    void Function(int received, int? total)? onProgress,
  }) async {
    if (isDownloaded(surah) || isDownloading(surah)) return;
    _error = null;
    _progress[surah.id] = const _DownloadProgress(0, null);
    notifyListeners();
    try {
      await _downloadAudio(surah, onProgress: (received, total) {
        _progress[surah.id] = _DownloadProgress(received, total);
        onProgress?.call(received, total);
        notifyListeners();
      });
      final savedFile = await _localFileFor(surah.id);
      if (savedFile == null) {
        throw StateError('The downloaded file was not found after completion.');
      }
      _downloadedIds = {..._downloadedIds, surah.id};
      _storageBytes = await _storageUsageBytes();
    } catch (_) {
      // The platform can report a late filesystem error after the final rename.
      // Reconcile with disk so a completed download is shown immediately.
      final savedFile = await _localFileFor(surah.id);
      if (savedFile != null) {
        _downloadedIds = {..._downloadedIds, surah.id};
        try {
          _storageBytes = await _storageUsageBytes();
        } catch (_) {
          // The downloaded state is still correct; refresh storage next launch.
        }
        _error = null;
      } else if (!(_isDownloadingAll && _cancelDownloadAll)) {
        _error =
            'تعذر تنزيل سورة ${surah.name}. تحقق من الاتصال ثم أعد المحاولة.';
      }
    } finally {
      _progress.remove(surah.id);
      notifyListeners();
    }
  }

  Future<void> delete(SurahModel surah) async {
    await AudioDownloadService.delete(surah.id);
    _downloadedIds = {..._downloadedIds}..remove(surah.id);
    _storageBytes = await AudioDownloadService.storageUsageBytes();
    notifyListeners();
  }

  Future<void> deleteAll() async {
    await AudioDownloadService.deleteAll();
    _downloadedIds = {};
    _storageBytes = 0;
    notifyListeners();
  }

  Future<void> downloadAll(Iterable<SurahModel> items) async {
    if (_isDownloadingAll) return;
    _cancelDownloadAll = false;
    final pending = items
        .where((item) =>
            item.available &&
            item.remoteAudioUrl?.isNotEmpty == true &&
            !isDownloaded(item))
        .toList();
    if (pending.isEmpty) {
      _error = 'كل التلاوات المتاحة محمّلة على جهازك.';
      notifyListeners();
      return;
    }

    // Give immediate feedback while checking free device storage.
    _error = null;
    _isDownloadingAll = true;
    _downloadAllTotal = pending.length;
    _downloadAllCompleted = 0;
    _downloadAllExpectedBytes = 0;
    _downloadAllCurrentReceived = 0;
    _downloadAllCurrentTotal = null;
    notifyListeners();


    _error = null;
    final availableBytes = await AudioDownloadService.availableStorageBytes();
    final requiredBytes = pending.fold<int>(
      0,
      (total, item) => total + item.fileSizeBytes,
    );
    if (availableBytes != null && availableBytes < requiredBytes) {
      _isDownloadingAll = false;
      _error = 'لا تتوفر مساحة كافية لتنزيل جميع التلاوات.';
      notifyListeners();
      return;
    }
    _isDownloadingAll = true;
    _downloadAllTotal = pending.length;
    _downloadAllCompleted = 0;
    _downloadAllExpectedBytes = requiredBytes;
    _downloadAllCurrentReceived = 0;
    _downloadAllCurrentTotal = null;
    notifyListeners();
    try {
      for (final item in pending) {
        if (_cancelDownloadAll) break;
        _downloadAllCurrentReceived = 0;
        _downloadAllCurrentTotal = null;
        notifyListeners();
        await download(
          item,
          onProgress: (received, total) {
            if (_cancelDownloadAll)
              throw StateError('Bulk download cancelled.');
            _downloadAllCurrentReceived = received;
            _downloadAllCurrentTotal = total;
          },
        );
        if (isDownloaded(item)) _downloadAllCompleted += 1;
        notifyListeners();
      }
    } finally {
      _isDownloadingAll = false;
      _cancelDownloadAll = false;
      _downloadAllCurrentReceived = 0;
      _downloadAllCurrentTotal = null;
      notifyListeners();
    }
  }

}

class _DownloadProgress {
  const _DownloadProgress(this.received, this.total);
  final int received;
  final int? total;
  double? get fraction =>
      total == null || total == 0 ? null : received / total!;
}
