import 'package:flutter/foundation.dart';

import 'mushaf_remote_manifest.dart';
import 'mushaf_remote_store.dart';
import 'mushaf_remote_appearance_manifest.dart';
import 'mushaf_remote_appearance_store.dart';

/// Verified files on disk are the resume checkpoint.
/// Pause stops after the current verified file.
class MushafDownloadController extends ChangeNotifier {
  MushafDownloadController(this.store, {this.appearanceStore});

  static final instance = MushafDownloadController(
    MushafRemoteStore.instance,
    appearanceStore: const bool.fromEnvironment('MUSHAF_REMOTE_APPEARANCES')
        ? MushafRemoteAppearanceStore.instance
        : null,
  );

  final MushafRemoteStore store;

  /// Permanent directories must be shared with the original store.
  final MushafRemoteAppearanceStore? appearanceStore;

  final Set<int> _saved = {};
  final Set<String> _savedAppearances = {};

  bool ready = false;
  bool busy = false;
  bool downloading = false;
  bool stopping = false;

  String? error;

  int temporaryBytes = 0;
  int permanentBytes = 0;

  bool get includesAppearances => appearanceStore != null;

  int get originalCompleted => _saved.length;

  int get appearanceCompleted => _savedAppearances.length;

  int get appearanceTotal => includesAppearances
      ? 604 * MushafRemoteAppearanceStore.approvedThemes.length
      : 0;

  int get completed {
    if (!includesAppearances) return _saved.length;

    return _saved.where((page) {
      return MushafRemoteAppearanceStore.approvedThemes.every(
        (theme) => _savedAppearances.contains(
          MushafRemoteAppearanceStore.fileName(page, theme),
        ),
      );
    }).length;
  }

  bool get complete => ready && completed == mushafRemotePages.length;

  int get totalBytes =>
      MushafRemoteStore.totalBytes +
      (includesAppearances ? MushafRemoteAppearanceStore.approvedBytes : 0);

  int get verifiedBytes {
    final originalBytes = _saved.fold<int>(
      0,
      (sum, page) => sum + mushafRemotePages[page]!.$1,
    );

    final appearanceBytes = _savedAppearances.fold<int>(
      0,
      (sum, name) => sum + mushafRemoteAppearances[name]!.$1,
    );

    return originalBytes + appearanceBytes;
  }

  double get progress => verifiedBytes / totalBytes;

  Future<void> _scan() async {
    ready = false;

    _saved.clear();
    _savedAppearances.clear();

    final appearances = appearanceStore;

    for (final page in mushafRemotePages.keys) {
      if (await store.verifiedPermanent(page) != null) {
        _saved.add(page);
      }

      if (appearances != null) {
        for (final theme in MushafRemoteAppearanceStore.approvedThemes) {
          if (await appearances.verifiedPermanent(page, theme) != null) {
            _savedAppearances.add(
              MushafRemoteAppearanceStore.fileName(page, theme),
            );
          }
        }
      }
    }

    await _updateStorage();

    ready = true;
  }

  Future<void> _updateStorage() async {
    permanentBytes = await store.storageBytes(permanent: true);
    temporaryBytes = await store.storageBytes(permanent: false);
  }

  Future<void> refresh() async {
    if (busy) return;

    busy = true;
    error = null;
    notifyListeners();

    try {
      await _scan();
    } catch (_) {
      ready = false;
      error =
          '\u062a\u0639\u0630\u0651\u0631 \u0642\u0631\u0627\u0621\u0629 \u0645\u0633\u0627\u062d\u0629 \u0627\u0644\u0645\u0635\u062d\u0641. \u062d\u0627\u0648\u0644 \u0645\u062c\u062f\u062f\u064b\u0627.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> downloadAll() async {
    if (busy) return;

    busy = true;
    downloading = true;
    stopping = false;
    error = null;

    notifyListeners();

    try {
      if (!ready) await _scan();

      final appearances = appearanceStore;

      for (final page in mushafRemotePages.keys) {
        if (stopping) break;

        if (await store.verifiedPermanent(page) == null) {
          _saved.remove(page);

          await store.savePermanently(page);
        }

        _saved.add(page);
        permanentBytes = verifiedBytes;
        notifyListeners();

        if (stopping) break;

        if (appearances != null) {
          for (final theme in MushafRemoteAppearanceStore.approvedThemes) {
            if (stopping) break;

            final name = MushafRemoteAppearanceStore.fileName(page, theme);

            if (await appearances.verifiedPermanent(page, theme) == null) {
              _savedAppearances.remove(name);

              await appearances.savePermanently(page, theme);
            }

            _savedAppearances.add(name);
            permanentBytes = verifiedBytes;
            notifyListeners();
          }
        }
      }
    } catch (_) {
      error =
          '\u062a\u0648\u0642\u0641 \u0627\u0644\u062a\u062d\u0645\u064a\u0644. \u062a\u062d\u0642\u0642 \u0645\u0646 \u0627\u0644\u0627\u062a\u0635\u0627\u0644 \u0648\u0627\u0644\u0645\u0633\u0627\u062d\u0629 \u0627\u0644\u0645\u062a\u0627\u062d\u0629 \u062b\u0645 \u0627\u0633\u062a\u0643\u0645\u0644 \u0627\u0644\u062a\u062d\u0645\u064a\u0644.';
    } finally {
      try {
        await _updateStorage();
      } catch (_) {
        // Keep last verified progress.
      }

      busy = false;
      downloading = false;
      stopping = false;

      notifyListeners();
    }
  }

  void pause() {
    if (!downloading) return;

    stopping = true;
    notifyListeners();
  }

  Future<void> removeDownload() async {
    if (busy) return;

    busy = true;
    error = null;
    notifyListeners();

    try {
      // Both file types share the existing offline Mushaf directory.
      // Reading position, bookmarks and Khatma are stored separately.
      await store.deletePermanent();
      await _scan();
    } catch (_) {
      ready = false;
      error =
          '\u062a\u0639\u0630\u0651\u0631 \u062d\u0630\u0641 \u0627\u0644\u062a\u062d\u0645\u064a\u0644. \u062d\u0627\u0648\u0644 \u0645\u062c\u062f\u062f\u064b\u0627.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}
