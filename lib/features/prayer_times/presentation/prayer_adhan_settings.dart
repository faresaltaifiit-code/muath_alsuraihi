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
      AdhanVoice.muath || AdhanVoice.muathTakbeer => 'معاذ السريحي',
      AdhanVoice.nafis || AdhanVoice.nafisTakbeer => 'أحمد النفيس',
      AdhanVoice.system => 'إشعار الجوال العادي',
    };

String adhanChoiceLabel(AdhanVoice voice) => switch (voice) {
      AdhanVoice.muath || AdhanVoice.nafis => '${adhanVoiceLabel(voice)} · أذان كامل',
      AdhanVoice.muathTakbeer || AdhanVoice.nafisTakbeer => '${adhanVoiceLabel(voice)} · أول تكبيرتين',
      AdhanVoice.system => adhanVoiceLabel(voice),
    };

/// Separate, short-lived audio; never enqueue a preview in the recitation player.
abstract class AdhanPreviewAudio {
  Future<void> play(AdhanVoice voice);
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
  Future<void> play(AdhanVoice voice) => playSound(voice.notificationSound!);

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
  AdhanVoice _voice = AdhanVoice.muath;
  bool _loaded = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final voice = await prayerNotificationsService.readAdhanVoice();
      if (!mounted) return;
      setState(() {
        _voice = voice;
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
      final selected = await showModalBottomSheet<AdhanVoice>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => AdhanVoicePicker(selected: _voice),
      );
      if (!mounted || selected == null || selected == _voice) return;
      await context.read<PrayerTimesProvider>().setAdhanVoice(selected);
      if (mounted) setState(() => _voice = selected);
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
        icon: Icons.volume_up_outlined,
        color: AppColors.goldAccent,
        title: 'صوت الأذان',
        subtitle: _loaded ? adhanChoiceLabel(_voice) : 'جارٍ تحميل الإعداد',
        oneLine: true,
        enabled: widget.enabled,
        trailing: const AppChevron(),
        onTap: _busy ? null : _choose,
      );
}

/// The existing bottom-sheet / ListTile / gold radio treatment. Playback is
/// an action inside each choice, not an extra settings row or a global player.
class AdhanVoicePicker extends StatefulWidget {
  const AdhanVoicePicker({super.key, required this.selected, this.preview});

  final AdhanVoice selected;
  final AdhanPreviewAudio? preview;

  @override
  State<AdhanVoicePicker> createState() => _AdhanVoicePickerState();
}

class _AdhanVoicePickerState extends State<AdhanVoicePicker>
    with WidgetsBindingObserver {
  late final AdhanPreviewAudio _audio;
  PlayerProvider? _mainPlayer;
  AdhanVoice? _playing;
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

  Future<void> _toggle(AdhanVoice voice) async {
    if (_closing) return;
    if (_playing == voice) {
      await _stop();
      return;
    }
    if (_mainPlayer?.isPlaying == true) {
      showAppMessage(context, 'أوقف التلاوة أولًا للاستماع إلى الأذان.');
      return;
    }
    final generation = ++_generation;
    setState(() => _playing = voice);
    try {
      await _audio.play(voice);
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

  Future<void> _select(AdhanVoice voice) async {
    if (_closing) return;
    _closing = true;
    await _stop();
    if (mounted) Navigator.of(context).pop(voice);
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

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('صوت الأذان',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 10),
              for (final voice in AdhanVoice.values)
                ListTile(
                  key: ValueKey('adhan-choice-${voice.name}'),
                  leading: Icon(
                    widget.selected == voice
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: widget.selected == voice ? AppColors.goldAccent : null,
                  ),
                  title: Text(adhanVoiceLabel(voice)),
                  subtitle: Text(switch (voice) {
                    AdhanVoice.muath || AdhanVoice.nafis =>
                      'أذان كامل · افتح التنبيه ليكتمل',
                    AdhanVoice.muathTakbeer || AdhanVoice.nafisTakbeer =>
                      'أول تكبيرتين فقط',
                    AdhanVoice.system => 'بنغمة الإشعارات في جوالك، دون صوت الأذان',
                  }),
                  onTap: () => _select(voice),
                  trailing: voice == AdhanVoice.system ? null : IconButton(
                    key: ValueKey('adhan-preview-${voice.name}'),
                    tooltip: '${_playing == voice ? 'إيقاف' : 'استماع إلى'} ${adhanChoiceLabel(voice)}',
                    icon: Icon(_playing == voice
                        ? Icons.stop_circle_outlined
                        : Icons.play_circle_outline_rounded),
                    onPressed: () => _toggle(voice),
                  ),
                ),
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
        icon: Icons.mosque_outlined,
        color: AppColors.goldAccent,
        title: 'الأذان الأول للجمعة',
        subtitle: _loaded
            ? 'قبل الأذان الثاني بـ $_minutes دقيقة'
            : 'جارٍ تحميل الإعداد',
        trailing: const AppChevron(),
        onTap: _busy ? null : _choose,
      );
}
