import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/arabic_clock.dart';
import '../../../core/utils/arabic_count.dart';
import '../../../core/services/prayer_notifications_service.dart';
import '../../../providers/player_provider.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../../widgets/quiet_loading.dart';
import '../../khatma/data/khatma_reminder.dart';
import '../../khatma/data/khatma_store.dart';
import '../../prayer_times/presentation/prayer_adhan_settings.dart';
import '../../prayer_times/presentation/prayer_settings_screen.dart';

/// What the app reminds of: one switch for the prayer and the adhkar together,
/// and the reminders that can be chosen one by one.
class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});

  /// The whole page is seen at once: the five rows that only tell what comes
  /// together share the height that the rest of the page leaves.
  static const _rest = 422.0;
  static double _rowHeight(double page) =>
      ((page - _rest) / _together.length).clamp(40.0, AppListRow.usualHeight);

  static const _together = [
    (Icons.volume_up_outlined, AppColors.goldAccent, 'الأذان'),
    (Icons.wb_twilight, AppColors.goldAccent, 'أذكار الصباح'),
    (Icons.nightlight_round, AppColors.emerald, 'أذكار المساء'),
    (Icons.nights_stay_outlined, AppColors.emerald, 'أذكار النوم'),
    (Icons.menu_book_rounded, AppColors.emerald, 'سورة الكهف'),
  ];

  @override
  Widget build(BuildContext context) {
    final prayers = context.watch<PrayerTimesProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('الإشعارات والتذكيرات')),
      body: !prayers.isLoaded
          ? const QuietLoading()
          : LayoutBuilder(builder: (context, size) => ListView(
              padding: EdgeInsets.fromLTRB(18, 4, 18, 12 + MediaQuery.paddingOf(context).bottom),
              children: [
                GreenHeader(
                  icon: Icons.notifications_active_outlined,
                  title: 'الصلاة والأذكار',
                  trailing: Switch(
                    key: const ValueKey('notifications-together'),
                    value: prayers.alertsEnabled,
                    activeTrackColor: AppColors.goldAccent,
                    activeThumbColor: Colors.white,
                    onChanged: (enabled) =>
                        setPrayerAlerts(context, prayers, enabled),
                  ),
                ),
                const SizedBox(height: 12),
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 150),
                  opacity: prayers.alertsEnabled ? 1 : .5,
                  child: AppListCard(children: [
                    for (final (icon, color, title) in _together)
                      AppListRow(icon: icon, color: color, title: title,
                          height: _rowHeight(size.maxHeight - MediaQuery.paddingOf(context).bottom)),
                  ]),
                ),
                const AppSectionTitle('اختياري'),
                AppListCard(children: [
                  AppListRow(
                    icon: Icons.schedule_rounded,
                    title: 'قبل الأذان',
                    subtitle: prayers.preAdhanReminderMinutes == 0
                        ? 'تذكير هادئ قبل كل صلاة'
                        : minutesCount(prayers.preAdhanReminderMinutes),
                    enabled: prayers.alertsEnabled,
                    trailing: Switch(
                      key: const ValueKey('notifications-before-adhan'),
                      value: prayers.preAdhanReminderMinutes > 0,
                      onChanged: !prayers.alertsEnabled
                          ? null
                          : (enabled) async {
                              await prayers
                                  .setPreAdhanReminderMinutes(enabled ? 15 : 0);
                              // Turning it on shows the times at once.
                              if (enabled && context.mounted) {
                                await showPreAdhanReminderSheet(context, prayers);
                              }
                            },
                    ),
                    onTap: () => showPreAdhanReminderSheet(context, prayers),
                  ),
                  QiyamVerseRow(prayers),
                  const _WirdReminderRow(),
                ]),
              ],
            )),
    );
  }
}

/// On the night of Friday, the reminder of the night prayer recites a verse.
class QiyamVerseRow extends StatefulWidget {
  const QiyamVerseRow(this.prayers, {super.key, this.enabled});
  final PrayerTimesProvider prayers;

  /// Follows the notifications unless the page has its own choice of them.
  final bool? enabled;

  @override
  State<QiyamVerseRow> createState() => _QiyamVerseRowState();
}

class _QiyamVerseRowState extends State<QiyamVerseRow>
    with WidgetsBindingObserver {
  final _audio = BundledAdhanPreviewAudio();
  PlayerProvider? _mainPlayer;
  bool _playing = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _mainPlayer = context.read<PlayerProvider?>();
    _mainPlayer?.addListener(_mainPlaybackChanged);
  }

  void _mainPlaybackChanged() {
    if (_playing && _mainPlayer?.isPlaying == true) unawaited(_stop());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_playing && state != AppLifecycleState.resumed) unawaited(_stop());
  }

  @override
  void dispose() {
    ++_request;
    WidgetsBinding.instance.removeObserver(this);
    _mainPlayer?.removeListener(_mainPlaybackChanged);
    unawaited(_audio.dispose().catchError((Object _) {}));
    super.dispose();
  }

  Future<void> _stop() async {
    ++_request;
    if (mounted) setState(() => _playing = false);
    try {
      await _audio.stop();
    } catch (_) {
      // The page can close at the same time.
    }
  }

  Future<void> _toggle() async {
    if (_playing) return _stop();
    if (_mainPlayer?.isPlaying == true) {
      showAppMessage(context, 'أوقف التلاوة أولًا للاستماع إلى الآية.');
      return;
    }
    final request = ++_request;
    setState(() => _playing = true);
    try {
      await _audio.playSound(qiyamVerseSound);
    } catch (_) {
      if (mounted && request == _request) {
        showAppMessage(context, 'تعذر تشغيل الآية. حاول مرة أخرى.');
      }
    } finally {
      if (mounted && request == _request) setState(() => _playing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prayers = widget.prayers;
    final enabled = widget.enabled ?? prayers.alertsEnabled;
    return AppListRow(
      icon: Icons.headphones_rounded,
      color: AppColors.goldAccent,
      title: 'آية مع إشعار قيام الليل',
      subtitle: 'بصوت القارئ معاذ، كل ليلة جمعة',
      oneLine: true,
      enabled: enabled,
      footer: OutlinedButton.icon(
        key: const ValueKey('qiyam-verse-preview'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.goldAccent,
          side: BorderSide(color: AppColors.goldAccent.withValues(alpha: .5)),
          shape: const StadiumBorder(),
          minimumSize: const Size(0, 32),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          textStyle: Theme.of(context).textTheme.bodyMedium,
        ),
        icon: Icon(_playing ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 19),
        label: Text(_playing ? 'إيقاف' : 'استمع للآية'),
        onPressed: _toggle,
      ),
      trailing: Switch(
        key: const ValueKey('notifications-qiyam-verse'),
        value: enabled && prayers.qiyamVerse,
        onChanged: !enabled ? null : prayers.setQiyamVerse,
      ),
    );
  }
}

/// The daily reminder of the Khatma that is running.
class _WirdReminderRow extends StatefulWidget {
  const _WirdReminderRow();

  @override
  State<_WirdReminderRow> createState() => _WirdReminderRowState();
}

class _WirdReminderRowState extends State<_WirdReminderRow> {
  static const _evening = 20 * 60;
  KhatmaStore? _store;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(KhatmaStore.load().then((store) {
      if (mounted) {
        setState(() => _store = store);
      } else {
        store.dispose();
      }
    }));
  }

  @override
  void dispose() {
    _store?.dispose();
    super.dispose();
  }

  Future<void> _set(int? minutes) async {
    final store = _store;
    if (store == null || _busy) return;
    setState(() => _busy = true);
    try {
      await saveKhatmaWithReminder(store, minutes,
          () => store.editPlan(store.duration, reminder: minutes));
    } catch (_) {
      if (mounted) {
        showAppMessage(context, 'تعذر حفظ التذكير، تحقق من إذن الإشعارات.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickTime() async {
    final now = _store?.reminderMinutes ?? _evening;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: now ~/ 60, minute: now % 60),
    );
    if (time != null) await _set(time.hour * 60 + time.minute);
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    final active = store?.isActive ?? false;
    final minutes = store?.reminderMinutes;
    return AppListRow(
      icon: Icons.bookmark_outline,
      color: AppColors.goldAccent,
      title: 'ورد الختمة',
      subtitle: store != null && !active
          ? 'ابدأ ختمة أولًا'
          : 'كل يوم ${arabicClock((minutes ?? _evening) ~/ 60, (minutes ?? _evening) % 60)}',
      enabled: active,
      trailing: Switch(
        key: const ValueKey('notifications-wird'),
        value: active && minutes != null,
        onChanged: !active || _busy
            ? null
            : (enabled) => _set(enabled ? _evening : null),
      ),
      onTap: _busy ? null : _pickTime,
    );
  }
}
