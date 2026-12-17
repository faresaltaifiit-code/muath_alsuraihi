import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:muath_alsuraihi/core/services/hifz_repeat.dart';
import 'package:muath_alsuraihi/core/services/muath_audio_handler.dart';

const _minute = Duration(minutes: 1);

HifzPlan _plan({int first = 1, int last = 2, int each = 1, int rounds = HifzPlan.endless,
        HifzPause pause = HifzPause.none}) =>
    HifzPlan(surah: 67, name: 'الملك', first: first, last: last, each: each, rounds: rounds, pause: pause);

HifzSession _session(HifzPlan plan, {Future<HifzClip> Function(AyahKey)? find, List<AyahKey>? ayahs}) =>
    HifzSession(plan, ayahs ?? [for (var i = plan.first; i <= plan.last; i++) (67, i)],
        find ?? (ayah) async => (uri: Uri.file('/ayah${ayah.$2}.mp3'), duration: const Duration(seconds: 3)));

class _Platform extends JustAudioPlatform {
  final players = <_Player>[];
  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async {
    final player = _Player(request.id);
    players.add(player);
    return player;
  }

  @override
  Future<DisposePlayerResponse> disposePlayer(DisposePlayerRequest request) async => DisposePlayerResponse();
}

class _Player extends AudioPlayerPlatform {
  _Player(super.id);
  final _events = StreamController<PlaybackEventMessage>.broadcast();
  final loads = <List<String>>[];
  bool playing = false;

  void emit(ProcessingStateMessage state, int index, [Duration position = Duration.zero]) => _events.add(PlaybackEventMessage(
      processingState: state, updateTime: DateTime.now(), updatePosition: position,
      bufferedPosition: Duration.zero, duration: _minute, icyMetadata: null,
      currentIndex: index, androidAudioSessionId: null));

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => _events.stream;

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    List<String> uris(AudioSourceMessage source) => switch (source) {
      ConcatenatingAudioSourceMessage(:final children) => [for (final child in children) ...uris(child)],
      UriAudioSourceMessage(:final uri) => [Uri.parse(uri).pathSegments.last],
      _ => const [],
    };
    loads.add(uris(request.audioSourceMessage));
    emit(ProcessingStateMessage.ready, 0);
    return LoadResponse(duration: const Duration(seconds: 3));
  }

  @override
  Future<PlayResponse> play(PlayRequest request) async {
    playing = true;
    return PlayResponse();
  }

  @override
  Future<PauseResponse> pause(PauseRequest request) async {
    playing = false;
    return PauseResponse();
  }

  @override
  Future<SeekResponse> seek(SeekRequest request) async => SeekResponse();
  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest request) async => SetVolumeResponse();
  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest request) async => SetSpeedResponse();
  @override
  Future<SetPitchResponse> setPitch(SetPitchRequest request) async => SetPitchResponse();
  @override
  Future<SetSkipSilenceResponse> setSkipSilence(SetSkipSilenceRequest request) async => SetSkipSilenceResponse();
  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest request) async => SetLoopModeResponse();
  @override
  Future<SetShuffleModeResponse> setShuffleMode(SetShuffleModeRequest request) async => SetShuffleModeResponse();
  @override
  Future<SetShuffleOrderResponse> setShuffleOrder(SetShuffleOrderRequest request) async => SetShuffleOrderResponse();
  @override
  Future<DisposeResponse> dispose(DisposeRequest request) async => DisposeResponse();
}

void main() {
  group('order', () {
    test('every ayah, then the next round, without end', () {
      final session = _session(_plan());
      var state = const HifzState(surah: 67, ayah: 1);
      final heard = <(int, int)>[];
      for (var i = 0; i < 5; i++) {
        heard.add((state.ayah, state.round));
        state = session.after(state)!;
      }
      expect(heard, [(1, 1), (2, 1), (1, 2), (2, 2), (1, 3)]);
    });

    test('stops after the chosen rounds', () {
      final session = _session(_plan(rounds: 2));
      expect(session.after(const HifzState(surah: 67, ayah: 2, round: 1))!.round, 2);
      expect(session.after(const HifzState(surah: 67, ayah: 2, round: 2)), isNull);
    });

    test('a held ayah stays', () {
      final next = _session(_plan(rounds: 1)).after(const HifzState(surah: 67, ayah: 2, held: true))!;
      expect((next.ayah, next.held), (2, true));
    });

    test('ayahs without a recording are passed over', () {
      final session = _session(_plan(first: 1, last: 3), ayahs: [(67, 1), (67, 3)]);
      expect(session.after(const HifzState(surah: 67, ayah: 1))!.ayah, 3);
      expect(session.step(const HifzState(surah: 67, ayah: 3), -1)!.ayah, 1);
      expect(session.step(const HifzState(surah: 67, ayah: 3), 1), isNull);
    });

    test('an ayah is fetched once, and again after a failure', () async {
      var calls = 0;
      final session = _session(_plan(), find: (_) async {
        if (++calls == 1) throw StateError('offline');
        return (uri: Uri.file('/a.mp3'), duration: _minute);
      });
      await expectLater(session.clip((67, 1)), throwsStateError);
      await session.clip((67, 1));
      await session.clip((67, 1));
      expect(calls, 2);
    });
  });

  test('silence is a valid WAV of the asked length', () {
    final bytes = silentWav(const Duration(milliseconds: 1500));
    final data = ByteData.sublistView(bytes);
    expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
    expect(data.getUint32(4, Endian.little), bytes.length - 8);
    expect(data.getUint32(40, Endian.little), bytes.length - 44);
    // Two bytes a sample, 8000 samples a second.
    expect((bytes.length - 44) / 16000, 1.5);
    expect(bytes.skip(44).every((byte) => byte == 0), isTrue);
  });

  group('player', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    late _Platform platform;
    late Directory directory;
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    const audio = MethodChannel('com.ryanheise.audio_session');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 80));

    setUp(() {
      platform = _Platform();
      JustAudioPlatform.instance = platform;
      directory = Directory.systemTemp.createTempSync('hifz');
      messenger.setMockMethodCallHandler(paths, (_) async => directory.path);
      messenger.setMockMethodCallHandler(audio, (_) async => null);
    });
    tearDown(() {
      messenger.setMockMethodCallHandler(paths, null);
      messenger.setMockMethodCallHandler(audio, null);
      directory.deleteSync(recursive: true);
    });

    Future<(MuathAudioHandler, _Player)> start(HifzSession session) async {
      final handler = MuathAudioHandler();
      await handler.startHifz(session);
      await settle();
      return (handler, platform.players.last);
    }

    Future<void> end(_Player player, int index) async {
      player.emit(ProcessingStateMessage.completed, index);
      await settle();
    }

    test('repeats each ayah with a silence of its length, then the next', () async {
      final (handler, player) = await start(_session(_plan(each: 2, rounds: 1, pause: HifzPause.ayah)));
      expect(player.loads.single,
          ['ayah1.mp3', 'silence_3000.wav', 'ayah1.mp3', 'silence_3000.wav']);
      expect(handler.mediaItem.value!.title, 'الملك · الآية 1');
      expect((handler.hifz.value!.time, handler.hifz.value!.loading), (1, false));
      player.emit(ProcessingStateMessage.ready, 2);
      await settle();
      expect(handler.hifz.value!.time, 2);
      await end(player, 3);
      expect(player.loads.last.first, 'ayah2.mp3');
      expect((handler.hifz.value!.ayah, handler.hifz.value!.time), (2, 1));
      await end(player, 3);
      expect(handler.hifz.value!.done, isTrue);
      expect(handler.playbackState.value.playing, isFalse);
      // Playing again starts over.
      await handler.play();
      await settle();
      expect((handler.hifz.value!.ayah, handler.hifz.value!.done), (1, false));
    });

    test('the lock screen buttons move between ayahs', () async {
      final (handler, player) = await start(_session(_plan()));
      await handler.skipToNext();
      await settle();
      expect(handler.hifz.value!.ayah, 2);
      await handler.skipToNext();
      await settle();
      expect((handler.hifz.value!.ayah, player.loads.length), (2, 2));
      await handler.skipToPrevious();
      await settle();
      expect(handler.hifz.value!.ayah, 1);
    });

    test('holding an ayah repeats it until released', () async {
      final (handler, player) = await start(_session(_plan()));
      handler.holdHifz(true);
      await end(player, 0);
      expect((handler.hifz.value!.ayah, player.loads.length), (1, 2));
      handler.holdHifz(false);
      await end(player, 0);
      expect(handler.hifz.value!.ayah, 2);
    });

    test('a failed ayah stops and is asked again when played', () async {
      var offline = true;
      final (handler, _) = await start(_session(_plan(), find: (ayah) async {
        if (ayah.$2 == 2 && offline) throw const SocketException('offline');
        return (uri: Uri.file('/ayah${ayah.$2}.mp3'), duration: _minute);
      }));
      await handler.skipToNext();
      await settle();
      expect((handler.hifz.value!.ayah, handler.hifz.value!.failed), (2, true));
      expect(handler.playbackState.value.playing, isFalse);
      offline = false;
      await handler.play();
      await settle();
      expect((handler.hifz.value!.ayah, handler.hifz.value!.failed), (2, false));
      expect(handler.playbackState.value.playing, isTrue);
    });

    test('pausing while an ayah loads is kept, and playing waits for it', () async {
      final waiting = Completer<HifzClip>();
      final (handler, player) = await start(_session(_plan(),
          find: (ayah) => ayah.$2 == 2 ? waiting.future : Future.value((uri: Uri.file('/a.mp3'), duration: _minute))));
      unawaited(handler.skipToNext());
      await settle();
      await handler.pause();
      waiting.complete((uri: Uri.file('/b.mp3'), duration: _minute));
      await settle();
      expect((handler.hifz.value!.loading, handler.playbackState.value.playing), (false, false));
      expect(player.loads.last.single, 'b.mp3');

      final first = Completer<HifzClip>();
      unawaited(handler.startHifz(_session(_plan(), find: (_) => first.future)));
      await settle();
      await handler.play();
      expect(handler.playbackState.value.playing, isFalse);
      first.complete((uri: Uri.file('/c.mp3'), duration: _minute));
      await settle();
      expect(handler.playbackState.value.playing, isTrue);
    });

    test('stopping ends the repetition, and a new one can start', () async {
      final (handler, player) = await start(_session(_plan()));
      await handler.stop();
      expect(handler.hifz.value, isNull);
      expect(handler.mediaItem.value, isNull);
      await end(player, 0);
      expect(player.loads, hasLength(1));
      await handler.startHifz(_session(_plan(first: 5, last: 6)));
      await settle();
      expect(handler.hifz.value!.ayah, 5);
    });

    HifzSession range({bool Function()? offline}) => HifzSession(
      HifzPlan.range(surah: 67, first: 29, lastSurah: 68, last: 2, names: const {67: 'الملك', 68: 'القلم'}),
      const [(67, 29), (67, 30), (68, 1), (68, 2)],
      (ayah) async => (uri: Uri.file('/alone${ayah.$2}.mp3'), duration: _minute),
      passage: (from) async {
        if (offline?.call() ?? false) throw const SocketException('offline');
        final last = from.$1 == 67 ? 30 : 2;
        return (uri: Uri.file('/from${from.$1}-${from.$2}.mp3'), duration: _minute, marks: [
          for (var ayah = from.$2; ayah <= last; ayah++) (Duration(seconds: (ayah - from.$2) * 20), (from.$1, ayah)),
        ]);
      });

    test('the ayahs of a range are one uncut recording', () async {
      final (handler, player) = await start(range());
      expect(player.loads, [['from67-29.mp3']]);
      player.emit(ProcessingStateMessage.ready, 0, const Duration(seconds: 21));
      await settle();
      expect(handler.hifz.value!.key, (67, 30));
      expect(handler.mediaItem.value!.title, 'الملك · الآية 30');
      expect(player.loads, hasLength(1));
      // The end is known even if the last ayah was never noticed.
      await end(player, 0);
      expect((handler.hifz.value!.key, player.loads.last.single), ((68, 1), 'from68-1.mp3'));
      await end(player, 0);
      expect(handler.hifz.value!.done, isTrue);
      expect(player.loads, hasLength(2));
    });

    test('a held ayah leaves the range, and returns to it', () async {
      final (handler, player) = await start(range());
      handler.holdHifz(true);
      player.emit(ProcessingStateMessage.ready, 0, const Duration(seconds: 10));
      await settle();
      expect(player.loads, hasLength(1));
      player.emit(ProcessingStateMessage.ready, 0, const Duration(seconds: 20));
      await settle();
      expect((handler.hifz.value!.key, player.loads.last.single), ((67, 29), 'alone29.mp3'));
      await end(player, 0);
      expect(player.loads.last.single, 'alone29.mp3');
      handler.holdHifz(false);
      await end(player, 0);
      expect((handler.hifz.value!.key, player.loads.last.single), ((67, 30), 'from67-30.mp3'));
    });

    test('a chosen ayah starts its own recording, and a failure is reported', () async {
      var offline = false;
      final (handler, player) = await start(range(offline: () => offline));
      await handler.skipToNext();
      await settle();
      expect(player.loads.last.single, 'from67-30.mp3');
      await handler.skipToNext();
      await handler.skipToNext();
      await settle();
      expect(player.loads.last.single, 'from68-2.mp3');
      offline = true;
      final (other, _) = await start(range(offline: () => offline));
      expect(other.hifz.value!.failed, isTrue);
      offline = false;
      await other.play();
      await settle();
      expect((other.hifz.value!.failed, platform.players.last.loads.single.single), (false, 'from67-29.mp3'));
    });

    test('a new range replaces the running one', () async {
      final (handler, _) = await start(_session(_plan()));
      await handler.startHifz(_session(_plan(first: 9, last: 9)));
      await settle();
      expect((handler.hifz.value!.ayah, handler.mediaItem.value!.title), (9, 'الملك · الآية 9'));
    });
  });
}
