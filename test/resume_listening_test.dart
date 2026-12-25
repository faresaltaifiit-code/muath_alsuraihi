import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/features/surahs/presentation/resume_listening_tile.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ListenedPlayer extends PlayerProvider {
  int resumed = 0;

  @override
  SurahModel? get lastSurah => SurahModel.fromJson(const {
    'number': 1,
    'name': 'الفاتحة',
    'duration_seconds': 45,
  });

  @override
  Duration get lastPosition => const Duration(seconds: 12);

  @override
  Future<void> resumeLast({bool Function()? shouldAutoplay}) async => resumed++;
}

void main() {
  Future<void> show(WidgetTester tester, PlayerProvider player) => tester.pumpWidget(
        ChangeNotifierProvider<PlayerProvider>.value(
          value: player,
          child: const MaterialApp(
            home: Scaffold(
              body: ResumeListeningTile(padding: EdgeInsets.only(top: 12)),
            ),
          ),
        ),
      );

  testWidgets('listening goes on from where it stopped', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final player = _ListenedPlayer();
    addTearDown(player.dispose);
    await show(tester, player);
    expect(find.text('الفاتحة · 0:12'), findsOneWidget);
    await tester.tap(find.text('تابع الاستماع'));
    expect(player.resumed, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('nothing takes room before the first recitation', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final player = PlayerProvider();
    addTearDown(player.dispose);
    await show(tester, player);
    expect(find.text('تابع الاستماع'), findsNothing);
    expect(tester.getSize(find.byType(ResumeListeningTile)).height, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
