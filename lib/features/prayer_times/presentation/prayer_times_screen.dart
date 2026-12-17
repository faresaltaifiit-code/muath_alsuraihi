import 'dart:async';
import 'package:flutter/foundation.dart';

import 'package:flutter/material.dart';
import 'package:muath_alsuraihi/widgets/quiet_loading.dart';
import '../../../core/utils/western_digits.dart';
import '../../../core/utils/arabic_clock.dart';
import 'nafila_card.dart';
import 'prayer_adhan_settings.dart';
import 'prayer_city_sheet.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/prayer_times_service.dart';
import '../../../providers/prayer_times_provider.dart';

TextStyle _prayerDigits(TextStyle? base) => (base ?? const TextStyle()).copyWith(
      fontFamily: defaultTargetPlatform == TargetPlatform.iOS ? '.SF UI Text' : 'Roboto',
      fontFeatures: const [FontFeature.tabularFigures()],
    );

class PrayerTimesScreen extends StatefulWidget {
  const PrayerTimesScreen({super.key});

  @override
  State<PrayerTimesScreen> createState() => _PrayerTimesScreenState();
}

/// The compact entry on Home. It deliberately uses the gold time-of-day
/// treatment instead of the emerald playback treatment.
class PrayerTimesHomeStrip extends StatefulWidget {
  const PrayerTimesHomeStrip({super.key});

  @override
  State<PrayerTimesHomeStrip> createState() => _PrayerTimesHomeStripState();
}

class _PrayerTimesHomeStripState extends State<PrayerTimesHomeStrip> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final prayers = context.read<PrayerTimesProvider>();
      if (prayers.today == null && !prayers.isRefreshing) {
        unawaited(prayers.refreshPrayerTimes());
      }
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prayers = context.watch<PrayerTimesProvider>();
    final currentIqama = prayers.currentIqamaPrayer;
    final prayer = currentIqama ?? prayers.nextPrayer;
    final adhanAt = currentIqama != null
        ? prayers.today?.timeFor(currentIqama)
        : prayers.nextPrayerAt;
    final iqamaAt = prayer != null
        ? adhanAt?.add(prayers.iqamaDelayFor(prayer))
        : null;
    final target = currentIqama != null ? iqamaAt : adhanAt;
    final countdown = target?.difference(DateTime.now());
    final title = prayer != null && adhanAt != null &&
            prayer == PrayerName.dhuhr && adhanAt.weekday == DateTime.friday
        ? 'الجمعة'
        : prayer?.arabicName ??
        (prayers.isRefreshing ? 'جاري تحديث المواقيت'
            : prayers.isLoaded && !prayers.hasLocation ? 'اختر مدينتك' : 'مواقيت الصلاة');

    const ink = Color(0xFF0F3A2E);

    String formatTime(DateTime? time) {
      if (time == null) return '—';
      return arabicClock(time.hour, time.minute);
    }

    Widget timeCell(String label, DateTime? time) {
      return Column(
        children: [
          Text(label, style: const TextStyle(color: ink, fontSize: 12)),
          const SizedBox(height: 4),
          Text(
            formatTime(time),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: ink,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      );
    }

    final now = DateTime.now();
    final today = prayers.today;
    final hijri = today != null && DateUtils.isSameDay(today.date, now)
        ? today.hijriDate
        : null;
    final weekday = const ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'][now.weekday - 1];
    final gregorian = '${now.day} ${westernDigits(MaterialLocalizations.of(context).formatMonthYear(now))} م';
    Widget date(String text) => Expanded(child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(text, style: const TextStyle(
              color: ink, fontSize: 13, fontWeight: FontWeight.w500)),
        ));
    final dates = Container(
      key: const ValueKey('home-dates'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: hijri == null
          ? [date('$weekday، $gregorian')]
          : [
              date('$weekday، $hijri'),
              Container(
                width: 1, height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: ink.withValues(alpha: .25),
              ),
              date(gregorian),
            ]),
    );

    final prayerInfo = Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: ink.withValues(alpha: .14),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.access_time_rounded, color: ink),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${currentIqama != null ? "الإقامة" : "الصلاة القادمة"} · ${prayers.locationLabel}',
                style: const TextStyle(color: ink, fontSize: 11.5),
              ),
              Text(
                title,
                style: const TextStyle(
                  color: ink,
                  fontFamily: 'Amiri',
                  fontSize: 24,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final countdownInfo = Column(
      children: [
        Text(
          currentIqama != null ? 'متبقي على الإقامة' : 'متبقي على الأذان',
          textAlign: TextAlign.center,
          style: const TextStyle(color: ink, fontSize: 11.5),
        ),
        const SizedBox(height: 4),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            countdown != null && !countdown.isNegative
                ? _formatCompactDuration(countdown)
                : '--:--:--',
            style: const TextStyle(
              color: ink,
              fontSize: 23,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );

    return Semantics(
      button: true,
      label: 'مواقيت الصلاة. $title',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        child: Ink(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [Color(0xFFC9A24A), Color(0xFFECDCB6)],
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const PrayerTimesScreen(),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 280 ||
                      MediaQuery.textScalerOf(context).scale(1) > 1.4;

                  return Column(
                    children: [
                      dates,
                      const SizedBox(height: 12),
                      if (compact) ...[
                        prayerInfo,
                        const SizedBox(height: 12),
                        countdownInfo,
                      ] else
                        Row(
                          children: [
                            Expanded(child: prayerInfo),
                            const SizedBox(width: 8),
                            Expanded(child: countdownInfo),
                          ],
                        ),
                      const SizedBox(height: 8),
                      Divider(color: ink.withValues(alpha: .20)),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(child: timeCell('الأذان', adhanAt)),
                          Container(
                            width: 1,
                            height: 36,
                            color: ink.withValues(alpha: .18),
                          ),
                          Expanded(child: timeCell('الإقامة', iqamaAt)),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatCompactDuration(Duration duration) {
    final days = duration.inDays;
    final hours = (duration.inHours % 24).toString().padLeft(2, '0');
    final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return days > 0
        ? '$days يوم $hours:$minutes:$seconds'
        : '$hours:$minutes:$seconds';
  }
}

class _PrayerTimesScreenState extends State<PrayerTimesScreen> {
  Timer? _ticker;
  DateTime _calendarDay = DateUtils.dateOnly(DateTime.now());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final prayers = context.read<PrayerTimesProvider>();
      if (prayers.today == null && !prayers.isRefreshing) {
        unawaited(prayers.refreshPrayerTimes());
      }
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final day = DateUtils.dateOnly(DateTime.now());
      if (day != _calendarDay) {
        final prayers = context.read<PrayerTimesProvider>();
        if (!prayers.isRefreshing) {
          _calendarDay = day;
          unawaited(prayers.refreshPrayerTimes());
        }
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prayers = context.watch<PrayerTimesProvider>();
    final theme = Theme.of(context);
    final currentIqama = prayers.currentIqamaPrayer;
    final nextPrayer = prayers.nextPrayer;
    final highlightedPrayer = currentIqama ?? nextPrayer;
    final now = DateTime.now();
    final today = prayers.today;
    final hijriDate = today != null &&
        DateUtils.isSameDay(today.date, now)
        ? today.hijriDate
        : null;

    final adhanAt = currentIqama != null
        ? today?.timeFor(currentIqama)
        : prayers.nextPrayerAt;

    final iqamaAt = highlightedPrayer == null
        ? null
        : adhanAt?.add(prayers.iqamaDelayFor(highlightedPrayer));

    String formatTime(DateTime? value) {
      if (value == null) return '—';
      return arabicClock(value.hour, value.minute);
    }
    final countdown = currentIqama != null
        ? prayers.timeUntilIqama
        : prayers.timeUntilNextPrayer;
    return Scaffold(
      appBar: AppBar(
        title: const Text('مواقيت الصلاة'),
        leading: IconButton(
          tooltip: 'رجوع',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
      ),
      body: !prayers.isLoaded
          ? const QuietLoading()
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.location_on_outlined,
                                color: AppColors.emerald, size: 18),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(prayers.locationLabel,
                                  style: theme.textTheme.bodyMedium),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          hijriDate == null
                              ? 'التاريخ الهجري غير متاح حاليًا'
                              : '${const ["الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت", "الأحد"][now.weekday - 1]}، $hijriDate',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.brightness == Brightness.light
                                ? AppColors.forestGreen
                                : AppColors.softGold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${now.day} ${westernDigits(MaterialLocalizations.of(context).formatMonthYear(now))}',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          currentIqama != null
                              ? 'الإقامة القادمة'
                              : adhanAt != null && !DateUtils.isSameDay(adhanAt, now)
                                  ? 'الصلاة القادمة · غدًا'
                                  : 'الصلاة القادمة',
                          style: theme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 4),
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          if (highlightedPrayer != null) ...[
                            _PrayerIcon(prayer: highlightedPrayer, highlighted: false),
                            const SizedBox(width: 8),
                          ],
                          Text(highlightedPrayer == PrayerName.dhuhr && adhanAt?.weekday == DateTime.friday
                              ? 'الجمعة' : highlightedPrayer?.arabicName ??
                                  (today != null ? 'مواقيت الغد قريبًا' : prayers.hasLocation ? 'المواقيت غير متاحة' : 'اختر مدينتك'),
                          style: theme.textTheme.headlineMedium?.copyWith(
                              color: theme.brightness == Brightness.light
                                  ? AppColors.forestGreen
                                  : AppColors.softGold,
                              fontFamily: 'Amiri'),
                        ),
                        ]),
                        const SizedBox(height: 6),
                        Text(
                          _formatDuration(countdown),
                          textDirection: TextDirection.ltr,
                          style: _prayerDigits(theme.textTheme.displaySmall).copyWith(
                              color: theme.brightness == Brightness.light
                                  ? AppColors.forestGreen
                                  : AppColors.softGold),
                        ),
                        Text(currentIqama != null ? 'متبقي على الإقامة' : 'متبقي على الأذان',
                            style: theme.textTheme.bodySmall),
                        const SizedBox(height: 4),
                        if (adhanAt != null && iqamaAt != null) ...[
                          const Divider(),
                          Wrap(
                            textDirection: TextDirection.rtl,
                            alignment: WrapAlignment.center,
                            spacing: 36,
                            runSpacing: 12,
                            children: [
                              Column(
                                children: [
                                  const Text('الأذان'),
                                  Text(formatTime(adhanAt),
                                    textDirection: TextDirection.ltr,
                                    style: _prayerDigits(theme.textTheme.titleLarge)),
                                ],
                              ),
                              Column(
                                children: [
                                  const Text('الإقامة'),
                                  Text(formatTime(iqamaAt),
                                    textDirection: TextDirection.ltr,
                                    style: _prayerDigits(theme.textTheme.titleLarge)),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],
                        const Text('وقت الإقامة محسوب حسب إعدادات مسجدك',
                            textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('اليوم', style: theme.textTheme.titleLarge),
                    TextButton.icon(
                      onPressed: prayers.isRefreshing
                          ? null
                          : () => prayers.refreshPrayerTimes(force: true),
                      icon: prayers.isRefreshing
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.refresh_rounded),
                      label: const Text('تحديث'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (today == null && !prayers.hasLocation)
                  Card(child: PrayerCityTile(prayers: prayers)),
                if (prayers.today != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: Row(textDirection: TextDirection.rtl, children: [
                      Expanded(flex: 4, child: Text('الصلاة', textAlign: TextAlign.center, style: theme.textTheme.bodySmall)),
                      Expanded(flex: 3, child: Text('الأذان', textAlign: TextAlign.center, style: theme.textTheme.bodySmall)),
                      Expanded(flex: 3, child: Text('الإقامة', textAlign: TextAlign.center, style: theme.textTheme.bodySmall)),
                    ]),
                  ),
                if (prayers.today == null && prayers.isRefreshing)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (prayers.today != null)
                  ...PrayerName.values.map((prayer) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _PrayerRow(
                          prayer: prayer,
                          time: prayers.today!.timeFor(prayer),
                          iqamaDelay: prayers.iqamaDelayFor(prayer),
                          highlighted: prayer == highlightedPrayer && adhanAt != null && DateUtils.isSameDay(adhanAt, prayers.today!.date),
                        ),
                      )),
                const SizedBox(height: 8),
                NafilaCard(today: prayers.today, tomorrow: prayers.tomorrow, yesterday: prayers.yesterday),
                if (prayers.error != null) ...[
                  const SizedBox(height: 4),
                  Text(prayers.error!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: theme.colorScheme.error)),
                ],
                const SizedBox(height: 14),
                Card(
                  child: Column(children: [
                    if (prayers.isLoaded) SwitchListTile(
                      secondary:
                          const Icon(Icons.notifications_active_outlined),
                      title: const Text('إشعارات الصلاة والأذكار'),
                      subtitle: const Text('تذكيرات يومية بمواعيد الصلاة والأذكار والعبادات'),
                      value: prayers.alertsEnabled,
                      onChanged: (enabled) async {
                        await prayers.setAlertsEnabled(enabled);
                        if (!enabled || !context.mounted || prayers.alertsEnabled ||
                            prayers.error != 'يلزم السماح بالإشعارات لتفعيل تنبيهات الصلاة.') return;
                        await showPrayerNotificationPermissionHelp(context, prayers);
                      },
                    ) else const ListTile(
                      leading: Icon(Icons.notifications_active_outlined),
                      title: Text('إشعارات الصلاة والأذكار'),
                      subtitle: Text('جارٍ تحميل إعدادات التنبيهات...'),
                    ),
                    const Divider(height: 1),
                    const AdhanVoiceTile(),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.notifications_none_rounded),
                      title: const Text('تنبيه إضافي'),
                      subtitle: Text(
                        prayers.preAdhanReminderMinutes == 0
                            ? 'اختياري · عند وقت الأذان'
                            : 'قبل الأذان بـ ${prayers.preAdhanReminderMinutes} دقائق',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      enabled: prayers.alertsEnabled,
                      onTap: prayers.alertsEnabled
                          ? () => _showPreAdhanReminderSheet(context, prayers)
                          : null,
                    ),
                    const Divider(height: 1),
                    if (kDebugMode) ...[
                    ListTile(
                      leading: const Icon(Icons.notifications_outlined),
                      title: const Text('اختبار إشعار بعد 10 ثوانٍ'),
                      subtitle: Text(prayers.testNotificationScheduledAt == null
                          ? 'اقفل الشاشة بعد الضغط للتحقق من وصوله.'
                          : 'تمت الجدولة — اقفل الشاشة الآن وانتظر 10 ثوانٍ.'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      enabled: prayers.alertsEnabled,
                      onTap: prayers.alertsEnabled
                          ? prayers.sendTestNotification
                          : null,
                    ),
                    const Divider(height: 1),
                    ],
                    const FridayFirstAdhanTile(),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.tune_rounded),
                      title: const Text('تخصيص أوقات الإقامة'),
                      subtitle: const Text(
                        'القيم الحالية تقريبية، ويمكن ضبطها حسب مسجدك.',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _showIqamaDelaysSheet(context, prayers),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.my_location_rounded),
                      title: const Text('استخدام موقعي الحالي'),
                      subtitle:
                          const Text('يُستخدم عند الطلب لتحديث المواقيت.'),
                      trailing: prayers.isRefreshing
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.chevron_right_rounded),
                      onTap: prayers.isRefreshing
                          ? null
                          : prayers.useCurrentLocation,
                    ),
                    const Divider(height: 1),
                    PrayerCityTile(prayers: prayers),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.settings_outlined),
                      title: Text(defaultTargetPlatform == TargetPlatform.android
                          ? 'فتح إعدادات إشعارات الجهاز'
                          : 'فتح إعدادات إشعارات iPhone'),
                      subtitle:
                          const Text('راجع إعدادات الإشعارات إذا لم تصلك التنبيهات.'),
                      trailing: const Icon(Icons.open_in_new_rounded),
                      onTap: prayers.openNotificationSettings,
                    ),
                  ]),
                ),
                const SizedBox(height: 16),
                Text(
                  'تُحفظ المواقيت على جهازك لتعمل دون إنترنت. ولحسابها يُرسل موقعك التقريبي فقط إلى خدمة المواقيت AlAdhan.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
    );
  }

  String _formatDuration(Duration? duration) {
    if (duration == null || duration.isNegative) return '--:--';
    final days = duration.inDays;
    final hours = (duration.inHours % 24).toString().padLeft(2, '0');
    final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return days > 0
        ? '$days يوم $hours:$minutes:$seconds'
        : '$hours:$minutes:$seconds';
  }

  Future<void> _showIqamaDelaysSheet(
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
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final theme = Theme.of(context);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'تخصيص أوقات الإقامة',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'اضبط عدد الدقائق بعد الأذان حسب مسجدك. القيم الأصلية تقريبية.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  ...PrayerName.values.map(
                    (prayer) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('إقامة ${prayer.arabicName}'),
                      subtitle: Text('بعد ${values[prayer]} دقيقة من الأذان'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'تقليل دقيقة',
                            onPressed: values[prayer]! == 0
                                ? null
                                : () => setSheetState(() {
                                      values[prayer] = values[prayer]! - 1;
                                    }),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          SizedBox(
                            width: 32,
                            child: Text(
                              '${values[prayer]}',
                              textAlign: TextAlign.center,
                              textDirection: TextDirection.ltr,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: AppColors.goldAccent,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'زيادة دقيقة',
                            onPressed: values[prayer]! >= 120
                                ? null
                                : () => setSheetState(() {
                                      values[prayer] = values[prayer]! + 1;
                                    }),
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: () {
                      unawaited(prayers.setIqamaDelays(values));
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('حفظ الأوقات'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showPreAdhanReminderSheet(
    BuildContext context,
    PrayerTimesProvider prayers,
  ) async {
    var selectedMinutes = prayers.preAdhanReminderMinutes;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('تنبيه إضافي',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge),
                Text('اختياري',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 10),
                ...<int>[0, 15, 10, 5].map((minutes) {
                  final title = minutes == 0
                      ? 'عند وقت الأذان'
                      : 'قبل الأذان بـ $minutes دقائق';
                  final subtitle = minutes == 0
                      ? 'التنبيه الأساسي'
                      : 'تذكير هادئ قبل الصلاة';
                  final selected = selectedMinutes == minutes;
                  return ListTile(
                    title: Text(title),
                    subtitle: Text(subtitle),
                    trailing: Icon(
                      selected
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: selected ? AppColors.goldAccent : null,
                    ),
                    onTap: () => setSheetState(() {
                      selectedMinutes = minutes;
                    }),
                  );
                }),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () {
                    unawaited(
                      prayers.setPreAdhanReminderMinutes(selectedMinutes),
                    );
                    Navigator.of(context).pop();
                  },
                  child: const Text('حفظ الاختيارات'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PrayerRow extends StatelessWidget {
  const _PrayerRow({
    required this.prayer,
    required this.time,
    required this.iqamaDelay,
    required this.highlighted,
  });

  final PrayerName prayer;
  final DateTime time;
  final Duration iqamaDelay;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: highlighted
          ? AppColors.emerald.withValues(alpha: .14)
          : theme.colorScheme.surface,
      child: SizedBox(height: 76, child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(textDirection: TextDirection.rtl, children: [
          Expanded(flex: 4, child: Row(textDirection: TextDirection.rtl, children: [
            _PrayerIcon(prayer: prayer, highlighted: highlighted),
            const SizedBox(width: 8),
            Expanded(child: Text(prayer == PrayerName.dhuhr && time.weekday == DateTime.friday ? 'الجمعة' : prayer.arabicName, textDirection: TextDirection.rtl, textAlign: TextAlign.right,
              style: theme.textTheme.titleMedium?.copyWith(fontFamily: 'Tajawal', fontSize: 17, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ])),
          Expanded(flex: 3, child: _timeCell(context, time, strong: true)),
          Expanded(flex: 3, child: _timeCell(context, time.add(iqamaDelay))),
        ]),
      )),
    );
  }

  Widget _timeCell(BuildContext context, DateTime value, {bool strong = false}) {
    final theme = Theme.of(context);
    return Center(child: FittedBox(fit: BoxFit.scaleDown, child: Row(
      mainAxisSize: MainAxisSize.min, textDirection: TextDirection.ltr, children: [
        Text(value.hour >= 12 ? 'م' : 'ص', style: theme.textTheme.bodySmall),
        const SizedBox(width: 3),
        Text(_formatTime(value), textDirection: TextDirection.ltr,
          style: _prayerDigits(strong ? theme.textTheme.titleSmall : theme.textTheme.bodyMedium)),
      ],
    )));
  }

  String _formatTime(DateTime time) {
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}

class _PrayerIcon extends StatelessWidget {
  const _PrayerIcon({required this.prayer, required this.highlighted});

  final PrayerName prayer;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = dark ? AppColors.softGold : AppColors.forestGreen;
    final icon = switch (prayer) {
      PrayerName.fajr => Icons.nights_stay_outlined,
      PrayerName.dhuhr => Icons.wb_sunny_outlined,
      PrayerName.asr => Icons.wb_sunny_outlined,
      PrayerName.maghrib => Icons.wb_twilight_outlined,
      PrayerName.isha => Icons.nightlight_round,
    };
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: highlighted
            ? AppColors.goldAccent.withValues(alpha: dark ? .20 : .27)
            : Colors.transparent,
      ),
      child: Stack(alignment: Alignment.center, children: [
        Icon(icon, size: 26, color: color),
        if (prayer == PrayerName.asr)
          Positioned(
            right: 2,
            bottom: 4,
            child: Icon(Icons.cloud_outlined, size: 18, color: color),
          ),
        if (prayer == PrayerName.fajr || prayer == PrayerName.isha)
          Positioned(
            right: 4,
            top: 5,
            child:
                Icon(Icons.star_rounded, size: 8, color: AppColors.goldAccent),
          ),
      ]),
    );
  }
}

/// Uses the same permission guidance wherever the unified switch is offered.
Future<void> showPrayerNotificationPermissionHelp(
  BuildContext context, PrayerTimesProvider prayers,
) async {
  final open = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
    title: const Text('لا تفوّت تذكيراتك اليومية'),
    content: const Text('فعّل الإشعارات لتصلك تذكيرات الصلاة والأذكار في أوقاتها تلقائيًا.'),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('لاحقًا')),
      TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('فتح الإعدادات')),
    ],
  ));
  if (open == true) await prayers.openNotificationSettings();
}
