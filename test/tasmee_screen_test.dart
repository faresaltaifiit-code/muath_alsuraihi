import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/features/tasmee/tasmee_screen.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/recitations_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _surah = SurahModel(
  id: 'baqara',
  number: 2,
  name: 'البقرة',
  reciterName: 'معاذ السريحي',
  durationSeconds: 1,
  durationText: '',
  audioPath: 'bundled',
  available: true,
  fileSizeBytes: 0,
  fileSizeText: '',
  isBundled: true,
);

class _Catalog extends RecitationsProvider {
  @override
  List<SurahModel> get surahs => [_surah];
}

class _Player extends PlayerProvider {
  _Player(this.events);
  final List<String> events;
  @override
  Future<void> beginTasmeeAudio(Future<void> Function() finishTasmee) async =>
      events.add('pause-player');
  @override
  void endTasmeeAudio() => events.add('release-microphone');
  @override
  Future<void> prepareSurah(
    SurahModel surah, {
    bool autoplay = false,
    Duration? initialPosition,
    bool keepCurrentPlaylist = false,
    bool Function()? shouldAutoplay,
  }) async {
    expect(surah, _surah);
    expect(autoplay, isTrue);
    events.add('play-surah');
  }
}

void main() {
  testWidgets(
    'explicit start, range, download retry, hidden Quran and listening after microphone release',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final log = <String>[];
      final player = _Player(log);
      final catalog = _Catalog();
      final messenger = tester.binding.defaultBinaryMessenger;
      const methods = MethodChannel('dev.tilawa/methods');
      const events = EventChannel('dev.tilawa/events');
      const audio = MethodChannel('com.ryanheise.audio_session');
      messenger.setMockMethodCallHandler(audio, (_) async => null);
      var attempts = 0;
      messenger.setMockStreamHandler(
        events,
        MockStreamHandler.inline(onListen: (_, _) {}),
      );
      messenger.setMockMethodCallHandler(methods, (call) async {
        log.add(call.method);
        switch (call.method) {
          case 'create':
            final options = (call.arguments as Map)['options'] as Map;
            expect(options['telemetry'], isFalse);
            expect(options['tier'], 'lite');
            expect(options['models'], 'v3');
            if (++attempts == 1) throw PlatformException(code: 'DownloadError');
            return {
              'model': jsonEncode({
                'id': 'lite',
                'sha256':
                    '532f6195f75e4801ce4f99797de891debc5dc6bde27d9cfc4d9a8ab87409533a',
                'backend': 'test',
              }),
              'capabilities': jsonEncode({
                'type': 'capabilities',
                'modelVersion': 'v3',
                'referenceVersion': 'ref-v3',
                'supported': [],
                'unsupported': [],
              }),
            };
          case 'start':
            expect((call.arguments as Map)['passage'], {
              'surah': 2,
              'fromAyah': 2,
              'toAyah': 2,
            });
            return {'id': 'tasmee-test-session', 'mode': 'memorization'};
          case 'stop':
            return <String>[];
          default:
            return null;
        }
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(methods, null);
        messenger.setMockMethodCallHandler(audio, null);
        messenger.setMockStreamHandler(events, null);
        player.dispose();
        catalog.dispose();
      });
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PlayerProvider>.value(value: player),
            ChangeNotifierProvider<RecitationsProvider>.value(value: catalog),
          ],
          child: const MaterialApp(home: TasmeeScreen()),
        ),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      await tester.tap(find.text('اختر السورة'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '٢');
      await tester.pumpAndSettle();
      await tester.tap(find.text('البقرة'));
      await tester.pumpAndSettle();
      expect(log, isEmpty);
      await tester.tap(find.text('نطاق الآيات'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '٢');
      await tester.enterText(find.byType(TextFormField).last, '٢');
      await tester.tap(find.text('اعتماد'));
      await tester.pumpAndSettle();
      expect(find.textContaining('ذَٰلِكَ'), findsNothing);
      await tester.tap(find.text('إظهار الآيات للمساعدة'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('ذَٰلِكَ', findRichText: true),
        150,
      );
      expect(
        find.textContaining('ذَٰلِكَ', findRichText: true),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(find.text('ابدأ التسميع'), -150);
      await tester.tap(find.text('ابدأ التسميع'));
      await tester.pumpAndSettle();
      expect(log, ['create']);
      expect(find.textContaining('تعذر تجهيز نموذج'), findsOneWidget);
      await tester.tap(find.text('ابدأ التسميع'));
      await tester.runAsync(() async { await Future<void>.delayed(const Duration(milliseconds: 50)); });
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(log, ['create', 'create', 'pause-player', 'start', 'listen']);
      expect(find.text('إنهاء التسميع'), findsOneWidget);
      await tester.ensureVisible(find.text('استماع'));
      await tester.tap(find.text('استماع'));
      await tester.runAsync(() async { await Future<void>.delayed(const Duration(milliseconds: 50)); });
      await tester.pumpAndSettle();
      expect(
        log,
        containsAllInOrder([
          'listen',
          'stop',
          'disposeSession',
          'release-microphone',
          'play-surah',
        ]),
      );
      final prefs = await SharedPreferences.getInstance();
      final saved =
          jsonDecode(prefs.getStringList('tasmee_sessions_v1')!.single) as Map;
      expect(saved['surah'], 2);
      expect(saved['first'], 2);
      expect(saved['last'], 2);
      await tester.tap(find.text('ابدأ التسميع'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(log.where((event) => event == 'listen'), hasLength(2));
      await tester.tap(find.text('إنهاء التسميع'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
