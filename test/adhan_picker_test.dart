import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/constants/adhan_content.dart';
import 'package:muath_alsuraihi/core/theme/app_theme.dart';
import 'package:muath_alsuraihi/features/prayer_times/presentation/prayer_adhan_settings.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:provider/provider.dart';

import 'app_fonts.dart';

class _Preview implements AdhanPreviewAudio {
  final played = <(AdhanVoice, bool)>[];
  int stops = 0;
  bool disposed = false;
  Completer<void>? _pending;

  @override
  Future<void> play(AdhanVoice voice, {required bool fajr}) {
    _finish();
    played.add((voice, fajr));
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
  setUpAll(loadAppFonts);

  for (final size in const [Size(320, 568), Size(390, 844)]) {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      testWidgets('both voices are chosen on one page on $size ${theme.brightness}', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        final audio = _Preview();
        var chosen = const AdhanVoices();
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: Builder(builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => AdhanVoicePicker(
                    selected: chosen, onChanged: (voices) => chosen = voices, preview: audio),
              ),
              child: const Text('افتح'),
            ))),
          ),
        ));
        await tester.tap(find.text('افتح'));
        await tester.pumpAndSettle();
        for (final voice in AdhanVoice.values) {
          expect(find.text(adhanVoiceLabel(voice)), findsNWidgets(2));
        }
        expect(find.text('«الصلاة خير من النوم»'), findsOneWidget);
        expect(find.textContaining('تكبير'), findsNothing);
        expect(find.byKey(const ValueKey('adhan-preview-fajr-system')), findsNothing);
        expect(tester.state<ScrollableState>(find.descendant(
            of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first).position.maxScrollExtent, 0);
        Finder marked(String key) => find.descendant(
            of: find.byKey(ValueKey(key)), matching: find.byIcon(Icons.radio_button_checked_rounded));
        expect(marked('adhan-fajr-farouq'), findsOneWidget);
        expect(marked('adhan-others-muath'), findsOneWidget);

        // Listening chooses nothing, and only one sound plays.
        await tester.tap(find.byKey(const ValueKey('adhan-preview-fajr-farouq')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('adhan-preview-others-farouq')));
        await tester.pump();
        expect(audio.played, [(AdhanVoice.farouq, true), (AdhanVoice.farouq, false)]);
        expect(find.byIcon(Icons.stop_circle_outlined), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('adhan-preview-others-farouq')));
        await tester.pump();
        expect(audio.stops, 1);
        expect(find.byIcon(Icons.stop_circle_outlined), findsNothing);
        expect(chosen, const AdhanVoices());

        // The sheet stays open for the other choice.
        await tester.tap(find.byKey(const ValueKey('adhan-fajr-nafis')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('adhan-others-system')));
        await tester.pump();
        expect(marked('adhan-fajr-nafis'), findsOneWidget);
        expect(marked('adhan-others-system'), findsOneWidget);
        expect(find.byIcon(Icons.radio_button_checked_rounded), findsNWidgets(2));
        expect(chosen, const AdhanVoices(fajr: AdhanVoice.nafis, others: AdhanVoice.system));
        await tester.tapAt(const Offset(10, 5));
        await tester.pumpAndSettle();
        expect(audio.disposed, isTrue);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('preview stops when the main player starts or sheet closes', (tester) async {
    final audio = _Preview();
    final mainPlayer = _MainPlayer();
    await tester.pumpWidget(ChangeNotifierProvider<PlayerProvider>.value(
      value: mainPlayer,
      child: MaterialApp(home: Scaffold(body: AdhanVoicePicker(
          selected: const AdhanVoices(), onChanged: (_) {}, preview: audio))),
    ));
    final nafis = find.byKey(const ValueKey('adhan-preview-others-nafis'));
    await tester.tap(nafis);
    await tester.pumpAndSettle();
    mainPlayer.setPlaying(true);
    await tester.pumpAndSettle();
    expect(audio.stops, 1);
    expect(find.byIcon(Icons.stop_circle_outlined), findsNothing);
    await tester.tap(nafis);
    await tester.pump();
    expect(audio.played, [(AdhanVoice.nafis, false)]);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(audio.disposed, isTrue);
    mainPlayer.dispose();
  });
}
