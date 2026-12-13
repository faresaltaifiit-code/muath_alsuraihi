import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/widgets/mini_player.dart';

class _Handler extends BaseAudioHandler {
  bool stopped = false;
  @override
  Future<void> stop() async { stopped = true; }
}

void main() {
  testWidgets('hiding mini player keeps audio session and position', (tester) async {
    final handler = _Handler();
    final player = PlayerProvider.forTesting(handler: handler, surah: SurahModel.fromJson({'number': 1, 'name': 'الفاتحة', 'audio_path': 'one'}), position: const Duration(seconds: 37));
    await tester.pumpWidget(ChangeNotifierProvider<PlayerProvider>.value(value: player, child: const MaterialApp(home: Scaffold(body: MiniPlayer()))));
    await tester.tap(find.byTooltip('إخفاء المشغل'));
    await tester.pump();
    expect(player.miniPlayerVisible, isFalse);
    expect(player.position, const Duration(seconds: 37));
    expect(player.currentSurah, isNotNull);
    expect(handler.stopped, isFalse);
    player.dispose();
  });
}
