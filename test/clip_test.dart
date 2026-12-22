import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/features/player/clip/clip_art.dart';
import 'package:muath_alsuraihi/features/player/clip/clip_frame.dart';
import 'package:muath_alsuraihi/features/player/clip/clip_maker.dart';
import 'package:muath_alsuraihi/features/player/clip/clip_page.dart';
import 'package:muath_alsuraihi/features/player/clip/clip_plan.dart';
import 'package:muath_alsuraihi/features/player/clip/clip_sound.dart';
import 'package:muath_alsuraihi/features/tasmee/ayah_audio.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_quran.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:provider/provider.dart';

final _times = AyahTimes(File('assets/data/ayah-times.json').readAsStringSync());
final _quran = TasmeeQuran(
  File('assets/data/quran-uthmani.txt').readAsBytesSync(),
  File('assets/data/tasmee-word-index.json').readAsStringSync(),
);

SurahModel _surah(int number) => SurahModel(
  id: 'surah_$number', number: number, name: 'الملك', reciterName: '', durationSeconds: 0, durationText: '',
  audioPath: '', available: true, fileSizeBytes: 0, fileSizeText: '',
  checksum: [for (var ayah = 1; ayah < 300; ayah++) ?_times.clip(number, ayah)].firstOrNull?.sha256,
);

ClipPlan _plan(int number) => ClipPlan(_times, _surah(number), _quran.verseCount(number));

/// A tone that falls silent for .3 s at each of [pauses].
Int16List _tone(double seconds, List<double> pauses, {int rate = 44100, int channels = 2}) {
  final out = Int16List((seconds * rate).round() * channels);
  for (var i = 0; i < out.length ~/ channels; i++) {
    final t = i / rate;
    final quiet = pauses.any((pause) => (t - pause).abs() < .15);
    for (var c = 0; c < channels; c++) {
      out[i * channels + c] = quiet ? 0 : (12000 * math.sin(2 * math.pi * 220 * t)).round();
    }
  }
  return out;
}

class _Maker extends ClipMaker {
  final prepared = <(int, int)>[];
  Object? fails;
  int stops = 0;

  @override
  Future<ClipTake> prepare(ClipPlan plan, int from, int to) async {
    prepared.add((from, to));
    if (fails case final error?) throw error;
    final sound = ClipSound(_tone(3, [1, 2]), 44100, 2, [for (var i = from; i <= to; i++) (i - from).toDouble()]);
    return (from: from, to: to, pcm: '', rate: 44100, channels: 2, sound: sound);
  }

  void Function(double)? progress;
  @override
  Future<String> make(ClipTake take, ClipArt art, {required void Function(double) onProgress}) {
    progress = onProgress;
    return Future.delayed(const Duration(seconds: 5), () => 'moeen.mp4');
  }

  @override
  Future<void> stop() async => stops++;
}

class _Audio implements AyahAudio {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  @override
  Stream<double> get progress => const Stream.empty();
  @override
  Future<void> play(AyahClip clip, {required SurahModel surah, required bool repeat, required VoidCallback onReady}) async {
    onReady();
    await Future<void>.delayed(const Duration(seconds: 3));
  }

  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

class _Player extends ChangeNotifier implements PlayerProvider {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  @override
  bool isPlaying = true;
  @override
  Future<void> beginTasmeeAudio(Future<void> Function() finishTasmee) async {
    isPlaying = false;
    finish = finishTasmee;
  }

  Future<void> Function()? finish;
  @override
  void endTasmeeAudio() => finish = null;
}

void main() {
  group('plan', () {
    test('every surah gives all its ayahs, each once, and any one fits alone', () {
      for (var number = 1; number <= 114; number++) {
        final plan = _plan(number);
        expect(plan.pieces, isNotEmpty, reason: '$number');
        // The recording of Al-Fatihah begins with its second ayah.
        var expected = number == 1 ? 2 : 1;
        for (final (index, piece) in plan.pieces.indexed) {
          expect(piece.first, expected, reason: '$number');
          expect(piece.last, greaterThanOrEqualTo(piece.first), reason: '$number');
          expect(plan.length(index, index), lessThanOrEqualTo(ClipPlan.longest), reason: '$number:${piece.first}');
          expected = piece.last + 1;
        }
        expect(expected - 1, _quran.verseCount(number), reason: '$number');
      }
    });

    test('a clip never grows past the longest, and goes as far as it can', () {
      for (final number in [2, 36, 67, 112]) {
        final plan = _plan(number);
        for (var from = 0; from < plan.pieces.length; from++) {
          final to = plan.furthest(from);
          expect(plan.length(from, to), lessThanOrEqualTo(ClipPlan.longest));
          if (to + 1 < plan.pieces.length) expect(plan.length(from, to + 1), greaterThan(ClipPlan.longest));
        }
      }
    });

    test('a cut runs from the first ayah to the last, without the basmala', () {
      final plan = _plan(67), cut = plan.cut(0, 2);
      expect(cut.start, _times.clip(67, 1)!.start);
      expect(cut.start, greaterThan(0));
      expect(cut.end, plan.pieces[2].clip.end);
      expect(cut.duration.inSeconds, inInclusiveRange(35, 39));
    });
  });

  test('every ayah is shown letter for letter as in the Mushaf text, under its own number', () {
    final source = [
      for (final line in File('assets/data/quran-uthmani.txt').readAsLinesSync())
        if (RegExp(r'^\d+\|').hasMatch(line)) line.split('|'),
    ];
    final written = {for (final [surah, ayah, text, ...] in source) (int.parse(surah), int.parse(ayah)): text};
    expect(written, hasLength(6236));
    // The words of the first ayah of all, which open the other surahs as well.
    final basmala = written[(1, 1)]!.split(' ').length;
    var seen = 0;
    for (var surah = 1; surah <= 114; surah++) {
      for (final piece in _plan(surah).pieces) {
        for (final (:number, :text) in ClipArt.versesOf(_quran, surah, piece)) {
          final whole = written[(surah, number)]!;
          final opened = number == 1 && surah != 1 && surah != 9;
          expect(text, opened ? whole.split(' ').skip(basmala).join(' ') : whole, reason: '$surah:$number');
          // What is drawn has the same letters and signs, in the same order.
          final drawn = ClipArt.ayahSpans(text, 30).map((span) => span.text).join();
          expect(drawn.replaceAll('\u00a0', ' '), text, reason: '$surah:$number');
          seen++;
        }
      }
    }
    // The recording of Al-Fatihah begins with its second ayah.
    expect(seen, 6235);
  });

  group('sound', () {
    test('changes the ayah in the pause beside its given beginning', () {
      final sound = ClipSound(_tone(6, [2, 4]), 44100, 2, [0, 2.3, 3.8]);
      expect(sound.frames, 180);
      expect(sound.changes[0], closeTo(1.95, .13));
      expect(sound.changes[1], closeTo(3.95, .13));
    });

    test('one ayah has gone before the next comes', () {
      final sound = ClipSound(_tone(6, [2, 4]), 44100, 1 * 2, [0, 2, 4]);
      final seen = [for (var frame = 0; frame < sound.frames; frame++) sound.shown(frame / ClipSound.fps)];
      expect(seen.first, (verse: 0, alpha: 1.0));
      expect(seen.last, (verse: 2, alpha: 1.0));
      for (var i = 1; i < seen.length; i++) {
        if (seen[i].verse != seen[i - 1].verse) {
          expect(seen[i].verse, seen[i - 1].verse + 1);
          expect(seen[i - 1].alpha, 0);
          expect(seen[i].alpha, lessThan(.5));
        }
      }
      expect(sound.shows.length, sound.allFrames * ClipSound.film);
      expect(sound.shows.sublist(0, 3), [0, 255, 255]);
    });

    test('the ending follows the last ayah, and takes the bars away', () {
      final sound = ClipSound(_tone(6, [2, 4]), 44100, 2, [0, 2, 4]), last = sound.frames / ClipSound.fps;
      expect(sound.seen(last - .01), (verse: 2, alpha: 1.0, bars: 1.0));
      expect(sound.seen(last + .15).verse, 2);
      expect(sound.seen(last + .15).bars, closeTo(.5, .01));
      expect(sound.seen(last + .35).verse, 3);
      expect(sound.seen(last + 1), (verse: 3, alpha: 1.0, bars: 0.0));
      expect(sound.shows.sublist(sound.shows.length - 3), [3, 255, 0]);
      expect(sound.allLevels, hasLength(sound.allFrames * ClipSound.bars));
      expect(sound.allLevels.sublist(0, sound.levels.length), sound.levels);
      expect(sound.allLevels.last, sound.levels.last);
    });

    test('the bars rise with the voice, rest in silence and are alike on both sides', () {
      final sound = ClipSound(_tone(4, [2]), 44100, 2, [0]);
      int bar(double second, int index) => sound.levels[(second * ClipSound.fps).round() * ClipSound.bars + index];
      for (final second in [.5, 1.0, 3.0]) {
        for (var i = 0; i < ClipSound.bars; i++) {
          expect(bar(second, i), bar(second, ClipSound.bars - 1 - i));
        }
      }
      int most(double second) => [for (var i = 0; i < ClipSound.bars; i++) bar(second, i)].reduce(math.max);
      expect(most(1), greaterThan(most(2.1)));
    });

    test('silence, mono, other rates and a sound of one moment break nothing', () {
      for (final (rate, channels, seconds) in [(44100, 2, 1.0), (48000, 1, 1.0), (22050, 1, 1.0), (44100, 2, .01), (44100, 2, 0.0)]) {
        final sound = ClipSound(Int16List((rate * seconds).round() * channels), rate, channels, [0, .5]);
        expect(sound.levels.length, sound.frames * ClipSound.bars);
      }
    });
  });

  test('the maker fetches the ayahs once, keeps one selection, and tries again after a fault', () async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    final folder = Directory.systemTemp.createTempSync('clip');
    addTearDown(() => folder.deleteSync(recursive: true));
    final cuts = <String>[];
    var fails = true;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(ClipMaker.channel, (call) async {
      if (call.method == 'decode') cuts.add(call.arguments['from'] as String);
      if (fails) throw PlatformException(code: 'clip_failed');
      File(call.arguments['to'] as String).writeAsBytesSync(Uint8List.sublistView(_tone(2, [])));
      return {'rate': 44100, 'channels': 2};
    });
    addTearDown(() => binding.defaultBinaryMessenger.setMockMethodCallHandler(ClipMaker.channel, null));
    final maker = ClipMaker(cache: () async => folder), plan = _plan(112);
    await expectLater(maker.prepare(plan, 0, 1), throwsA(isA<PlatformException>()));
    fails = false;
    final both = await Future.wait([maker.prepare(plan, 0, 1), maker.prepare(plan, 0, 1)]);
    expect(identical(both[0], both[1]), isTrue);
    expect(cuts, hasLength(2));
    expect(both[0].sound.changes, hasLength(1));
    // Two seconds of recitation and the silence under the ending.
    expect(File(both[0].pcm).lengthSync(), (2 + ClipSound.ending) * 44100 * 4);
    final art = ClipArt(title: '', reciter: '', logo: await ClipArt.loadLogo(), verses: [
      for (final piece in plan.pieces) ClipArt.versesOf(_quran, 112, piece),
    ]);
    // Stopped before the phone was asked to make anything.
    final stopped = expectLater(maker.make(both[0], art, onProgress: (_) {}), throwsStateError);
    fails = true;
    await maker.stop().catchError((_) {});
    await stopped;
    // A clip that fails is prepared anew the next time.
    await expectLater(maker.make(both[0], art, onProgress: (_) {}), throwsA(isA<PlatformException>()));
    fails = false;
    expect(identical(await maker.prepare(plan, 0, 1), both[0]), isFalse);
    await maker.prepare(plan, 1, 3);
    final left = Directory('${folder.path}/clip').listSync().map((file) => file.uri.pathSegments.last);
    expect(left.where((name) => name.endsWith('.pcm')), ['sound_1_3.pcm']);
    expect(left.where((name) => name.endsWith('.mp3')), hasLength(1));
  });

  testWidgets('every surah name stands clear of the arch', (tester) async {
    await tester.runAsync(() async {
      final font = FontLoader('Amiri')..addFont(rootBundle.load('assets/fonts/Amiri-Bold.ttf'));
      await font.load();
      final logo = await ClipArt.loadLogo(), arch = ClipFrame.inner(ClipArt.size);
      final names = [
        for (final surah in (jsonDecode(File('assets/data/recitations_fallback.json').readAsStringSync()) as Map)['surahs'] as List)
          (surah as Map)['name'] as String,
      ];
      expect(names, hasLength(114));
      for (final name in names) {
        final recorder = ui.PictureRecorder();
        ClipArt(title: 'سورة $name', reciter: '', logo: logo, verses: const []).paintTitle(Canvas(recorder));
        final image = await recorder.endRecording().toImage(390, 200);
        final data = (await image.toByteData())!;
        image.dispose();
        for (var y = 0; y < 200; y++) {
          for (var x = 0; x < 390; x++) {
            if (data.getUint8((y * 390 + x) * 4 + 3) < 40) continue;
            for (final away in const [Offset(-6, 0), Offset(6, 0), Offset(0, -6)]) {
              if (!arch.contains(Offset(x + .5, y + .5) + away)) fail('$name at $x, $y');
            }
          }
        }
      }
    });
  });

  test('an iPhone names no other store', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(ClipArt.stores, ['آب ستور']);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(ClipArt.stores, ['آب ستور', 'قوقل بلاي']);
  });

  test('lengths are said in Arabic', () {
    expect(clipLength(const Duration(seconds: 37)), '37 ثانية');
    expect(clipLength(const Duration(seconds: 5)), '5 ثوانٍ');
    expect(clipLength(const Duration(minutes: 1)), 'دقيقة');
    expect(clipLength(const Duration(minutes: 2, seconds: 29)), 'دقيقتان و29 ثانية');
    expect(clipLength(ClipPlan.longest), '3 دقائق');
  });

  group('page', () {
    late _Maker maker;
    late _Player player;
    final shared = <MethodCall>[];

    Future<void> open(WidgetTester tester, {int surah = 67, Size size = const Size(390, 844)}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      shared.clear();
      const share = MethodChannel('dev.fluttercommunity.plus/share');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(share, (call) async {
        shared.add(call);
        return 'done';
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(share, null));
      maker = _Maker();
      player = _Player();
      final logo = (await tester.runAsync(ClipArt.loadLogo))!;
      await tester.pumpWidget(ChangeNotifierProvider<PlayerProvider>.value(
        value: player,
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ClipPage(contents: (plan: _plan(surah), quran: _quran, logo: logo), maker: maker, audio: _Audio()),
          ),
        ),
      ));
      await tester.pump();
    }

    testWidgets('fits every phone without scrolling', (tester) async {
      for (final size in const [Size(320, 568), Size(360, 640), Size(390, 844), Size(430, 932)]) {
        await open(tester, size: size);
        expect(tester.takeException(), isNull, reason: '$size');
        expect(find.byType(Scrollable), findsNothing);
        expect(tester.getRect(find.text('مشاركة الصورة فقط')).bottom, lessThanOrEqualTo(size.height));
      }
    });

    testWidgets('a later beginning takes the end with it, and the end stops at three minutes', (tester) async {
      await open(tester);
      expect(find.text('الآية 3'), findsOneWidget);
      await tester.tap(find.byKey(const Key('clip-from')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('clip-ayah-5')));
      await tester.pumpAndSettle();
      expect(find.text('الآية 5'), findsNWidgets(2));
      await tester.tap(find.byKey(const Key('clip-to')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('clip-ayah-4')), findsNothing);
      expect(find.text('أقصى مدة للمقطع 3 دقائق'), findsOneWidget);
      final last = _plan(67).pieces[_plan(67).furthest(4)].first;
      await tester.scrollUntilVisible(find.byKey(Key('clip-ayah-$last')), 200);
      expect(find.byKey(Key('clip-ayah-${last + 1}')), findsNothing);
    });

    testWidgets('makes the clip, tells how far it is and shares it', (tester) async {
      await open(tester);
      await tester.tap(find.text('مشاركة المقطع'));
      await tester.pump();
      await tester.pump();
      expect(maker.prepared, [(0, 2)]);
      maker.progress!(.4);
      await tester.pump();
      expect(find.text('جاري تجهيز المقطع… 40%'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(shared.single.arguments['paths'], ['moeen.mp4']);
      expect(find.text('مشاركة المقطع'), findsOneWidget);
    });

    testWidgets('a cancelled clip is not shared', (tester) async {
      await open(tester);
      await tester.tap(find.text('مشاركة المقطع'));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('إلغاء'));
      await tester.pump(const Duration(seconds: 6));
      expect(maker.stops, 1);
      expect(shared, isEmpty);
    });

    testWidgets('says so when the ayahs cannot be had', (tester) async {
      await open(tester);
      maker.fails = const HttpException('offline');
      await tester.tap(find.text('مشاركة المقطع'));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('تعذّر تجهيز المقطع'), findsOneWidget);
      expect(find.text('مشاركة المقطع'), findsOneWidget);
    });

    testWidgets('a clip the phone gave up is not blamed on the internet', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await open(tester);
        await tester.tap(find.text('مشاركة المقطع'));
        await tester.pump();
        expect(find.text('ابقَ في التطبيق حتى يجهز المقطع'), findsOneWidget);
        await tester.pump(const Duration(seconds: 6));
        await tester.pump();
        maker.fails = PlatformException(code: 'clip_failed');
        await tester.tap(find.text('مشاركة المقطع'));
        await tester.pump();
        await tester.pump();
        expect(find.textContaining('لم يكتمل المقطع'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('the preview silences the recitation, and ends by itself', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const Key('clip-preview')));
      await tester.pump();
      await tester.pump();
      expect(player.isPlaying, isFalse);
      expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(seconds: 2));
      // Now the ending, as in the video.
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      expect(player.finish, isNull);
    });

    testWidgets('the recitation started again, or the page closed, ends the preview', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const Key('clip-preview')));
      await tester.pump();
      await tester.pump();
      await player.finish!();
      await tester.pump();
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      expect(player.finish, isNull);
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(find.byKey(const Key('clip-preview')));
      await tester.pump();
      await tester.pump();
      expect(player.finish, isNotNull);
      await tester.pumpWidget(const SizedBox());
      expect(player.finish, isNull);
      await tester.pump(const Duration(seconds: 3));
    });
  });
}
