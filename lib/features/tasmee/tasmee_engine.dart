import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

import 'tasmee_quran.dart';

/// The recitation engine: one for as long as the app runs, as its makers ask.
/// On iOS every engine lives in the same JavaScript memory and on the same
/// thread until the app closes. One per visit to the screen piled up there,
/// and following stopped after a few words until the app was reopened.
abstract final class TasmeeEngine {
  static const _sha256 =
      '532f6195f75e4801ce4f99797de891debc5dc6bde27d9cfc4d9a8ab87409533a';
  static const _readyKey = 'tasmee_model_ready';

  static final download = ValueNotifier<LoadProgress?>(null);
  static Tilawa? _engine;
  static Future<Tilawa>? _loading;
  static int _users = 0;
  static _MemoryWatch? _watch;

  static bool get isLoaded => _engine != null;

  /// Pair with [release]. The engine stays for the next visit, and goes only
  /// if iOS runs short of memory while no screen uses it.
  static void retain() {
    _users++;
    if (_watch == null) {
      WidgetsBinding.instance.addObserver(_watch = _MemoryWatch());
    }
  }

  static void release() => _users--;

  static Future<void> unload() async {
    if (_users > 0) return;
    final engine = _engine;
    _engine = null;
    try {
      await engine?.dispose();
    } catch (_) {
      /* Engine already released. */
    }
  }

  @visibleForTesting
  static void reset() {
    _engine = null;
    _loading = null;
    _users = 0;
    download.value = null;
  }

  static Future<Tilawa> load() {
    if (_engine case final ready?) return Future.value(ready);
    return _loading ??= _create().whenComplete(() {
      _loading = null;
      download.value = null;
    });
  }

  static Future<Tilawa> _create() async {
    var shown = -1;
    final engine = await Tilawa.create(
      TilawaOptions(
        models: 'v3',
        tier: TilawaTier.lite,
        telemetry: false,
        onProgress: (progress) {
          final percent = (progress.fraction * 100).floor();
          if (percent == shown && progress.stage == download.value?.stage) {
            return;
          }
          shown = percent;
          download.value = progress;
        },
      ),
    );
    if (engine.capabilities.referenceVersion != TasmeeQuran.reference ||
        engine.model.sha256 != _sha256) {
      await engine.dispose();
      throw const FormatException('Unexpected Tilawa model or reference');
    }
    _engine = engine;
    await (await SharedPreferences.getInstance()).setBool(_readyKey, true);
    return engine;
  }

  /// Whether the model is on the device. The engine keeps it in the caches
  /// folder, which iOS may empty, so an earlier download is not proof enough.
  static Future<bool> isDownloaded() async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_readyKey) ?? false)) return false;
    try {
      final folder = Directory(
        '${(await getApplicationCacheDirectory()).path}/tilawa',
      );
      if (!await folder.exists()) return false;
      await for (final item in folder.list(recursive: true)) {
        if (item is File && await item.length() > 20 * 1000 * 1000) return true;
      }
      return false;
    } catch (_) {
      return true; // Unknown: trust the earlier download.
    }
  }
}

class _MemoryWatch with WidgetsBindingObserver {
  @override
  void didHaveMemoryPressure() => TasmeeEngine.unload();
}
