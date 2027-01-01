import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';

import 'package:flutter/material.dart';
import 'package:muath_alsuraihi/widgets/quiet_loading.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/western_digits.dart';
import '../../../core/utils/arabic_clock.dart';
import '../../../core/utils/arabic_count.dart';
import '../../../core/utils/arabic_date.dart';
import 'nafila_card.dart';
import 'place_needed.dart';
import 'prayer_bell.dart';
import 'prayer_sky.dart';
import 'sky_clock.dart';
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

/// The words on the card of the next prayer.
const _cream = Color(0xFFFFF0C9);

class PrayerTimesScreen extends StatefulWidget {
  const PrayerTimesScreen({super.key});

  @override
  State<PrayerTimesScreen> createState() => _PrayerTimesScreenState();
}

/// The head of Home: the sky from the very top of the phone, and the times of the
/// whole day under the next prayer. It is as tall as the page lets it be.
class PrayerTimesHomeStrip extends StatelessWidget {
  const PrayerTimesHomeStrip({super.key});

  /// Down to the foot of the leaf of the calendar. The city stands at the other
  /// side, under the name of the app, which is taller in larger text.
  static double _head(BuildContext context) =>
      MediaQuery.paddingOf(context).top + 82 + 76 * (_grow(context) - 1);

  /// The times of the day, and the curve under them.
  static double _foot(BuildContext context) => 44 + 38 * _grow(context);

  /// Its height with [sky] between the leaf and the ground.
  static double heightOf(BuildContext context, {required double sky}) =>
      _head(context) + sky * _grow(context) + _foot(context);

  @override
  Widget build(BuildContext context) => _NextPrayerCard(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const PrayerTimesScreen()),
        ),
      );
}

/// Larger text gets a taller sky to stand in.
double _grow(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);

/// The next prayer under the sky of the hour, at the head of Home and of the
/// prayer times.
class _NextPrayerCard extends StatefulWidget {
  const _NextPrayerCard({this.onTap, this.onChangeCity});
  final VoidCallback? onTap;

  /// Given by the prayer times, whose table holds every time already.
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
        ? adhanAt?.add(prayers.iqamaDelayFor(prayer,
            // After isha the next prayer is tomorrow's.
            prayers.today?.timeFor(prayer) == adhanAt ? prayers.today : prayers.tomorrow))
        : null;
    final now = prayers.now;
    final lost = prayers.isLoaded && !prayers.hasLocation && !prayers.isRefreshing;
    // The time of fajr lasts until the sunrise, so that comes before dhuhr.
    final sunrise = prayers.awaitedSunrise;
    final countdown = currentIqama != null
        ? prayers.timeUntilIqama
        : sunrise?.difference(now) ?? prayers.timeUntilNextPrayer;
    final title = sunrise != null ? 'الشروق' : prayer != null && adhanAt != null &&
            prayer == PrayerName.dhuhr && adhanAt.weekday == DateTime.friday
        ? 'الجمعة'
        : prayer?.arabicName ??
        (prayers.isRefreshing ? 'جاري تحديث المواقيت'
            : lost ? 'المواقيت تحتاج موقعك' : 'مواقيت الصلاة');

    String formatTime(DateTime? time) =>
        time == null ? '—' : arabicClock(time.hour, time.minute);

    final today = prayers.today;
    final hijri = today != null && DateUtils.isSameDay(today.date, now)
        ? today.hijriDate
        : null;
    final weekday = arabicWeekdays[now.weekday - 1];
    final gregorian = '${now.day} ${westernDigits(MaterialLocalizations.of(context).formatMonthYear(now))} م';
    final home = widget.onChangeCity == null;
    final times = PrayerSky.timesOf(today);
    final next = sunrise != null ? 1 : prayer == null ? null : prayer == PrayerName.fajr ? 0 : prayer.index + 1;
    final grow = _grow(context);
    final head = home ? PrayerTimesHomeStrip._head(context) : 25 * grow;
    final foot = home ? PrayerTimesHomeStrip._foot(context) : 32 * grow;
    final waiting = prayer == null
        ? title
        : 'بقي على ${currentIqama != null ? 'إقامة ' : ''}$title';

    return Semantics(
      button: widget.onTap != null,
      label: 'مواقيت الصلاة. $title',
      child: Material(
        color: AppColors.forestGreen,
        shape: home ? const SkyCurve()
            : RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: LayoutBuilder(builder: (context, box) {
          final sky = !home ? 90 * grow
              : box.hasBoundedHeight ? box.maxHeight - head - foot : 110 * grow;
          // Always right above the words of the next prayer. A low sky has no room
          // for it, so there it stands at the foot of the head.
          final city = home && prayers.hasLocation ? _City(prayers.locationLabel) : null;
          final roomy = sky > 112 * grow;
          return Stack(children: [
            Positioned.fill(
              child: PrayerSkyView(sky: PrayerSky.at(now, times), place: prayers.place, now: now,
                  night: PrayerSky.nightAt(now, times, today?.twilightEnd),
                  day: PrayerSky.dayAt(now, times), ground: head + sky,
                  clear: home ? head : 0),
            ),
            if (home)
              if (skyClockPlace(box.maxWidth, head + sky, head) case (:final x, :final top, :final height))
                Positioned(
                  left: x - height / SkyClock.tall,
                  top: top,
                  child: SkyClock(now: now, times: times, size: height / SkyClock.tall),
                ),
            Column(children: [
              Container(
                height: head,
                alignment: home ? AlignmentDirectional.bottomStart : Alignment.bottomCenter,
                padding: home ? const EdgeInsetsDirectional.only(start: 17, end: 90)
                    : const EdgeInsets.symmetric(horizontal: 14),
                child: !home
                    ? _CardLine([
                        hijri == null ? weekday : '$weekday، $hijri',
                        gregorian,
                      ].join('  ·  '), _small, at: Alignment.center)
                    : roomy ? null : city,
              ),
              SizedBox(
                height: sky,
                width: double.infinity,
                child: FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  // The other side is the mosque's.
                  widthFactor: .56,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 18, top: 2, bottom: 4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (city != null && roomy) Flexible(child: city),
                        // The longest of them stays off the moon at the end of its way.
                        Flexible(child: Padding(
                          padding: const EdgeInsetsDirectional.only(end: 14),
                          child: _CardLine(waiting, TextStyle(
                              color: Colors.white, fontFamily: AppFonts.title, fontSize: sky > 100 ? 25 : 21,
                              height: 1.45, fontWeight: FontWeight.w700, shadows: _shade)),
                        )),
                        if (lost && home)
                          Flexible(child: _TurnOnPlace(() => unawaited(turnOnPrayerPlace(prayers))))
                        else if (!lost)
                          Flexible(child: _CardLine(
                            countdown != null && !countdown.isNegative
                                ? _formatDuration(countdown)
                                : '--:--:--',
                            TextStyle(color: Colors.white,
                                fontSize: sky > 140 ? 40 : sky > 100 ? 36 : 32, height: 1.2,
                                fontWeight: FontWeight.w700, shadows: _shade,
                                fontFeatures: const [FontFeature.tabularFigures()]),
                            direction: TextDirection.ltr)),
                        if (home && !lost)
                          Flexible(child: _CardLine(
                              sunrise != null ? 'ينتهي وقت الفجر ${formatTime(sunrise)}'
                                  : 'الأذان ${formatTime(adhanAt)}  ·  الإقامة ${formatTime(iqamaAt)}', _small)),
                      ],
                    ),
                  ),
                ),
              ),
              if (home)
                Container(
                  height: foot,
                  alignment: Alignment.topCenter,
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Row(children: [
                    for (final (index, time) in times.indexed)
                      Expanded(child: _DayTime(
                        name: index == 1
                            ? 'الشروق'
                            : index == 2 && now.weekday == DateTime.friday
                                ? 'الجمعة'
                                : PrayerName.values[math.max(0, index - 1)].arabicName,
                        // After isha the next fajr is tomorrow's.
                        time: index == next && sunrise == null ? adhanAt : time,
                        next: index == next,
                      )),
                  ]),
                )
              else
                InkWell(
                  onTap: widget.onChangeCity,
                  child: Container(
                    height: foot,
                    width: double.infinity,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(children: [
                        const Icon(Icons.location_on_outlined, color: _cream, size: 18),
                        const SizedBox(width: 3),
                        Text(prayers.locationLabel,
                            style: const TextStyle(color: Colors.white,
                                fontSize: AppText.body, fontWeight: FontWeight.w700)),
                        const SizedBox(width: 10),
                        const Text('تغيير المدينة',
                            style: TextStyle(color: _cream, fontSize: AppText.small,
                                decoration: TextDecoration.underline,
                                decorationColor: _cream)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ]);
          }),
        ),
      ),
    );
  }

  static const _shade = [Shadow(color: Color(0x66000000), blurRadius: 6)];
  static const _small = TextStyle(color: _cream, fontSize: AppText.small, height: 1.3,
      shadows: _shade, fontFeatures: [FontFeature.tabularFigures()]);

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

/// In place of the time that is left, while the place is not known.
class _TurnOnPlace extends StatelessWidget {
  const _TurnOnPlace(this.onTap);
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: _cream, foregroundColor: AppColors.forestGreen,
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 18)),
            onPressed: onTap,
            icon: const Icon(Icons.location_on_rounded, size: 19),
            label: const Text('تفعيل الموقع'),
          ),
        ),
      );
}

/// The city whose times are on Home.
class _City extends StatelessWidget {
  const _City(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.location_on_outlined, color: _cream, size: 16),
          const SizedBox(width: 3),
          Text(name, softWrap: false,
              style: _NextPrayerCardState._small.copyWith(fontWeight: FontWeight.w700)),
        ]),
      );
}

/// One line that is drawn smaller rather than broken or cut.
class _CardLine extends StatelessWidget {
  const _CardLine(this.text, this.style, {this.at = AlignmentDirectional.centerStart, this.direction});
  final String text;
  final TextStyle style;
  final AlignmentGeometry at;
  final TextDirection? direction;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: at,
        child: Text(text, softWrap: false, style: style, textDirection: direction),
      );
}

/// One of the times of the day at the foot of the card on Home.
class _DayTime extends StatelessWidget {
  const _DayTime({required this.name, required this.time, required this.next});
  final String name;
  final DateTime? time;
  final bool next;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 1),
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
        decoration: next
            ? BoxDecoration(color: AppColors.softGold, borderRadius: BorderRadius.circular(12))
            : null,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _CardLine(name, TextStyle(fontSize: AppText.small, height: 1.3,
              color: next ? AppColors.forestGreen : _cream,
              fontWeight: next ? FontWeight.w700 : null)),
          _CardLine(
              switch (time) {
                null => '—',
                final time => '${time.hour % 12 == 0 ? 12 : time.hour % 12}:${time.minute.toString().padLeft(2, '0')}',
              },
              TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w700,
                  color: next ? AppColors.forestGreen : Colors.white,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      );
}

/// The height of everything on the page but the rows of the table, with a few
/// points to spare: each system rounds the height of its lines its own way.
const _restOfPage = 392.0;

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
    final now = prayers.now;
    final currentIqama = prayers.currentIqamaPrayer;
    final highlighted = currentIqama ?? prayers.nextPrayer;
    final highlightedAt = currentIqama != null
        ? prayers.today?.timeFor(currentIqama)
        : prayers.nextPrayerAt;
    final day = _tomorrow ? prayers.tomorrow : prayers.today;
    // After isha the next prayer is tomorrow's, under the other tab.
    bool isHighlighted(PrayerName prayer, PrayerDay day) =>
        prayer == highlighted &&
        prayers.awaitedSunrise == null &&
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
          : LayoutBuilder(builder: (context, box) {
              // The whole day on one page: what the rest of it leaves goes to
              // the rows, down to a height that is still easy to read.
              final bottom = math.max(8.0, MediaQuery.paddingOf(context).bottom);
              final room = box.maxHeight - bottom - _restOfPage;
              final endRow = ((room - 5 * 44) / 2).clamp(35.0, 42.0);
              final row = ((room - 2 * endRow) / 5).clamp(44.0, 58.0);
              return RefreshIndicator(
              onRefresh: () => prayers.refreshPrayerTimes(force: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(18, 2, 18, bottom),
                children: [
                  _NextPrayerCard(
                    onChangeCity: () => choosePrayerCity(context, prayers),
                  ),
                  const SizedBox(height: 6),
                  if (prayers.hasLocation) ...[
                    AppTabs<bool>(
                      tabs: const {false: 'اليوم', true: 'غدًا'},
                      selected: _tomorrow,
                      onSelected: (value) => setState(() => _tomorrow = value),
                    ),
                    const SizedBox(height: 6),
                  ],
                  // The message below says already that the place is missing.
                  if (prayers.error case final error? when error != PrayerTimesProvider.noLocationMessage) ...[
                    Text(error,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: theme.colorScheme.error)),
                    const SizedBox(height: 12),
                  ],
                  if (day != null) ...[
                    // Four columns on a narrow phone leave no room for very large text.
                    MediaQuery.withClampedTextScaling(maxScaleFactor: math.max(1, box.maxWidth / 393 * 1.35), child: AppListCard(children: [
                      const _TableHead(),
                      for (final prayer in PrayerName.values) ...[
                        _PrayerRow(
                          prayer: prayer,
                          height: row,
                          time: day.timeFor(prayer),
                          iqamaDelay: prayers.iqamaDelayFor(prayer, day),
                          bell: PrayerBell(prayer: prayer, day: day.date, height: row - 6),
                          highlighted: isHighlighted(prayer, day),
                          past: !isHighlighted(prayer, day) &&
                              past(day.timeFor(prayer)),
                        ),
                        if (_endOf(prayer, day) case (final icon, final title, final time?, final note))
                          _EndRow(height: endRow, icon: icon, title: title, time: time, note: note, past: past(time),
                              highlighted: time == prayers.awaitedSunrise),
                      ],
                    ])),
                    const SizedBox(height: 6),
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
                    PrayerPlaceNeeded(onChooseCity: () => choosePrayerCity(context, prayers))
                  else
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('المواقيت غير متاحة الآن',
                          textAlign: TextAlign.center),
                    ),
                ],
              ),
            );
            }),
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
      padding: const EdgeInsets.fromLTRB(8, 4, 14, 4),
      child: Row(textDirection: TextDirection.rtl, children: [
        Expanded(flex: 4, child: Text('الصلاة', textAlign: TextAlign.right, style: style)),
        Expanded(flex: 3, child: Text('الوقت', textAlign: TextAlign.center, style: style)),
        Expanded(flex: 3, child: Text('الإقامة', textAlign: TextAlign.center, style: style)),
        SizedBox(width: PrayerBell.width, child: FittedBox(fit: BoxFit.scaleDown, child: Text('التنبيه', style: style))),
      ]),
    );
  }
}

class _PrayerRow extends StatelessWidget {
  const _PrayerRow({
    required this.prayer,
    required this.height,
    required this.time,
    required this.iqamaDelay,
    required this.bell,
    required this.highlighted,
    required this.past,
  });

  final PrayerName prayer;
  final double height;
  final DateTime time;
  final Duration iqamaDelay;
  final Widget bell;
  final bool highlighted, past;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: highlighted
          ? AppColors.emerald.withValues(alpha: .18)
          : Colors.transparent,
      child: Row(textDirection: TextDirection.rtl, children: [
        Expanded(child: Opacity(opacity: past ? .5 : 1, child: Container(
        constraints: BoxConstraints(minHeight: height),
        padding: const EdgeInsets.fromLTRB(0, 2, 14, 2),
        child: Row(textDirection: TextDirection.rtl, children: [
          Expanded(flex: 4, child: Row(textDirection: TextDirection.rtl, children: [
            _PrayerIcon(prayer),
            const SizedBox(width: 8),
            Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(prayer == PrayerName.dhuhr && time.weekday == DateTime.friday ? 'الجمعة' : prayer.arabicName, textDirection: TextDirection.rtl,
              style: theme.textTheme.titleMedium?.copyWith(fontFamily: AppFonts.text, fontSize: AppText.row, fontWeight: FontWeight.w700), maxLines: 1))),
          ])),
          Expanded(flex: 3, child: _TimeCell(time, strong: true)),
          Expanded(flex: 3, child: _TimeCell(time.add(iqamaDelay))),
        ]),
        ))),
        // It stays clear on a prayer that has passed: it is for the coming ones too.
        Padding(padding: const EdgeInsets.only(left: 8), child: bell),
      ]),
    );
  }
}

/// What ends the time of [prayer], for those that the next adhan does not end.
(IconData, String, DateTime?, String)? _endOf(PrayerName prayer, PrayerDay day) => switch (prayer) {
      PrayerName.fajr => (Icons.wb_twilight, 'الشروق', day.sunrise, 'ينتهي\nوقت الفجر'),
      PrayerName.maghrib => (Icons.brightness_4_outlined, 'غروب الشفق\nالأحمر', day.twilightEnd, 'ينتهي\nوقت المغرب'),
      _ => null,
    };

/// A time that ends a prayer and has no adhan, so it says what it ends where
/// the prayers have their iqama.
class _EndRow extends StatelessWidget {
  const _EndRow({required this.height, required this.icon, required this.title, required this.time, required this.note, required this.past, required this.highlighted});
  final double height;
  final IconData icon;
  final String title, note;
  final DateTime time;
  final bool past, highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = theme.brightness == Brightness.dark ? AppColors.softGold : const Color(0xFF8A6A24);
    return Opacity(
      opacity: past ? .5 : 1,
      child: Container(
        key: ValueKey('end-row-$title'),
        constraints: BoxConstraints(minHeight: height),
        color: highlighted ? AppColors.emerald.withValues(alpha: .18)
            : AppColors.goldAccent.withValues(alpha: .08),
        padding: const EdgeInsets.fromLTRB(8 + PrayerBell.width, 1, 14, 1),
        child: Row(textDirection: TextDirection.rtl, children: [
          Expanded(flex: 4, child: Row(textDirection: TextDirection.rtl, children: [
            SizedBox(width: 40, child: Icon(icon, size: 20, color: AppColors.goldAccent)),
            const SizedBox(width: 8),
            Expanded(child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(title, textDirection: TextDirection.rtl, textAlign: TextAlign.right,
                style: theme.textTheme.bodyMedium?.copyWith(fontSize: AppText.body, height: 1.15, fontWeight: FontWeight.w700)),
            )),
          ])),
          Expanded(flex: 3, child: _TimeCell(time, color: gold)),
          Expanded(flex: 3, child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(note, textDirection: TextDirection.rtl, textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: AppText.small, height: 1.15, color: gold)),
          )),
        ]),
      ),
    );
  }
}

class _TimeCell extends StatelessWidget {
  const _TimeCell(this.value, {this.strong = false, this.color});
  final DateTime value;
  final Color? color;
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
            fontWeight: strong || color != null ? FontWeight.w700 : null,
            color: color ?? (strong ? theme.colorScheme.onSurface : null))),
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
