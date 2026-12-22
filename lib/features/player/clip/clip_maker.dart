import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show Canvas;

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/mp3_frames.dart';
import '../../tasmee/ayah_audio.dart';
import 'clip_art.dart';
import 'clip_plan.dart';
import 'clip_sound.dart';

/// The recording of the chosen ayahs as plain samples, and what was measured.
typedef ClipTake = ({int from, int to, String pcm, int rate, int channels, ClipSound sound});

/// Makes the video on the phone, with the phone's own encoder. Everything it
/// writes is in one folder, which never holds more than the last clip.
class ClipMaker {
  ClipMaker({Future<Directory> Function()? cache}) : _cache = cache ?? getTemporaryDirectory;

  static const channel = MethodChannel('com.faresaltaifi.muath_alsuraihi/clip');

  final Future<Directory> Function() _cache;

  /// Also what the preview plays, so that the ayahs are fetched once.
  late final recordings = AyahRecordings(cache: _folder);
  ({int from, int to, Future<ClipTake> take})? _take;

  Future<Directory> _folder() async => Directory('${(await _cache()).path}/clip');

  /// Fetches and measures the ayahs, unless they are still at hand.
  Future<ClipTake> prepare(ClipPlan plan, int from, int to) {
    final kept = _take;
    if (kept != null && kept.from == from && kept.to == to) return kept.take;
    // An older one still under way ends on its own files, or without them.
    final take = _prepare(plan, from, to);
    final mine = _take = (from: from, to: to, take: take);
    take.then<void>((_) {}, onError: (_) {
      if (_take == mine) _take = null;
    });
    return take;
  }

  Future<ClipTake> _prepare(ClipPlan plan, int from, int to) async {
    final folder = await _folder();
    if (await folder.exists()) await folder.delete(recursive: true);
    await folder.create(recursive: true);
    final cut = plan.cut(from, to);
    final mp3 = File.fromUri(await recordings.find(cut, plan.surah));
    final bytes = await mp3.readAsBytes();
    // Counted from the end, which no tag or index has moved.
    final starts = [
      for (final at in mp3Times(bytes, [
        for (final piece in plan.pieces.sublist(from, to + 1)) bytes.length - (cut.end - piece.clip.start),
      ]).at)
        at.inMicroseconds / 1e6,
    ];
    final pcm = '${folder.path}/sound_${from}_$to.pcm';
    final format = (await channel.invokeMapMethod<String, int>('decode', {'from': mp3.path, 'to': pcm}))!;
    final rate = format['rate']!, channels = format['channels']!;
    final sound = await _measure(pcm, rate, channels, starts);
    // Silence under the ending, so that sound and picture are of one length.
    await File(pcm).writeAsBytes(Uint8List(ClipSound.ending * rate * channels * 2), mode: FileMode.append);
    return (from: from, to: to, pcm: pcm, rate: rate, channels: channels, sound: sound);
  }

  // Apart, so that only these go to the other isolate.
  static Future<ClipSound> _measure(String pcm, int rate, int channels, List<double> starts) =>
      Isolate.run(() {
        final bytes = File(pcm).readAsBytesSync();
        return ClipSound(bytes.buffer.asInt16List(bytes.offsetInBytes, bytes.length ~/ 2), rate, channels, starts);
      });

  /// The path of the finished video. [onProgress] hears how much is done, 0–1.
  Future<String> make(ClipTake take, ClipArt art, {required void Function(double) onProgress}) async {
    final stops = _stops;
    try {
      return await _make(take, art, () => stops != _stops, onProgress);
    } catch (_) {
      // Its files may be gone, as when the phone runs out of room.
      if (stops == _stops) _take = null;
      rethrow;
    }
  }

  Future<String> _make(
      ClipTake take, ClipArt art, bool Function() stopped, void Function(double) onProgress) async {
    final folder = await _folder();
    Future<String> save(String name, void Function(Canvas) paint) async {
      if (stopped()) throw StateError('stopped');
      final file = File('${folder.path}/$name.png');
      await file.writeAsBytes(await art.picture(paint));
      return file.path;
    }

    final base = await save('base', art.paintBase);
    final verses = [
      for (var piece = take.from; piece <= take.to; piece++)
        await save('verse_$piece', (canvas) => art.paintVerse(canvas, piece)),
      await save('end', art.paintEnd),
    ];
    if (stopped()) throw StateError('stopped');
    channel.setMethodCallHandler((call) async {
      if (call.method == 'progress') onProgress((call.arguments as int) / 100);
    });
    final width = ClipArt.size.width;
    try {
      return (await channel.invokeMethod<String>('make', {
        'to': '${folder.path}/moeen.mp4',
        'pcm': take.pcm,
        'rate': take.rate,
        'channels': take.channels,
        'base': base,
        'verses': verses,
        'fps': ClipSound.fps,
        'frames': take.sound.allFrames,
        'shows': take.sound.shows,
        'levels': take.sound.allLevels,
        'bars': [
          ClipArt.bars.left / width,
          ClipArt.bars.top / width,
          ClipArt.bars.width / width,
          ClipArt.bars.height / width,
          ClipArt.barRadius / width,
        ],
        'color': AppColors.softGold.toARGB32(),
      }))!;
    } finally {
      channel.setMethodCallHandler(null);
    }
  }

  int _stops = 0;

  Future<void> stop() {
    _stops++;
    return channel.invokeMethod<void>('stop');
  }
}
