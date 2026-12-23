import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tilawa_sdk/tilawa_sdk.dart';

import '../../providers/player_provider.dart';
import 'tasmee_engine.dart';
import 'tasmee_quran.dart';
import 'tasmee_review.dart';

enum ListenerStage { idle, starting, listening, stopping }

/// Follows one short passage by the microphone, and stops by itself once the
/// reader is silent after its end.
class TasmeeListener extends ChangeNotifier with WidgetsBindingObserver {
  TasmeeListener(this._player, this._quran, {required this.onDone}) {
    WidgetsBinding.instance.addObserver(this);
    TasmeeEngine.retain();
  }
  final PlayerProvider _player;
  final TasmeeQuran _quran;

  /// Called with what was followed, unless the listening was cancelled.
  final void Function(TasmeeProgress progress) onDone;

  ListenerStage _stage = ListenerStage.idle;
  ListenerStage get stage => _stage;
  TasmeeProgress? progress;
  String? error;

  TilawaSession? _session;
  Microphone? _microphone;
  final _watches = <StreamSubscription<Object?>>[];
  Completer<void>? _cancelled;
  Future<void>? _starting, _stopping;
  Timer? _ending;
  bool _ownsAudio = false, _disposed = false, _drop = false, _passed = false;

  void _set(ListenerStage stage) {
    _stage = stage;
    if (!_disposed) notifyListeners();
  }

  Future<void> start(Passage passage) async {
    if (_stage != ListenerStage.idle || _disposed) return;
    progress = TasmeeProgress(_quran, passage);
    error = null;
    _drop = _passed = false;
    final cancelled = _cancelled = Completer<void>();
    _set(ListenerStage.starting);
    await (_starting = _open(passage, cancelled));
  }

  Future<void> _open(Passage passage, Completer<void> cancelled) async {
    try {
      // Cancelling must not wait for a slow download.
      final engine = await Future.any<Tilawa?>([
        TasmeeEngine.load(),
        cancelled.future.then((_) => null),
      ]);
      if (engine == null || cancelled.isCompleted) return;
      final audio = await AudioSession.instance;
      if (cancelled.isCompleted) return;
      _ownsAudio = true;
      await _player.beginTasmeeAudio(cancel);
      if (cancelled.isCompleted) return;
      _watches
        ..add(
          audio.interruptionEventStream.listen((event) {
            if (event.begin) unawaited(finish());
          }),
        )
        ..add(
          audio.becomingNoisyEventStream.listen((_) => unawaited(finish())),
        );
      final session = _session = await engine.startMemorization(
        passage,
        policy: const SessionPolicy(
          confirm: Confirm.nextWord,
          minConfidence: minMistakeConfidence,
          countSelfCorrections: false,
        ),
      );
      if (cancelled.isCompleted) return;
      _watches.add(
        session.events.listen(
          _apply,
          onError: (Object _) {
            error ??= 'توقّف الاستماع. حاول مرة أخرى.';
            unawaited(finish());
          },
          onDone: () => unawaited(finish()),
        ),
      );
      _microphone = await session.listen();
      if (cancelled.isCompleted) return;
      _set(ListenerStage.listening);
      unawaited(_keepAwake(true));
    } catch (failure) {
      if (!cancelled.isCompleted) {
        error = failure is TilawaException && failure.name == 'MicrophoneError'
            ? 'تعذر استخدام الميكروفون. تحقّق من إذن الميكروفون في الإعدادات.'
            : !TasmeeEngine.isLoaded
            ? 'تعذر تجهيز نموذج التسميع. تحقّق من الاتصال ثم أعد المحاولة.'
            : 'تعذر بدء الاستماع. حاول مرة أخرى.';
      }
    } finally {
      _starting = null;
      if (_stage == ListenerStage.starting && _stopping == null) {
        await _release();
        _set(ListenerStage.idle);
      }
    }
  }

  void _apply(TilawaEvent event) {
    final progress = this.progress;
    if (progress == null || _passed) return;
    if (event.type == 'place') {
      // The reader has gone on past the passage, into another surah.
      _passed = true;
      unawaited(finish());
      return;
    }
    final before = progress.revision;
    final at = (progress.currentAyah, progress.currentToken);
    progress.apply(event);
    // The engine tells its sounds all the while, in silence too, so only what
    // is recited begins the wait again.
    if (before != progress.revision ||
        at != (progress.currentAyah, progress.currentToken) ||
        !(_ending?.isActive ?? false)) {
      _ending?.cancel();
      if (_stage == ListenerStage.listening && progress.reachedEnd) {
        // Time to go back and correct a word.
        _ending = Timer(
          Duration(seconds: progress.isComplete ? 2 : 5),
          () => unawaited(finish()),
        );
      }
    }
    if (before != progress.revision && !_disposed) notifyListeners();
  }

  /// Ends the listening and hands over what was followed.
  Future<void> finish() => _stop(drop: false);

  /// Ends it and forgets it.
  Future<void> cancel() => _stop(drop: true);

  Future<void> _stop({required bool drop}) {
    if (drop) _drop = true;
    if (_stopping case final pending?) return pending;
    if (_stage == ListenerStage.idle) return Future.value();
    return _stopping = _close().whenComplete(() => _stopping = null);
  }

  Future<void> _close() async {
    final heard = _stage == ListenerStage.listening;
    _ending?.cancel();
    if (_cancelled case final waiting? when !waiting.isCompleted) {
      waiting.complete();
    }
    _set(ListenerStage.stopping);
    await _starting;
    await _release();
    _set(ListenerStage.idle);
    final done = progress;
    if (heard && !_drop && !_disposed && done != null) onDone(done);
  }

  Future<void> _release() async {
    unawaited(_keepAwake(false));
    final mic = _microphone;
    final session = _session;
    _microphone = null;
    _session = null;
    try {
      if (mic != null && !_drop) {
        // Queued audio can still yield the last words.
        for (final event in await mic.stop()) {
          _apply(event);
        }
      }
    } catch (_) {
      error ??= 'انقطع الميكروفون أثناء الاستماع.';
    }
    try {
      await session?.dispose();
    } catch (_) {
      /* Session already ended. */
    }
    for (final watch in _watches) {
      unawaited(watch.cancel());
    }
    _watches.clear();
    if (!_ownsAudio) return;
    _ownsAudio = false;
    try {
      await (await AudioSession.instance).configure(
        AudioSessionConfiguration.music(),
      );
    } catch (_) {
      /* The next playback sets it again. */
    } finally {
      _player.endTasmeeAudio();
    }
  }

  static const _screen = MethodChannel(
    'com.faresaltaifi.muath_alsuraihi/screen',
  );

  static Future<void> _keepAwake(bool awake) async {
    try {
      await _screen.invokeMethod<void>('keepAwake', awake);
    } on MissingPluginException {
      // The channel exists on phones only.
    } on PlatformException {
      // The screen follows the system setting.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // An iOS permission prompt temporarily makes the app inactive.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      unawaited(cancel());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(cancel().whenComplete(TasmeeEngine.release));
    super.dispose();
  }
}
