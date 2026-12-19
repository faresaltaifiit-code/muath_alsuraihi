import 'dart:async';
import 'package:flutter/foundation.dart';

import 'package:flutter/material.dart';
import 'package:muath_alsuraihi/widgets/quiet_loading.dart';
import '../../../core/utils/western_digits.dart';
import '../../../core/utils/arabic_clock.dart';
import '../../../core/utils/arabic_count.dart';
import '../../../core/utils/arabic_date.dart';
import 'nafila_card.dart';
import 'prayer_city_sheet.dart';
import 'prayer_settings_screen.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/prayer_times_service.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_design_widgets.dart';

TextStyle _prayerDigits(TextStyle? base) => (base ?? const TextStyle()).copyWith(
      fontFamily: defaultTargetPlatform == TargetPlatform.iOS ? '.SF UI Text' : 'Roboto',
      fontFeatures: const [FontFeature.tabularFigures()],
    );

const _ink = Color(0xFF0F3A2E);

class PrayerTimesScreen extends StatefulWidget {
  const PrayerTimesScreen({super.key});

  @override
  State<PrayerTimesScreen> createState() => _PrayerTimesScreenState();
}

/// The compact entry on Home. It deliberately uses the gold time-of-day
/// treatment instead of the emerald playback treatment.
class PrayerTimesHomeStrip extends StatelessWidget {
  const PrayerTimesHomeStrip({super.key});

  @override
  Widget build(BuildContext context) => _NextPrayerCard(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const PrayerTimesScreen()),
        ),
      );
}

/// The next prayer on gold, at the head of Home and of the prayer times.
class _NextPrayerCard extends StatefulWidget {
  const _NextPrayerCard({this.onTap, this.onChangeCity});
  final VoidCallback? onTap;

  /// Given by the prayer times, whose table holds the adhan and the iqama.
  final VoidCallback? onChangeCity;

  @override
  State<_NextPrayerCard> createState() => _NextPrayerCardState();
}

class _NextPrayerCardState extends State<_NextPrayerCard> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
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
    final countdown = currentIqama != null
        ? prayers.timeUntilIqama
        : prayers.timeUntilNextPrayer;
    final title = prayer != null && adhanAt != null &&
            prayer == PrayerName.dhuhr && adhanAt.weekday == DateTime.friday
        ? 'الجمعة'
        : prayer?.arabicName ??
        (prayers.isRefreshing ? 'جاري تحديث المواقيت'
            : prayers.isLoaded && !prayers.hasLocation ? 'اختر مدينتك' : 'مواقيت الصلاة');

    String formatTime(DateTime? time) =>
        time == null ? '—' : arabicClock(time.hour, time.minute);

    Widget cell(String label, String value) => Expanded(
          child: Column(
            children: [
              Text(label, style: const TextStyle(color: _ink, fontSize: 12)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        );
    final line = Container(
      width: 1,
      height: 36,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: _ink.withValues(alpha: .18),
    );

    final now = DateTime.now();
    final today = prayers.today;
    final hijri = today != null && DateUtils.isSameDay(today.date, now)
        ? today.hijriDate
        : null;
    final weekday = arabicWeekdays[now.weekday - 1];
    final gregorian = '${now.day} ${westernDigits(MaterialLocalizations.of(context).formatMonthYear(now))} م';
    Widget date(String text) => Expanded(child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(text, style: const TextStyle(
              color: _ink, fontSize: 13, fontWeight: FontWeight.w500)),
        ));
    final dates = Container(
      key: const ValueKey('home-dates'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: _ink.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: hijri == null
          ? [date('$weekday، $gregorian')]
          : [
              date('$weekday، $hijri'),
              Container(
                width: 1, height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: _ink.withValues(alpha: .25),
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
            color: _ink.withValues(alpha: .14),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(_prayerIcon(prayer), color: _ink),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                currentIqama != null ? 'الإقامة' : 'الصلاة القادمة',
                style: const TextStyle(color: _ink, fontSize: 11.5),
              ),
              Text(
                title,
                style: const TextStyle(
                  color: _ink,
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
          style: const TextStyle(color: _ink, fontSize: 11.5),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            countdown != null && !countdown.isNegative
                ? _formatDuration(countdown)
                : '--:--:--',
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              color: _ink,
              fontSize: 23,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );

    return Semantics(
      button: widget.onTap != null,
      label: 'مواقيت الصلاة. $title',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [Color(0xFFC9A24A), Color(0xFFECDCB6)],
            ),
          ),
          child: InkWell(
            onTap: widget.onTap,
            child: Stack(
              children: [
                const PositionedDirectional(
                  start: -60, top: -60,
                  child: StarOrnament(color: _ink, size: 230),
                ),
                Padding(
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
                          TileProgressBar(
                            value: _elapsed(prayers, target,
                                currentIqama != null ? adhanAt : null),
                            color: AppColors.forestGreen,
                          ),
                          const SizedBox(height: 8),
                          if (widget.onChangeCity == null)
                            Row(
                              children: [
                                cell('الأذان', formatTime(adhanAt)),
                                line,
                                cell('الإقامة', formatTime(iqamaAt)),
                                line,
                                cell('المدينة', prayers.hasLocation
                                    ? prayers.locationLabel
                                    : '—'),
                              ],
                            )
                          else
                            Row(
                              children: [
                                const Icon(Icons.location_on_outlined,
                                    color: _ink, size: 20),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(prayers.locationLabel,
                                      style: const TextStyle(
                                          color: _ink, fontSize: 14)),
                                ),
                                InkWell(
                                  onTap: widget.onChangeCity,
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 8),
                                    child: Text(
                                      'تغيير المدينة',
                                      style: TextStyle(
                                        color: _ink,
                                        fontSize: 14,
                                        decoration: TextDecoration.underline,
                                        decorationColor: _ink,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// How much of the wait for [target] is over, since the last adhan or [from].
  static double _elapsed(
      PrayerTimesProvider prayers, DateTime? target, DateTime? from) {
    if (target == null) return 0;
    final now = DateTime.now();
    final start = from ??
        [
          for (final day in [prayers.yesterday, prayers.today])
            if (day != null)
              for (final prayer in PrayerName.values)
                if (!day.timeFor(prayer).isAfter(now)) day.timeFor(prayer),
        ].lastOrNull;
    if (start == null) return 0;
    final whole = target.difference(start).inSeconds;
    if (whole <= 0) return 0;
    return (now.difference(start).inSeconds / whole).clamp(0.0, 1.0);
  }

  static String _formatDuration(Duration duration) {
    final days = duration.inDays;
    final hours = (duration.inHours % 24).toString().padLeft(2, '0');
    final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return days > 0
        ? '${daysCount(days)} $hours:$minutes:$seconds'
        : '$hours:$minutes:$seconds';
  }
}

class _PrayerTimesScreenState extends State<PrayerTimesScreen> {
  Timer? _ticker;
  bool _tomorrow = false;
  DateTime _calendarDay = DateUtils.dateOnly(DateTime.now());

  @override
  void initState() {
    super.initState();
    // The card has its own seconds; the table only follows the prayers.
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) {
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
    final now = DateTime.now();
    final currentIqama = prayers.currentIqamaPrayer;
    final highlighted = currentIqama ?? prayers.nextPrayer;
    final highlightedAt = currentIqama != null
        ? prayers.today?.timeFor(currentIqama)
        : prayers.nextPrayerAt;
    final day = _tomorrow ? prayers.tomorrow : prayers.today;
    // After isha the next prayer is tomorrow's, under the other tab.
    bool isHighlighted(PrayerName prayer, PrayerDay day) =>
        prayer == highlighted &&
        highlightedAt != null &&
        DateUtils.isSameDay(highlightedAt, day.date);
    bool past(DateTime time) => !_tomorrow && time.isBefore(now);
    return Scaffold(
      appBar: AppBar(
        title: const Text('مواقيت الصلاة'),
        actions: [
          IconButton(
            tooltip: 'إعدادات المواقيت',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                  builder: (_) => const PrayerSettingsScreen()),
            ),
          ),
        ],
      ),
      body: !prayers.isLoaded
          ? const QuietLoading()
          : RefreshIndicator(
              onRefresh: () => prayers.refreshPrayerTimes(force: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
                children: [
                  _NextPrayerCard(
                    onChangeCity: () => choosePrayerCity(context, prayers),
                  ),
                  const SizedBox(height: 12),
                  AppTabs<bool>(
                    tabs: const {false: 'اليوم', true: 'غدًا'},
                    selected: _tomorrow,
                    onSelected: (value) => setState(() => _tomorrow = value),
                  ),
                  const SizedBox(height: 12),
                  if (prayers.error case final error?) ...[
                    Text(error,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: theme.colorScheme.error)),
                    const SizedBox(height: 12),
                  ],
                  if (day != null) ...[
                    AppListCard(children: [
                      const _TableHead(),
                      for (final prayer in PrayerName.values) ...[
                        _PrayerRow(
                          prayer: prayer,
                          time: day.timeFor(prayer),
                          iqamaDelay: prayers.iqamaDelayFor(prayer),
                          highlighted: isHighlighted(prayer, day),
                          past: !isHighlighted(prayer, day) &&
                              past(day.timeFor(prayer)),
                        ),
                        if (prayer == PrayerName.fajr)
                          if (day.sunrise case final sunrise?)
                            _SunriseRow(time: sunrise, past: past(sunrise)),
                      ],
                    ]),
                    const SizedBox(height: 12),
                    NafilaCard(
                      today: day,
                      tomorrow: _tomorrow ? null : prayers.tomorrow,
                      yesterday: _tomorrow ? prayers.today : prayers.yesterday,
                    ),
                  ] else if (prayers.isRefreshing)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (!prayers.hasLocation)
                    AppListCard(children: [PrayerCityTile(prayers: prayers)])
                  else
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('المواقيت غير متاحة الآن',
                          textAlign: TextAlign.center),
                    ),
                ],
              ),
            ),
    );
  }
}

class _TableHead extends StatelessWidget {
  const _TableHead();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    return Container(
      color: AppColors.goldAccent.withValues(alpha: .07),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(textDirection: TextDirection.rtl, children: [
        Expanded(flex: 4, child: Text('الصلاة', textAlign: TextAlign.right, style: style)),
        Expanded(flex: 3, child: Text('الأذان', textAlign: TextAlign.center, style: style)),
        Expanded(flex: 3, child: Text('الإقامة', textAlign: TextAlign.center, style: style)),
      ]),
    );
  }
}

class _PrayerRow extends StatelessWidget {
  const _PrayerRow({
    required this.prayer,
    required this.time,
    required this.iqamaDelay,
    required this.highlighted,
    required this.past,
  });

  final PrayerName prayer;
  final DateTime time;
  final Duration iqamaDelay;
  final bool highlighted, past;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: highlighted
          ? AppColors.emerald.withValues(alpha: .18)
          : Colors.transparent,
      child: Opacity(opacity: past ? .5 : 1, child: Container(
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(textDirection: TextDirection.rtl, children: [
          Expanded(flex: 4, child: Row(textDirection: TextDirection.rtl, children: [
            _PrayerIcon(prayer),
            const SizedBox(width: 8),
            Expanded(child: Text(prayer == PrayerName.dhuhr && time.weekday == DateTime.friday ? 'الجمعة' : prayer.arabicName, textDirection: TextDirection.rtl, textAlign: TextAlign.right,
              style: theme.textTheme.titleMedium?.copyWith(fontFamily: 'Tajawal', fontSize: 17, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ])),
          Expanded(flex: 3, child: _TimeCell(time, strong: true)),
          Expanded(flex: 3, child: _TimeCell(time.add(iqamaDelay))),
        ]),
      )),
    );
  }
}

/// The sunrise, between fajr and dhuhr: a time that ends one, with no prayer.
class _SunriseRow extends StatelessWidget {
  const _SunriseRow({required this.time, required this.past});
  final DateTime time;
  final bool past;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: past ? .5 : 1,
        child: Container(
          key: const ValueKey('sunrise-row'),
          constraints: const BoxConstraints(minHeight: 42),
          color: AppColors.goldAccent.withValues(alpha: .05),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Row(textDirection: TextDirection.rtl, children: [
            Expanded(flex: 4, child: Row(textDirection: TextDirection.rtl, children: [
              const SizedBox(width: 40, child: Icon(Icons.wb_twilight, size: 20, color: AppColors.goldAccent)),
              const SizedBox(width: 8),
              Expanded(child: Text('الشروق', textDirection: TextDirection.rtl, textAlign: TextAlign.right,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 15))),
            ])),
            Expanded(flex: 3, child: _TimeCell(time)),
            const Spacer(flex: 3),
          ]),
        ),
      );
}

class _TimeCell extends StatelessWidget {
  const _TimeCell(this.value, {this.strong = false});
  final DateTime value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(child: FittedBox(fit: BoxFit.scaleDown, child: Row(
      mainAxisSize: MainAxisSize.min, textDirection: TextDirection.ltr, children: [
        Text(value.hour >= 12 ? 'م' : 'ص', style: theme.textTheme.bodySmall),
        const SizedBox(width: 3),
        Text('${value.hour % 12 == 0 ? 12 : value.hour % 12}:${value.minute.toString().padLeft(2, '0')}',
          textDirection: TextDirection.ltr,
          style: _prayerDigits(theme.textTheme.bodyMedium).copyWith(
            fontSize: strong ? 17 : 15,
            fontWeight: strong ? FontWeight.w700 : null,
            color: strong ? theme.colorScheme.onSurface : null)),
      ],
    )));
  }
}

IconData _prayerIcon(PrayerName? prayer) => switch (prayer) {
      PrayerName.fajr => Icons.nights_stay_outlined,
      PrayerName.dhuhr || PrayerName.asr => Icons.wb_sunny_outlined,
      PrayerName.maghrib => Icons.wb_twilight_outlined,
      PrayerName.isha => Icons.nightlight_round,
      null => Icons.access_time_rounded,
    };

class _PrayerIcon extends StatelessWidget {
  const _PrayerIcon(this.prayer);

  final PrayerName prayer;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = dark ? AppColors.softGold : AppColors.forestGreen;
    return SizedBox.square(
      dimension: 40,
      child: Stack(alignment: Alignment.center, children: [
        Icon(_prayerIcon(prayer), size: 26, color: color),
        if (prayer == PrayerName.asr)
          Positioned(
            right: 2,
            bottom: 4,
            child: Icon(Icons.cloud_outlined, size: 18, color: color),
          ),
        if (prayer == PrayerName.fajr || prayer == PrayerName.isha)
          const Positioned(
            right: 4,
            top: 5,
            child: Icon(Icons.star_rounded, size: 8, color: AppColors.goldAccent),
          ),
      ]),
    );
  }
}
