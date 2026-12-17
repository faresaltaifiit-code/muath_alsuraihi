import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:muath_alsuraihi/providers/favorites_provider.dart';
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
    await tester.tap(find.text('إخفاء'));
    await tester.pump();
    // A strip stays, to stop, resume or bring the player back.
    expect(find.text('إخفاء'), findsNothing);
    expect(find.text('سورة الفاتحة'), findsOneWidget);
    expect(find.byTooltip('تشغيل'), findsOneWidget);
    expect(player.position, const Duration(seconds: 37));
    expect(player.currentSurah, isNotNull);
    expect(handler.stopped, isFalse);
    await tester.tap(find.text('سورة الفاتحة'));
    await tester.pump();
    expect(find.text('إخفاء'), findsOneWidget);
    player.dispose();
  });

  test('the retired recordings leave the history and the favorites', () async {
    String item(String id) => jsonEncode({'id': id, 'number': id == 's' ? 1 : 0, 'name': id, 'audio_path': id});
    SharedPreferences.setMockInitialValues({
      'favorite_surahs': [item('khusuf'), item('s')],
    });
    final favorites = FavoritesProvider();
    await favorites.load();
    expect(favorites.favorites.map((surah) => surah.id), ['s']);
    favorites.dispose();
  });
}
