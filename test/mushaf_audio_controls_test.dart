import 'package:flutter/material.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/downloads_provider.dart';
import 'package:muath_alsuraihi/providers/favorites_provider.dart';
import 'package:muath_alsuraihi/features/player/presentation/player_screen.dart';

class FakePlayer extends PlayerProvider {
  bool active = true;
  bool playing = true;
  int closeCount = 0;
  int prepareCount = 0;
  @override
  bool get hasPlaybackInSession => active;
  @override
  bool get isPlaying => playing;
  @override
  Duration get position => const Duration(seconds: 10);
  @override
  Duration get duration => const Duration(seconds: 100);
  @override
  SurahModel? get currentSurah => active ? SurahModel.fromJson({'number': 1, 'name': 'الفاتحة'}) : null;
  @override
  Future<void> togglePlayPause() async { playing = !playing; notifyListeners(); }
  @override
  Future<void> closePlayback() async { active = false; playing = false; closeCount++; notifyListeners(); }
  @override
  Future<void> prepareSurah(SurahModel surah, {bool autoplay = false, Duration? initialPosition, bool keepCurrentPlaylist = false, bool Function()? shouldAutoplay}) async { prepareCount++; }
}

class FakeHandler extends BaseAudioHandler {
  bool paused = false;
  bool stopped = false;
  @override
  Future<void> pause() async { paused = true; }
  @override
  Future<void> stop() async { stopped = true; }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('closing saves last position before stopping and clears active session', () async {
    final handler = FakeHandler();
    final surah = SurahModel.fromJson({'number': 1, 'name': 'الفاتحة'});
    final player = PlayerProvider.forTesting(handler: handler, surah: surah, position: const Duration(seconds: 37));
    await player.closePlayback();
    expect(handler.paused, isTrue);
    expect(handler.stopped, isTrue);
    expect(player.currentSurah, isNull);
    expect(player.hasPlaybackInSession, isFalse);
    expect(player.lastSurah, surah);
    expect(player.lastPosition, const Duration(seconds: 37));
    expect((await SharedPreferences.getInstance()).getString('last_playback'), contains('37000'));
    player.dispose();
  });
  testWidgets('mini player hides with tools, pauses, resumes and closes', (tester) async {
    final player = FakePlayer();
    await tester.pumpWidget(ChangeNotifierProvider<PlayerProvider>.value(value: player,
      child: MaterialApp(home: Directionality(textDirection: TextDirection.rtl,
        child: ProfessionalMushafScreen(pageBuilder: (_, page) => Center(child: Text('page $page')),
          onListen: (_) async => null)))));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(250, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final before = tester.getTopLeft(find.text('page 1'));
    await tester.tapAt(const Offset(250, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mushaf-mini-player')), findsOneWidget);
    expect(find.byIcon(Icons.headphones), findsOneWidget);
    final shown = tester.getTopLeft(find.text('page 1'));
    expect(shown.dy, greaterThan(before.dy));
    await tester.tap(find.byTooltip('إيقاف مؤقت'));
    await tester.pumpAndSettle();
    expect(player.playing, isFalse);
    await tester.tap(find.byTooltip('استكمال التلاوة'));
    await tester.pumpAndSettle();
    expect(player.playing, isTrue);
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mushaf-mini-player')), findsOneWidget);
    for (final tooltip in ['تصغير', 'تكبير', 'إغلاق المشغل', 'إيقاف مؤقت']) {
      final rect = tester.getRect(find.byTooltip(tooltip));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(844));
    }
    expect(player.playing, isTrue);
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(250, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mushaf-mini-player')), findsNothing);
    expect(player.playing, isTrue);
    await tester.tapAt(const Offset(250, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('إغلاق المشغل'));
    await tester.pumpAndSettle();
    expect(player.closeCount, 1);
    expect(find.byKey(const ValueKey('mushaf-mini-player')), findsNothing);
    expect(find.byIcon(Icons.headphones_outlined), findsOneWidget);
    // The player has its own row, so closing it gives that space to the page.
    expect(tester.getTopLeft(find.text('page 1')).dy, lessThan(shown.dy));
    await tester.pumpWidget(const SizedBox());
    player.dispose();
  });

  testWidgets('compact layout keeps all controls visible and opens existing player without restart', (tester) async {
    final player = FakePlayer();
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider<PlayerProvider>.value(value: player),
      ChangeNotifierProvider(create: (_) => DownloadsProvider()),
      ChangeNotifierProvider(create: (_) => FavoritesProvider()),
    ], child: MaterialApp(home: Directionality(textDirection: TextDirection.rtl,
      child: ProfessionalMushafScreen(pageBuilder: (_, page) => Center(child: Text('page $page')),
        onListen: (_) async => null)))));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(160, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    final pageBefore = tester.getRect(find.text('page 1'));
    await tester.tapAt(const Offset(160, 400));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    for (final tooltip in ['تصغير', 'تكبير', 'إغلاق المشغل', 'إيقاف مؤقت']) {
      final rect = tester.getRect(find.byTooltip(tooltip));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
    }
    expect(tester.getRect(find.text('page 1')).top, greaterThan(pageBefore.top));
    final readingTop = tester.getTopLeft(find.byType(InteractiveViewer).first).dy;
    for (final label in ['إعادة الحجم', 'ملاءمة النص']) {
      final control = label == 'إعادة الحجم' ? find.byTooltip(label) : find.text(label);
      expect(control, findsOneWidget);
      final rect = tester.getRect(control);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
      expect(readingTop, greaterThanOrEqualTo(rect.bottom));
    }
    await tester.tap(find.byTooltip('تكبير'));
    await tester.pumpAndSettle();
    final zoom = tester.widget<InteractiveViewer>(find.byType(InteractiveViewer).first).transformationController!.value.getMaxScaleOnAxis();
    await tester.tap(find.text('سورة الفاتحة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(player.prepareCount, 0);
    expect(player.position, const Duration(seconds: 10));
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<InteractiveViewer>(find.byType(InteractiveViewer).first).transformationController!.value.getMaxScaleOnAxis(), zoom);
    expect(player.prepareCount, 0);
    await tester.pumpWidget(const SizedBox());
    player.dispose();
  });
}
