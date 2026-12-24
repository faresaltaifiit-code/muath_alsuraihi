import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:muath_alsuraihi/core/constants/adhkar_audio.dart';
import 'package:muath_alsuraihi/core/services/muath_audio_handler.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Platform extends JustAudioPlatform {
  final heard = <int>[];
  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async => _Player(request.id, heard);
  @override
  Future<DisposePlayerResponse> disposePlayer(DisposePlayerRequest request) async => DisposePlayerResponse();
}

class _Player extends AudioPlayerPlatform {
  _Player(super.id, this.heard);
  final List<int> heard;
  final _events = StreamController<PlaybackEventMessage>.broadcast();
  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => _events.stream;
  @override
  Future<LoadResponse> load(LoadRequest request) async {
    final file = File.fromUri(Uri.parse((request.audioSourceMessage as UriAudioSourceMessage).uri));
    heard.add(file.lengthSync());
    _events.add(PlaybackEventMessage(
        processingState: ProcessingStateMessage.ready, updateTime: DateTime.now(), updatePosition: Duration.zero,
        bufferedPosition: Duration.zero, duration: const Duration(minutes: 4), icyMetadata: null,
        currentIndex: 0, androidAudioSessionId: null));
    return LoadResponse(duration: const Duration(minutes: 4));
  }

  @override
  Future<PlayResponse> play(PlayRequest request) async => PlayResponse();
  @override
  Future<PauseResponse> pause(PauseRequest request) async => PauseResponse();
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
}

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const session = MethodChannel('com.ryanheise.audio_session');
  late Directory directory;
  late _Platform platform;

  void build(String number) => PackageInfo.setMockInitialValues(
      appName: '', packageName: '', version: '1.1.1', buildNumber: number, buildSignature: '');

  setUp(() {
    directory = Directory.systemTemp.createTempSync('recordings');
    JustAudioPlatform.instance = platform = _Platform();
    messenger.setMockMethodCallHandler(paths, (_) async => directory.path);
    messenger.setMockMethodCallHandler(session, (_) async => null);
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(session, null);
    directory.deleteSync(recursive: true);
  });

  const prayer = kPrayerAdhkarAudio;
  File copy() => File('${directory.path}/just_audio_cache/assets/${prayer.audioPath}');
  Future<void> open() => MuathAudioHandler().loadSurah(prayer, playlist: [prayer], autoPlayNext: false);

  test('an update plays the recording it brought, not the copy of the last one', () async {
    copy()
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    build('317');
    await open();
    expect(platform.heard.single, File(prayer.audioPath).lengthSync());
  });

  test('within one build the copy is kept, and the next build drops it', () async {
    build('317');
    await open();
    copy().writeAsBytesSync([1, 2, 3]);
    await open();
    expect(platform.heard.last, 3);
    build('318');
    await open();
    expect(platform.heard.last, File(prayer.audioPath).lengthSync());
  });
}
