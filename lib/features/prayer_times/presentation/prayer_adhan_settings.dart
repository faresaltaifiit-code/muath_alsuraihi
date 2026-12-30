import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/adhan_content.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/services/prayer_notifications_service.dart';
import '../../../providers/player_provider.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_design_widgets.dart';

String adhanVoiceLabel(AdhanVoice voice) => switch (voice) {
      AdhanVoice.muath => 'معاذ السريحي',
      AdhanVoice.nafis => 'أحمد النفيس',
      AdhanVoice.farouq => 'فاروق حضراوي',
      AdhanVoice.system => 'نغمة الجوال',
    };

String adhanVoicesLabel(AdhanVoices voices) => voices.fajr == voices.others
    ? adhanVoiceLabel(voices.others)
    : 'الفجر: ${adhanVoiceLabel(voices.fajr)} · الباقي: ${adhanVoiceLabel(voices.others)}';

/// Separate, short-lived audio; never enqueue a preview in the recitation player.
abstract class AdhanPreviewAudio {
  Future<void> play(AdhanVoice voice, {required bool fajr});
  Future<void> stop();
  Future<void> dispose();
}

class BundledAdhanPreviewAudio implements AdhanPreviewAudio {
  AudioPlayer? _player;
  StreamSubscription<AudioInterruptionEvent>? _interruptions;
  StreamSubscription<void>? _noisy;
  int _request = 0;
  bool _disposed = false;

  @override
  Future<void> play(AdhanVoice voice, {required bool fajr}) => playSound(voice.sound(fajr: fajr)!);

  /// Plays a sound that a notification uses.
  Future<void> playSound(String file) async {
    if (_disposed) return;
    final request = ++_request;
    final player = _player ??= AudioPlayer(
      handleAudioSessionActivation: false,
      handleInterruptions: false,
    );
    await player.stop();
    if (_disposed || request != _request) return;
    if (Platform.isAndroid) {
      // Android cannot decode .caf; play the same sound its notification uses.
      final name = file.replaceFirst('.caf', '');
      await player.setAudioSource(AudioSource.uri(Uri.parse(
          'android.resource://com.faresaltaifi.muathalsuraihi/raw/$name')));
    } else {
      // Beside the program itself, where iOS takes the notification's sound.
      await player.setFilePath('${File(Platform.resolvedExecutable).parent.path}/$file');
    }
    if (_disposed || request != _request) return;
    final session = await AudioSession.instance;
    if (_disposed || request != _request) return;
    _interruptions ??= session.interruptionEventStream.listen((event) {
      if (event.begin) unawaited(_stopForInterruption());
    });
    _noisy ??= session.becomingNoisyEventStream.listen((_) {
      unawaited(_stopForInterruption());
    });
    final active = await session.setActive(true);
    if (_disposed || request != _request) return;
    if (!active) throw StateError('Audio session unavailable');
    await player.play();
  }

  Future<void> _stopForInterruption() async {
    try {
      await stop();
    } catch (_) {
      // The route can dispose the preview at the same time.
    }
  }

  @override
  Future<void> stop() async {
    ++_request;
    final player = _player;
    if (!_disposed && player != null) await player.stop();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    ++_request;
    await _interruptions?.cancel();
    await _noisy?.cancel();
    await _player?.dispose();
    // Do not deactivate the shared session: the regular player may need it.
  }
}

class AdhanVoiceTile extends StatefulWidget {
  const AdhanVoiceTile({super.key, this.enabled = true});
  final bool enabled;

  @override
  State<AdhanVoiceTile> createState() => _AdhanVoiceTileState();
}

class _AdhanVoiceTileState extends State<AdhanVoiceTile> {
  AdhanVoices _voices = const AdhanVoices();
  bool _loaded = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final voices = await prayerNotificationsService.readAdhanVoices();
      if (!mounted) return;
      setState(() {
        _voices = voices;
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = false);
    }
  }

  Future<void> _choose() async {
    if (_busy) return;
    if (!_loaded) {
      await _load();
      if (!mounted || !_loaded) return;
    }
    setState(() => _busy = true);
    try {
      var chosen = _voices;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => AdhanVoicePicker(selected: _voices, onChanged: (voices) => chosen = voices),
      );
      // Both voices are saved once, when the sheet is closed.
      if (!mounted || chosen == _voices) return;
      await context.read<PrayerTimesProvider>().setAdhanVoices(chosen);
      if (mounted) setState(() => _voices = chosen);
    } catch (_) {
      if (mounted) {
        showAppMessage(context, 'تعذر تغيير صوت الأذان. حاول مرة أخرى.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppListRow(
        sign: AppSign.adhan,
        color: AppColors.goldAccent,
        title: 'صوت الأذان',
        subtitle: _loaded ? adhanVoicesLabel(_voices) : 'جارٍ تحميل الإعداد',
        oneLine: true,
        enabled: widget.enabled,
        trailing: const AppChevron(),
        onTap: _busy ? null : _choose,
      );
}

/// The existing bottom-sheet / ListTile / gold radio treatment. Playback is
/// an action inside each choice, not an extra settings row or a global player.
class AdhanVoicePicker extends StatefulWidget {
  const AdhanVoicePicker({super.key, required this.selected, required this.onChanged, this.preview});

  final AdhanVoices selected;
  final ValueChanged<AdhanVoices> onChanged;
  final AdhanPreviewAudio? preview;

  @override
  State<AdhanVoicePicker> createState() => _AdhanVoicePickerState();
}

class _AdhanVoicePickerState extends State<AdhanVoicePicker>
    with WidgetsBindingObserver {
  late final AdhanPreviewAudio _audio;
  PlayerProvider? _mainPlayer;
  late AdhanVoices _voices = widget.selected;
  ({AdhanVoice voice, bool fajr})? _playing;
  int _generation = 0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _audio = widget.preview ?? BundledAdhanPreviewAudio();
    WidgetsBinding.instance.addObserver(this);
    _mainPlayer = context.read<PlayerProvider?>();
    _mainPlayer?.addListener(_mainPlaybackChanged);
  }

  void _mainPlaybackChanged() {
    if (_mainPlayer?.isPlaying == true && _playing != null) {
      unawaited(_stop());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_stop());
  }

  Future<void> _stop() async {
    ++_generation;
    if (mounted && _playing != null) setState(() => _playing = null);
    try {
      await _audio.stop();
    } catch (_) {
      // A stop racing with route disposal must not change the saved voice.
    }
  }

  Future<void> _toggle(AdhanVoice voice, {required bool fajr}) async {
    if (_closing) return;
    final sound = (voice: voice, fajr: fajr);
    if (_playing == sound) {
      await _stop();
      return;
    }
    if (_mainPlayer?.isPlaying == true) {
      showAppMessage(context, 'أوقف التلاوة أولًا للاستماع إلى الأذان.');
      return;
    }
    final generation = ++_generation;
    setState(() => _playing = sound);
    try {
      await _audio.play(voice, fajr: fajr);
    } catch (_) {
      if (mounted && generation == _generation && !_closing) {
        showAppMessage(context, 'تعذر تشغيل صوت الأذان. حاول مرة أخرى.');
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _playing = null);
      }
    }
  }

  void _select(AdhanVoice voice, {required bool fajr}) {
    setState(() => _voices = fajr ? _voices.copyWith(fajr: voice) : _voices.copyWith(others: voice));
    widget.onChanged(_voices);
  }

  @override
  void dispose() {
    _closing = true;
    ++_generation;
    WidgetsBinding.instance.removeObserver(this);
    _mainPlayer?.removeListener(_mainPlaybackChanged);
    unawaited(_disposeAudio());
    super.dispose();
  }

  Future<void> _disposeAudio() async {
    try {
      await _audio.dispose();
    } catch (_) {
      // Disposal is independent of the user's saved notification choice.
    }
  }

  Widget _heading(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
        child: Row(children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.goldAccent, fontWeight: FontWeight.w700)),
          const SizedBox(width: 12),
          Expanded(child: Divider(color: AppColors.goldAccent.withValues(alpha: .4))),
        ]),
      );

  Widget _choice(AdhanVoice voice, {required bool fajr}) {
    final chosen = (fajr ? _voices.fajr : _voices.others) == voice;
    final playing = _playing == (voice: voice, fajr: fajr);
    final group = fajr ? 'fajr' : 'others';
    return ListTile(
      key: ValueKey('adhan-$group-${voice.name}'),
      visualDensity: const VisualDensity(vertical: -2.5),
      selected: chosen,
      selectedColor: Theme.of(context).textTheme.bodyLarge?.color,
      leading: Icon(
        chosen ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
        color: chosen ? AppColors.goldAccent : null,
      ),
      title: Text(adhanVoiceLabel(voice)),
      subtitle: fajr && voice == AdhanVoice.farouq ? const Text('«الصلاة خير من النوم»') : null,
      onTap: () => _select(voice, fajr: fajr),
      trailing: voice == AdhanVoice.system ? null : IconButton(
        key: ValueKey('adhan-preview-$group-${voice.name}'),
        tooltip: '${playing ? 'إيقاف' : 'استماع إلى'} ${adhanVoiceLabel(voice)}',
        icon: Icon(playing ? Icons.stop_circle_outlined : Icons.play_circle_outline_rounded),
        onPressed: () => _toggle(voice, fajr: fajr),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(
                  color: AppColors.trackOf(context), borderRadius: BorderRadius.circular(9)))),
              const SizedBox(height: 10),
              Text('صوت الأذان',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge),
              _heading('أذان الفجر'),
              for (final voice in const [AdhanVoice.farouq, AdhanVoice.muath, AdhanVoice.nafis, AdhanVoice.system])
                _choice(voice, fajr: true),
              _heading('باقي الصلوات'),
              for (final voice in AdhanVoice.values) _choice(voice, fajr: false),
            ],
          ),
        ),
      );
}

class FridayFirstAdhanTile extends StatefulWidget {
  const FridayFirstAdhanTile({super.key});

  @override
  State<FridayFirstAdhanTile> createState() => _FridayFirstAdhanTileState();
}

class _FridayFirstAdhanTileState extends State<FridayFirstAdhanTile> {
  static const _key = 'friday_first_adhan_minutes';
  static const _options = [15, 30, 45, 60];
  int _minutes = 60;
  bool _loaded = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final minutes = prefs.getInt(_key) ?? 60;
      if (mounted) {
        setState(() {
          _minutes = _options.contains(minutes) ? minutes : 60;
          _loaded = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loaded = false);
    }
  }

  Future<void> _choose() async {
    if (_busy) return;
    if (!_loaded) {
      await _load();
      if (!mounted || !_loaded) return;
    }
    setState(() => _busy = true);
    try {
      final selected = await showModalBottomSheet<int>(
        context: context,
        showDragHandle: true,
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('الأذان الأول للجمعة',
                    textAlign: TextAlign.center,
                    style: Theme.of(sheetContext).textTheme.titleLarge),
                const SizedBox(height: 10),
                for (final minutes in _options)
                  ListTile(
                    title: Text('$minutes دقيقة'),
                    trailing: Icon(
                      _minutes == minutes
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: _minutes == minutes ? AppColors.goldAccent : null,
                    ),
                    onTap: () => Navigator.of(sheetContext).pop(minutes),
                  ),
              ],
            ),
          ),
        ),
      );
      if (!mounted || selected == null || selected == _minutes) return;
      final prayers = context.read<PrayerTimesProvider>();
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setInt(_key, selected)) {
        throw StateError('Could not save Friday offset');
      }
      if (mounted) setState(() => _minutes = selected);
      await prayers.refreshNotifications();
    } catch (_) {
      if (mounted) {
        showAppMessage(context, 'تعذر تحديث وقت الأذان الأول. حاول مرة أخرى.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppListRow(
        sign: AppSign.adhan,
        color: AppColors.goldAccent,
        title: 'الأذان الأول للجمعة',
        subtitle: _loaded
            ? 'قبل الأذان الثاني بـ $_minutes دقيقة'
            : 'جارٍ تحميل الإعداد',
        trailing: const AppChevron(),
        onTap: _busy ? null : _choose,
      );
}
