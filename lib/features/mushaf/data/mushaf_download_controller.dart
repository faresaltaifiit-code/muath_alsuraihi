import 'package:flutter/foundation.dart';
import 'mushaf_remote_manifest.dart';
import 'mushaf_remote_store.dart';

/// One full-Mushaf download. Pause finishes the current page, then stops.
/// Verified pages on disk are the resume checkpoint, even after app restart.
class MushafDownloadController extends ChangeNotifier {
  MushafDownloadController(this.store);
  static final instance = MushafDownloadController(MushafRemoteStore.instance);
  final MushafRemoteStore store;
  final Set<int> _saved = {};
  bool ready = false, busy = false, downloading = false, stopping = false;
  String? error;
  int temporaryBytes = 0, permanentBytes = 0;
  int get completed => _saved.length;
  bool get complete => ready && completed == mushafRemotePages.length;
  int get verifiedBytes => _saved.fold(0, (sum, page) => sum + mushafRemotePages[page]!.$1);
  double get progress => verifiedBytes / MushafRemoteStore.totalBytes;

  Future<void> _scan() async {
    _saved.clear();
    for (final page in mushafRemotePages.keys) {
      if (await store.verifiedPermanent(page) != null) _saved.add(page);
    }
    permanentBytes = await store.storageBytes(permanent: true);
    temporaryBytes = await store.storageBytes(permanent: false);
    ready = true;
  }
  Future<void> refresh() async {
    if (busy) return;
    busy = true; error = null; notifyListeners();
    try { await _scan(); }
    catch (_) { ready = false; error = 'تعذّر قراءة مساحة المصحف. حاول مجددًا.'; }
    finally { busy = false; notifyListeners(); }
  }
  Future<void> downloadAll() async {
    if (busy) return;
    busy = true; downloading = true; stopping = false; error = null;
    notifyListeners();
    try {
      if (!ready) await _scan();
      for (final page in mushafRemotePages.keys) {
        if (stopping) break;
        if (_saved.contains(page)) {
          if (await store.verifiedPermanent(page) != null) continue;
          _saved.remove(page);
        }
        await store.savePermanently(page);
        _saved.add(page);
        permanentBytes = verifiedBytes;
        notifyListeners();
      }
    } catch (_) {
      error = 'توقف التحميل. تحقق من الاتصال والمساحة المتاحة ثم استكمل التحميل.';
    } finally {
      try {
        permanentBytes = await store.storageBytes(permanent: true);
        temporaryBytes = await store.storageBytes(permanent: false);
      } catch (_) { /* Keep last verified progress. */ }
      busy = false; downloading = false; stopping = false; notifyListeners();
    }
  }
  void pause() {
    if (!downloading) return;
    stopping = true; notifyListeners();
  }
  Future<void> removeDownload() async {
    if (busy) return;
    busy = true; error = null; notifyListeners();
    try { await store.deletePermanent(); await _scan(); }
    catch (_) { ready = false; error = 'تعذّر حذف التحميل. حاول مجددًا.'; }
    finally { busy = false; notifyListeners(); }
  }
}
