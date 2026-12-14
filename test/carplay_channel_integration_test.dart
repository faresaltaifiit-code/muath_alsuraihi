import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/core/services/carplay_bridge.dart';
import 'package:muath_alsuraihi/data/models/surah_model.dart';
import 'package:muath_alsuraihi/providers/downloads_provider.dart';
import 'package:muath_alsuraihi/providers/favorites_provider.dart';
import 'package:muath_alsuraihi/providers/player_provider.dart';
import 'package:muath_alsuraihi/providers/recitations_provider.dart';

final _surah = SurahModel.fromJson({'id': 'kahf', 'number': 18, 'name': 'الكهف', 'audio_path': 'kahf', 'bundled': true});

class _Catalog extends RecitationsProvider {
  @override
  List<SurahModel> get surahs => [_surah];
  @override
  List<SurahModel> get specialRecitations => [];
}

class _Player extends PlayerProvider {
  int plays = 0;
  List<SurahModel>? selectedQueue;
  Completer<void>? waiting;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> playPlaylist(List<SurahModel> items, {SurahModel? initialSurah, bool shuffled = false, bool Function()? shouldAutoplay}) async {
    plays++;
    selectedQueue = items;
    await waiting?.future;
  }
}

void main() {
  testWidgets('channel publishes the real catalog and suppresses concurrent duplicate play requests', (tester) async {
    const channel = MethodChannel('com.faresaltaifi.muath_alsuraihi/carplay');
    const codec = StandardMethodCodec();
    final messenger = tester.binding.defaultBinaryMessenger;
    final player = _Player();
    final snapshots = <Map<dynamic, dynamic>>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'publishSnapshot') snapshots.add(call.arguments as Map);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final catalog = _Catalog();
    final downloads = DownloadsProvider();
    final favorites = FavoritesProvider();
    final controller = CarPlayController(catalog: catalog, downloads: downloads,
      favorites: favorites, player: player, enabledForTesting: true)..start();
    await tester.pump(const Duration(milliseconds: 300));
    expect(snapshots.single['kahfId'], 'kahf');
    expect(snapshots.single['downloads'], ['kahf']);

    Future<Object?> send(Map<String, dynamic> command) {
      final done = Completer<Object?>();
      messenger.handlePlatformMessage(channel.name, codec.encodeMethodCall(MethodCall('command', command)), (ByteData? data) {
        done.complete(codec.decodeEnvelope(data!));
      });
      return done.future;
    }
    player.waiting = Completer<void>();
    final first = send({'action': 'play', 'id': 'kahf', 'collection': 'downloads'});
    await tester.pump();
    final duplicate = send({'action': 'play', 'id': 'kahf', 'collection': 'downloads'});
    await tester.pump();
    expect(await duplicate, isFalse);
    expect(player.plays, 1);
    expect(player.selectedQueue!.single.id, 'kahf');
    player.waiting!.complete();
    await tester.pump();
    expect(await first, isTrue);
    final invalid = send({'action': 'play', 'id': 'missing', 'collection': 'downloads'});
    await tester.pump();
    expect(await invalid, isFalse);
    expect(player.plays, 1);
    controller.dispose();
    catalog.dispose();
    downloads.dispose();
    favorites.dispose();
    player.dispose();
  });
}
