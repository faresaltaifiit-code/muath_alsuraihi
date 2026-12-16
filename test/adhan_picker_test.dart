import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/adhan_content.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/prayer_adhan_settings.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:provider/provider.dart';

class _Preview implements AdhanPreviewAudio {
  final played = <AdhanVoice>[];
  int stops = 0;
  bool disposed = false;
  Completer<void>? _pending;

  @override
  Future<void> play(AdhanVoice voice) {
    _finish();
    played.add(voice);
    return (_pending = Completer<void>()).future;
  }

  void _finish() {
    final pending = _pending;
    _pending = null;
    if (pending != null && !pending.isCompleted) pending.complete();
  }

  @override
  Future<void> stop() async {
    stops++;
    _finish();
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    _finish();
  }
}

class _MainPlayer extends PlayerProvider {
  bool active = false;
  @override
  bool get isPlaying => active;
  void setPlaying(bool value) {
    active = value;
    notifyListeners();
  }
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('preview inside choice without saving, $brightness', (tester) async {
      final audio = _Preview();
      AdhanVoice? result;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: brightness),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: Builder(builder: (context) {
            return TextButton(
              onPressed: () async {
                result = await showModalBottomSheet<AdhanVoice>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => AdhanVoicePicker(
                    selected: AdhanVoice.muath, preview: audio),
                );
              },
              child: const Text('صوت الأذان'),
            );
          })),
        ),
      ));
      await tester.tap(find.text('صوت الأذان'));
      await tester.pumpAndSettle();
      expect(find.text('معاذ السريحي'), findsNWidgets(2));
      expect(find.text('أحمد النفيس'), findsNWidgets(2));
      expect(find.text('أول تكبيرتين فقط'), findsNWidgets(2));
      expect(find.text('إشعار الجوال العادي'), findsOneWidget);
      expect(find.byKey(const ValueKey('adhan-preview-system')), findsNothing);
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsOneWidget);
      final muath = find.byKey(const ValueKey('adhan-preview-muath'));
      final nafis = find.byKey(const ValueKey('adhan-preview-nafis'));
      await tester.tap(nafis);
      await tester.pumpAndSettle();
      expect(audio.played, [AdhanVoice.nafis]);
      expect(result, isNull);
      expect(find.descendant(of: find.byKey(const ValueKey('adhan-choice-muath')),
          matching: find.byIcon(Icons.radio_button_checked_rounded)), findsOneWidget);
      await tester.tap(muath);
      await tester.pumpAndSettle();
      expect(audio.played, [AdhanVoice.nafis, AdhanVoice.muath]);
      expect(find.byIcon(Icons.stop_circle_outlined), findsOneWidget);
      await tester.tap(muath);
      await tester.pumpAndSettle();
      expect(audio.stops, 1);
      expect(find.byIcon(Icons.stop_circle_outlined), findsNothing);
      await tester.tap(nafis);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('adhan-choice-nafisTakbeer')));
      await tester.pumpAndSettle();
      expect(result, AdhanVoice.nafisTakbeer);
      expect(audio.disposed, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('preview stops when the main player starts or sheet closes', (tester) async {
    final audio = _Preview();
    final mainPlayer = _MainPlayer();
    await tester.pumpWidget(ChangeNotifierProvider<PlayerProvider>.value(
      value: mainPlayer,
      child: MaterialApp(home: Scaffold(body: AdhanVoicePicker(
          selected: AdhanVoice.muath, preview: audio))),
    ));
    final nafis = find.byKey(const ValueKey('adhan-preview-nafis'));
    await tester.tap(nafis);
    await tester.pumpAndSettle();
    mainPlayer.setPlaying(true);
    await tester.pumpAndSettle();
    expect(audio.stops, 1);
    expect(find.byIcon(Icons.stop_circle_outlined), findsNothing);
    await tester.tap(nafis);
    await tester.pump();
    expect(audio.played, [AdhanVoice.nafis]);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(audio.disposed, isTrue);
    mainPlayer.dispose();
  });
}
