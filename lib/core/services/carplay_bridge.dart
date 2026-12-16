import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../data/models/surah_model.dart';
import '../constants/adhkar_audio.dart';
import '../../providers/downloads_provider.dart';
import '../../providers/favorites_provider.dart';
import '../../providers/player_provider.dart';
import '../../providers/recitations_provider.dart';

/// Builds the native catalog from the same models the phone uses.
@visibleForTesting
Map<String, Object?> buildCarPlaySnapshot({
  required List<SurahModel> surahs,
  required List<SurahModel> special,
  required List<SurahModel> favorites,
  required List<SurahModel> recent,
  required bool Function(SurahModel) isDownloaded,
  SurahModel? last,
  SurahModel? current,
  Duration lastPosition = Duration.zero,
  bool playing = false,
  bool shuffle = false,
}) {
  final byId = <String, SurahModel>{};
  for (final item in [...surahs, ...special, ...favorites, ...recent, ...kAdhkarAudio, if (last != null) last, if (current != null) current]) {
    if (item.available && item.id.isNotEmpty && item.displayName.isNotEmpty) {
      byId.putIfAbsent(item.id, () => item);
    }
  }
  List<String> ids(Iterable<SurahModel> items) =>
      items.map((e) => e.id).where(byId.containsKey).toSet().toList();
  final all = byId.values.toList();
  // Never among the recitations, where a shuffle would mix them with the Quran.
  final adhkar = ids(kAdhkarAudio);
  final kahf = surahs.where((s) => s.number == 18 && byId.containsKey(s.id));
  return {
    'version': 1,
    'tracks': [for (final item in all) {'id': item.id, 'title': item.displayName, 'durationSeconds': item.durationSeconds < 0 ? 0 : item.durationSeconds}],
    'surahs': ids(surahs),
    'special': ids(special),
    'downloads': ids(all.where((item) => !adhkar.contains(item.id) && (item.isBundled || isDownloaded(item)))),
    'adhkar': adhkar,
    'favorites': ids(favorites),
    'recent': ids(recent),
    'resumeId': byId.containsKey(last?.id) ? last?.id : null,
    'resumePositionSeconds': lastPosition.inSeconds < 0 ? 0 : lastPosition.inSeconds,
    'currentId': byId.containsKey(current?.id) ? current?.id : null,
    'kahfId': kahf.isEmpty ? null : kahf.first.id,
    'playing': playing,
    'shuffle': shuffle,
  };
}

class CarPlayController {
  CarPlayController({
    required RecitationsProvider catalog,
    required DownloadsProvider downloads,
    required FavoritesProvider favorites,
    required PlayerProvider player,
    bool? enabledForTesting,
  }) : _catalog = catalog, _downloads = downloads, _favorites = favorites,
       _player = player, _enabled = enabledForTesting ?? Platform.isIOS;

  static const _channel = MethodChannel('com.faresaltaifi.muath_alsuraihi/carplay');
  final RecitationsProvider _catalog;
  final DownloadsProvider _downloads;
  final FavoritesProvider _favorites;
  final PlayerProvider _player;
  final bool _enabled;
  Timer? _publishTimer;
  bool _busy = false;
  bool _disposed = false;
  int _generation = 0;

  void start() {
    if (!_enabled) return;
    for (final source in [_catalog, _downloads, _favorites, _player]) {
      source.addListener(_changed);
    }
    _channel.setMethodCallHandler(_handle);
    _changed();
  }

  void _changed() {
    if (_publishTimer?.isActive == true) return;
    _publishTimer = Timer(const Duration(milliseconds: 250), _publish);
  }

  Future<void> _publish() async {
    if (_disposed) return;
    final snapshot = buildCarPlaySnapshot(
      surahs: _catalog.surahs,
      special: _catalog.specialRecitations,
      favorites: _favorites.favorites,
      recent: _player.recentSurahs,
      isDownloaded: _downloads.isDownloaded,
      last: _player.lastSurah,
      current: _player.currentSurah,
      lastPosition: _player.currentSurah == null ? _player.lastPosition : _player.position,
      playing: _player.isPlaying,
      shuffle: _player.shuffleEnabled,
    );
    try {
      await _channel.invokeMethod<bool>('publishSnapshot', snapshot);
    } on MissingPluginException {
      // CarPlay is unavailable in non-iOS test environments.
    } on PlatformException {
      // A later provider change or native reconnect can retry the snapshot.
    }
  }

  List<SurahModel> get _allItems => [
        ..._catalog.surahs, ..._catalog.specialRecitations,
        ..._favorites.favorites, ..._player.recentSurahs,
      ];

  List<SurahModel> _collection(Object? name) {
    final items = switch (name) {
      'surahs' => _catalog.surahs,
      'special' => _catalog.specialRecitations,
      'favorites' => _favorites.favorites,
      'recent' => _player.recentSurahs,
      'adhkar' => kAdhkarAudio,
      'downloads' => _allItems.where(_isOnDevice).toList(),
      _ => <SurahModel>[],
    };
    return <String, SurahModel>{for (final item in items) item.id: item}.values.toList();
  }

  bool _isOnDevice(SurahModel item) => item.isBundled || _downloads.isDownloaded(item);

  Future<Object?> _handle(MethodCall call) async {
    if (call.method == 'cancelPending') {
      _generation++;
      return true;
    }
    if (call.method == 'refresh') {
      await _publish();
      return true;
    }
    if (call.method != 'command' || call.arguments is! Map || _busy) return false;
    final args = Map<String, dynamic>.from(call.arguments as Map);
    _busy = true;
    final generation = ++_generation;
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    bool active() => !_disposed && generation == _generation && DateTime.now().isBefore(deadline);
    try {
      await _player.initialize();
      if (!active()) return false;
      final action = args['action'];
      if (action == 'resume') {
        if (_player.currentSurah != null) {
          if (!_player.isPlaying) await _player.togglePlayPause();
        } else {
          if (_player.lastSurah == null) return false;
          await _player.resumeLast(shouldAutoplay: active);
        }
      } else if (action == 'play') {
        final id = args['id'];
        final matches = [..._allItems, ...kAdhkarAudio].where((item) => item.id == id && item.available);
        if (matches.isEmpty) return false;
        final item = matches.first;
        final list = _collection(args['collection']);
        if (!list.any((candidate) => candidate.id == item.id)) return false;
        // Choosing a recitation keeps the listener's current shuffle choice.
        // The evening adhkar must not follow the morning ones.
        await _player.playPlaylist(args['collection'] == 'adhkar' ? [item] : list, initialSurah: item, shouldAutoplay: active);
      } else if (action == 'shufflePlay') {
        final offline = args['offline'] == true;
        final list = _collection(args['collection'])
            .where((item) => item.available && (!offline || _isOnDevice(item)))
            .toList();
        if (list.isEmpty) return false;
        await _player.playPlaylist(list, shuffled: true, shouldAutoplay: active);
      } else if (action == 'shuffle') {
        if (args['enabled'] is! bool) return false;
        await _player.setShuffle(args['enabled'] as bool);
        _changed();
        return true;
      } else {
        return false;
      }
      _changed();
      return active() && _player.error == null;
    } catch (_) {
      return false;
    } finally {
      _busy = false;
    }
  }

  void dispose() {
    _disposed = true;
    _generation++;
    _publishTimer?.cancel();
    if (_enabled) {
      _channel.setMethodCallHandler(null);
      for (final source in [_catalog, _downloads, _favorites, _player]) {
        source.removeListener(_changed);
      }
    }
  }
}
