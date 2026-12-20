import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/arabic_clock.dart';
import '../../../core/utils/arabic_count.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../../widgets/quiet_loading.dart';
import '../../khatma/data/khatma_reminder.dart';
import '../../khatma/data/khatma_store.dart';
import '../../prayer_times/presentation/prayer_settings_screen.dart';

/// What the app reminds of: one switch for the prayer and the adhkar together,
/// and the reminders that can be chosen one by one.
class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});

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
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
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
                      AppListRow(icon: icon, color: color, title: title),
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
                          : (enabled) => prayers
                              .setPreAdhanReminderMinutes(enabled ? 15 : 0),
                    ),
                    onTap: () => showPreAdhanReminderSheet(context, prayers),
                  ),
                  AppListRow(
                    icon: Icons.auto_stories_outlined,
                    color: AppColors.emerald,
                    title: 'قراءة القرآن',
                    subtitle: 'يومًا بعد يوم، بعد العصر',
                    enabled: prayers.alertsEnabled,
                    trailing: Switch(
                      key: const ValueKey('notifications-reading'),
                      value: prayers.alertsEnabled && prayers.readingReminder,
                      onChanged: !prayers.alertsEnabled
                          ? null
                          : prayers.setReadingReminder,
                    ),
                  ),
                  const _WirdReminderRow(),
                ]),
              ],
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
