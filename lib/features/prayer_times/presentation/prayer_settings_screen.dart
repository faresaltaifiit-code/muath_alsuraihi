import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/services/prayer_times_service.dart';
import '../../../core/utils/arabic_count.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../../widgets/quiet_loading.dart';
import 'exact_adhan.dart';
import 'prayer_adhan_settings.dart';
import 'prayer_city_sheet.dart';

/// Everything that is set once for the prayer times, away from the times.
class PrayerSettingsScreen extends StatelessWidget {
  const PrayerSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final prayers = context.watch<PrayerTimesProvider>();
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('إعدادات المواقيت')),
      body: !prayers.isLoaded
          ? const QuietLoading()
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
              children: [
                const AppSectionTitle('الموقع'),
                AppListCard(children: [
                  PrayerCityTile(prayers: prayers),
                  AppListRow(
                    icon: Icons.my_location_rounded,
                    color: AppColors.goldAccent,
                    title: 'استخدام موقعي الحالي',
                    subtitle: 'نحدّد مدينتك مرة واحدة عند الضغط',
                    trailing: prayers.isRefreshing
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : null,
                    onTap: prayers.isRefreshing
                        ? null
                        : prayers.useCurrentLocation,
                  ),
                ]),
                if (prayers.error case final error?)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(error,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: theme.colorScheme.error)),
                  ),
                const AppSectionTitle('الأذان والتنبيهات'),
                AppListCard(children: [
                  AppListRow(
                    icon: Icons.notifications_active_outlined,
                    title: 'إشعارات الصلاة والأذكار',
                    subtitle: 'تصلك في أوقاتها',
                    trailing: Switch(
                      value: prayers.alertsEnabled,
                      onChanged: (enabled) =>
                          setPrayerAlerts(context, prayers, enabled),
                    ),
                  ),
                  const AdhanVoiceTile(),
                  AppListRow(
                    icon: Icons.notifications_none_rounded,
                    title: 'تذكير قبل الأذان',
                    subtitle: preAdhanLabel(prayers.preAdhanReminderMinutes),
                    enabled: prayers.alertsEnabled,
                    onTap: () => showPreAdhanReminderSheet(context, prayers),
                  ),
                  const FridayFirstAdhanTile(),
                  if (kDebugMode)
                    AppListRow(
                      icon: Icons.notifications_outlined,
                      title: 'اختبار إشعار بعد 10 ثوانٍ',
                      subtitle: prayers.testNotificationScheduledAt == null
                          ? 'اقفل الشاشة بعد الضغط للتحقق من وصوله.'
                          : 'تمت الجدولة — اقفل الشاشة الآن وانتظر 10 ثوانٍ.',
                      enabled: prayers.alertsEnabled,
                      onTap: prayers.sendTestNotification,
                    ),
                ]),
                const AppSectionTitle('الإقامة'),
                AppListCard(children: [
                  AppListRow(
                    icon: Icons.tune_rounded,
                    title: 'أوقات الإقامة',
                    subtitle: 'اضبطها حسب مسجدك',
                    onTap: () => showIqamaDelaysSheet(context, prayers),
                  ),
                ]),
                const AppSectionTitle('لا تصلك التنبيهات؟'),
                AppListCard(children: [
                  AppListRow(
                    icon: Icons.settings_outlined,
                    color: AppColors.goldAccent,
                    title: 'إعدادات إشعارات الجهاز',
                    subtitle: 'تأكد أنها مسموحة',
                    onTap: prayers.openNotificationSettings,
                  ),
                ]),
                const ExactAdhanTile(),
                const SizedBox(height: 16),
                Text(
                  'المواقيت على تقويم أم القرى، وتُحسب على جهازك دون إنترنت.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
    );
  }
}

String preAdhanLabel(int minutes) =>
    minutes == 0 ? 'بدون' : 'قبل الأذان بـ ${minutesCount(minutes)}';

/// The one switch of the prayer and adhkar notifications, wherever it is shown.
Future<void> setPrayerAlerts(
  BuildContext context,
  PrayerTimesProvider prayers,
  bool enabled,
) async {
  await prayers.setAlertsEnabled(enabled);
  if (!enabled || !context.mounted) return;
  if (prayers.alertsEnabled) return askForExactAdhan(context);
  if (prayers.error != 'يلزم السماح بالإشعارات لتفعيل تنبيهات الصلاة.') {
    return;
  }
  await showPrayerNotificationPermissionHelp(context, prayers);
}

/// Uses the same permission guidance wherever the unified switch is offered.
Future<void> showPrayerNotificationPermissionHelp(
  BuildContext context,
  PrayerTimesProvider prayers,
) async {
  final open = await showDialog<bool>(
    context: context,
    builder: (context) => AppDialog(icon: Icons.notifications_active_outlined,
      title: 'لا تفوّت تذكيراتك اليومية',
      content: const Text(
          'فعّل الإشعارات لتصلك تذكيرات الصلاة والأذكار في أوقاتها تلقائيًا.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('لاحقًا')),
        FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('فتح الإعدادات')),
      ],
    ),
  );
  if (open == true) await prayers.openNotificationSettings();
}

/// One reminder for every prayer.
Future<void> showPreAdhanReminderSheet(
  BuildContext context,
  PrayerTimesProvider prayers,
) async {
  final minutes = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('تذكير قبل الأذان',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge),
            Text('لكل الصلوات',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 12),
            AppListCard(children: [
              for (final minutes in const [0, 5, 10, 15])
                AppChoiceRow(
                  title: preAdhanLabel(minutes),
                  selected: prayers.preAdhanReminderMinutes == minutes,
                  onTap: () => Navigator.of(context).pop(minutes),
                ),
            ]),
          ],
        ),
      ),
    ),
  );
  if (minutes != null && minutes != prayers.preAdhanReminderMinutes) {
    await prayers.setPreAdhanReminderMinutes(minutes);
  }
}

Future<void> showIqamaDelaysSheet(
  BuildContext context,
  PrayerTimesProvider prayers,
) async {
  final values = <PrayerName, int>{
    for (final prayer in PrayerName.values)
      prayer: prayers.iqamaDelayMinutesFor(prayer),
  };
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setSheetState) {
        final text = Theme.of(context).textTheme;
        Widget step(PrayerName prayer, int by) {
          final next = values[prayer]! + by;
          return IconButton(
            tooltip: by < 0 ? 'تقليل دقيقة' : 'زيادة دقيقة',
            onPressed: next < 0 || next > 120
                ? null
                : () => setSheetState(() => values[prayer] = next),
            icon: Icon(by < 0
                ? Icons.remove_circle_outline
                : Icons.add_circle_outline),
          );
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('أوقات الإقامة',
                    textAlign: TextAlign.center, style: text.titleLarge),
                Text('كم دقيقة بعد الأذان في مسجدك؟',
                    textAlign: TextAlign.center, style: text.bodyMedium),
                const SizedBox(height: 12),
                AppListCard(children: [
                  for (final prayer in PrayerName.values)
                    ListTile(
                      contentPadding:
                          const EdgeInsetsDirectional.fromSTEB(16, 0, 6, 0),
                      title: Text(prayer.arabicName,
                          style: text.bodyLarge?.copyWith(fontSize: AppText.row, fontWeight: FontWeight.w500)),
                      subtitle: Text(
                          values[prayer] == 0
                              ? 'مع الأذان'
                              : 'بعد ${minutesCount(values[prayer]!)}',
                          style: text.bodyMedium),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          step(prayer, -1),
                          SizedBox(
                            width: 34,
                            child: Text(
                              '${values[prayer]}',
                              textAlign: TextAlign.center,
                              textDirection: TextDirection.ltr,
                              style: text.titleMedium?.copyWith(
                                  color: AppColors.goldAccent,
                                  fontFamily: AppFonts.text),
                            ),
                          ),
                          step(prayer, 1),
                        ],
                      ),
                    ),
                ]),
                const SizedBox(height: 14),
                FilledButton(
                  style: mainButtonStyle,
                  onPressed: () {
                    unawaited(prayers.setIqamaDelays(values));
                    Navigator.of(context).pop();
                  },
                  child: const Text('حفظ'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
