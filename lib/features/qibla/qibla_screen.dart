import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/strong_vibration.dart';
import 'magnetic_declination.dart';
import 'qibla_sense.dart';
import 'qibla_steady.dart';
import '../../providers/prayer_times_provider.dart';
import '../prayer_times/presentation/place_needed.dart';
import 'package:provider/provider.dart';

/// Initial great-circle bearing relative to geographic north.
const _kaabaLatitude = 21.422487, _kaabaLongitude = 39.826206;

double qiblaBearing(double latitude, double longitude) {
  if (!latitude.isFinite || !longitude.isFinite || latitude.abs() > 90 || longitude.abs() > 180) {
    throw ArgumentError('Invalid coordinates');
  }
  const radians = math.pi / 180;
  final lat = latitude * radians, targetLat = _kaabaLatitude * radians;
  final lonDelta = (_kaabaLongitude - longitude) * radians;
  final y = math.sin(lonDelta) * math.cos(targetLat);
  final x = math.cos(lat) * math.sin(targetLat) - math.sin(lat) * math.cos(targetLat) * math.cos(lonDelta);
  if (x.abs() < 1e-12 && y.abs() < 1e-12) throw StateError('Qibla direction is undefined at this location');
  return (math.atan2(y, x) / radians + 360) % 360;
}

/// Metres to the Kaaba.
double qiblaDistance(double latitude, double longitude) =>
    Geolocator.distanceBetween(latitude, longitude, _kaabaLatitude, _kaabaLongitude);

/// The largest error of the direction, in degrees, for a position known to
/// within [metres]. The same uncertainty matters far more near Makkah.
double qiblaPositionError(double latitude, double longitude, double metres) {
  if (!metres.isFinite || metres < 0) return 180;
  final distance = qiblaDistance(latitude, longitude);
  return metres >= distance ? 180 : math.asin(metres / distance) * 180 / math.pi;
}

const qiblaPositionLimit = 5.0;

/// Facing the Kaaba needs no exact degree: two to the right or the left on the
/// page count as facing it. The page then lets go only past [qiblaLeft], so
/// that a hand that trembles does not make it flicker.
const qiblaFacing = 2.5, qiblaLeft = 4.0;

double qiblaRelativeAngle(double bearing, double heading) => (bearing - heading + 540) % 360 - 180;

/// Above this the direction is shown as approximate and is never confirmed.
const qiblaReliableAccuracy = 20.0;

/// Above this the direction is not shown at all.
const qiblaApproximateAccuracy = 45.0;

/// 0 good, 1 medium, 2 approximate, 3 not to be shown.
int qiblaLevel(double accuracy) => accuracy <= 10 ? 0
    : accuracy <= qiblaReliableAccuracy ? 1
    : accuracy <= qiblaApproximateAccuracy ? 2 : 3;

/// The heading from true north, or null when the compass cannot give one.
double? qiblaTrueHeading(Map<dynamic, dynamic> event, double declination) {
  final heading = event['heading'], accuracy = event['accuracy'];
  if (event['ready'] != true || heading is! num || accuracy is! num ||
      !heading.isFinite || !accuracy.isFinite ||
      heading < 0 || heading > 360 || accuracy < 0) {
    return null;
  }
  return (heading + (event['magnetic'] == true ? declination : 0)) % 360;
}

class QiblaAlignmentGate {
  QiblaAlignmentGate(this.onAligned, {this.stability = const Duration(milliseconds: 500)});
  final VoidCallback onAligned;
  final Duration stability;
  Timer? _timer;
  bool _armed = true;
  bool get confirmed => !_armed;
  void update(double? delta, double? accuracy) {
    if (delta == null || accuracy == null || !delta.isFinite || !accuracy.isFinite || accuracy < 0 || accuracy > 20) {
      _timer?.cancel(); _timer = null; return;
    }
    if (delta.abs() > 5) _armed = true;
    // A hand is never quite still: the wait starts at two degrees, and
    // goes on while the page still counts it as facing the qibla.
    if (!_armed || delta.abs() > (_timer == null ? qiblaFacing : qiblaLeft)) { _timer?.cancel(); _timer = null; return; }
    _timer ??= Timer(stability, () { _timer = null; _armed = false; onAligned(); });
  }
  void dispose() { _timer?.cancel(); _timer = null; }
}

class QiblaScreen extends StatefulWidget {
  const QiblaScreen({super.key});
  @override State<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends State<QiblaScreen> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static const _channel = EventChannel('com.faresaltaifi.muath_alsuraihi/qibla_heading');
  StreamSubscription<dynamic>? _subscription;
  double? _bearing, _distance;
  /// The steady reading is what the page shows; the dial follows it by itself.
  final _sense = QiblaSense();
  SteadyHeading get _steady => _sense.steady;
  final _heading = ValueNotifier<double?>(null);
  late final SteadyLevel _level = SteadyLevel(() { if (mounted) setState(_settle); });
  late final Ticker _ticker = createTicker(_advance);
  Duration _ticked = Duration.zero;
  /// The whole degrees on the page, and whether they count as facing it.
  int _degrees = 0;
  bool _near = false;
  /// Whether turning the phone has shown the direction to be right, and whether
  /// metal near it bends the compass.
  bool _proven = false, _metal = false;
  /// The compass of the system has fallen silent. It says so only once.
  bool _silent = false;
  double _declination = 0;
  /// The saved prayer place, when the phone's own position is not available.
  String? _savedPlace;
  bool _noCompass = false;
  String? _error;
  /// Why the phone gives no place, when that is what is missing.
  PlaceTrouble? _trouble;
  bool _loading = true, _aligned = false;
  bool _starting = false, _active = true;
  int _generation = 0;
  Timer? _helpTimer, _lostTimer;
  bool _needsHelp = false;
  late final QiblaAlignmentGate _alignment = QiblaAlignmentGate(() {
    if (!mounted || !_active) return;
    setState(() => _aligned = true);
    unawaited(vibrateTwice());
  });

  @override void initState() { super.initState(); WidgetsBinding.instance.addObserver(this); unawaited(_start()); }
  @override void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _active = false; _generation++;
      _lostTimer?.cancel(); _lostTimer = null;
      _alignment.update(null, null);
      // Frames come back before the compass does, so the page must know.
      setState(() { _forget(); _aligned = false; });
      unawaited(_subscription?.cancel()); _subscription = null;
    } else if (state == AppLifecycleState.resumed) { _active = true; if (_subscription == null && !_starting) unawaited(_start()); }
  }
  @override void dispose() { _helpTimer?.cancel(); _lostTimer?.cancel(); _level.reset(); _ticker.dispose(); _heading.dispose(); _alignment.dispose(); WidgetsBinding.instance.removeObserver(this); unawaited(_subscription?.cancel()); super.dispose(); }

  void _forget() {
    _ticker.stop(); _level.reset(); _sense.reset(); _heading.value = null; _near = _proven = _metal = _silent = false;
  }

  void _move() {
    if (_ticker.isActive) return;
    _ticked = Duration.zero;
    unawaited(_ticker.start());
  }

  void _advance(Duration elapsed) {
    final seconds = (elapsed - _ticked).inMicroseconds / 1e6;
    _ticked = elapsed;
    // After a stall the dial goes on from where it was.
    final moving = _steady.advance(seconds.clamp(0, .1).toDouble());
    if (!moving) _ticker.stop();
    _heading.value = _steady.value;
    final degrees = _degrees, near = _near, aligned = _aligned, proven = _proven;
    _settle();
    if (degrees != _degrees || near != _near || aligned != _aligned || proven != _proven) setState(() {});
  }

  static Direction? _direction(List<dynamic> of) => switch (of) {
    [final num x, final num y, final num z] => (x.toDouble(), y.toDouble(), z.toDouble()),
    _ => null,
  };

  /// No compass gives a direction any more.
  void _lose() {
    _alignment.update(null, null);
    if (_aligned) setState(() => _aligned = false);
    // A short interruption must not take the dial away.
    if (_heading.value != null) {
      _lostTimer ??= Timer(const Duration(seconds: 3), () {
        _lostTimer = null;
        if (mounted && !_sense.stands) setState(() { _forget(); _needsHelp = true; });
      });
    }
  }

  /// There is a direction: the dial shows it, or goes there.
  void _show() {
    final heading = _steady.value, level = _sense.level;
    if (heading == null || level == null) return;
    _lostTimer?.cancel(); _lostTimer = null;
    final metal = _sense.metal;
    _level.read(level);
    if (_heading.value == null) {
      setState(() { _metal = metal; _heading.value = heading; _settle(); });
      return;
    }
    if (_metal != metal) setState(() => _metal = metal);
    _move();
  }

  /// What the steady reading says. A number on the edge of the next one stays.
  void _settle() {
    final heading = _steady.value, level = _level.value;
    if (heading == null || level == null) return;
    final angle = qiblaRelativeAngle(_bearing!, heading);
    if (qiblaRelativeAngle(angle, _degrees.toDouble()).abs() > .75) _degrees = angle.round();
    _near = angle.abs() <= (_near ? qiblaLeft : qiblaFacing);
    _proven = _sense.proven;
    _alignment.update(angle.abs(), level <= 1 && _steady.settled && _proven ? qiblaReliableAccuracy : null);
    _aligned = _near && level <= 1 && _alignment.confirmed;
  }

  Future<void> _start() async {
    if (_subscription != null || _starting || !_active) return;
    _starting = true;
    final generation = _generation;
    if (mounted) setState(() { _loading = true; _error = null; _trouble = null; _noCompass = false; _forget(); _aligned = false; });
    bool current() => mounted && _active && generation == _generation;
    try {
      String? problem;
      PlaceTrouble? trouble;
      if (!await Geolocator.isLocationServiceEnabled()) {
        trouble = PlaceTrouble.service;
      } else {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.deniedForever) trouble = PlaceTrouble.refused;
        if (permission == LocationPermission.denied) trouble = PlaceTrouble.permission;
      }
      if (trouble == null) {
        if (current()) _tellPrayers();
        // A fresh earlier position shows the direction at once; the exact one follows.
        try {
          final last = await Geolocator.getLastKnownPosition();
          if (last != null && current() && DateTime.now().difference(last.timestamp).abs() < const Duration(minutes: 10) &&
              qiblaPositionError(last.latitude, last.longitude, last.accuracy) <= qiblaPositionLimit) {
            _use(last.latitude, last.longitude);
          }
        } catch (_) {}
        try {
          final position = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high))
              .timeout(const Duration(seconds: 20));
          if (!current()) return;
          if (qiblaPositionError(position.latitude, position.longitude, position.accuracy) <= qiblaPositionLimit) {
            _use(position.latitude, position.longitude);
          } else {
            problem = 'الموقع غير دقيق بما يكفي؛ فعّل الموقع الدقيق ثم حاول مجددًا.';
          }
        } catch (_) { problem = 'تعذر تحديد الموقع. حاول مجددًا.'; }
      }
      if (problem == null && trouble == null || _subscription != null || !current()) return;
      // Without a position the place saved for the prayer times still gives the direction.
      final saved = await SharedPreferences.getInstance();
      final latitude = saved.getDouble('prayer_latitude'), longitude = saved.getDouble('prayer_longitude');
      if (!current()) return;
      _trouble = trouble;
      if (latitude != null && longitude != null && qiblaPositionError(latitude, longitude, 10000) <= qiblaPositionLimit) {
        _use(latitude, longitude, saved: saved.getString('prayer_location_label') ?? 'موقعك المحفوظ');
      } else {
        setState(() { _loading = false; _error = problem ?? 'القبلة تحتاج موقعك'; });
      }
    } catch (error) {
      if (current() && _subscription == null) setState(() { _loading = false; _error = 'تعذر تحديد الموقع. حاول مجددًا.'; });
    } finally { _starting = false; if (mounted && _active && generation != _generation && _subscription == null) unawaited(_start()); }
  }

  /// The place that is allowed here serves the prayer times too.
  void _tellPrayers() {
    final prayers = context.read<PrayerTimesProvider?>();
    if (prayers != null && prayers.isLoaded && !prayers.hasLocation && !prayers.isRefreshing) {
      unawaited(prayers.useCurrentLocation());
    }
  }

  /// Asks again, or opens the settings: the page starts by itself on the way back.
  Future<void> _turnOnPlace() async {
    try {
      final trouble = await askForPlace();
      if (!mounted) return;
      if (trouble != null) { setState(() => _trouble = trouble); return; }
      // The saved place gives way to the one of the phone.
      _generation++;
      await _subscription?.cancel(); _subscription = null;
      if (mounted) await _start();
    } catch (_) { /* The button stays. */ }
  }

  void _use(double latitude, double longitude, {String? saved}) {
    final earth = earthField(latitude, longitude, DateTime.now());
    _declination = earth.declination;
    _sense.place(earth);
    setState(() {
      _bearing = qiblaBearing(latitude, longitude);
      _distance = qiblaDistance(latitude, longitude);
      _savedPlace = saved;
      _loading = false;
    });
    if (_subscription != null) return;
    _needsHelp = false;
    _helpTimer?.cancel();
    _helpTimer = Timer(const Duration(seconds: 6), () {
      if (mounted && _heading.value == null) setState(() => _needsHelp = true);
    });
    _subscription = _channel.receiveBroadcastStream({
      // Android needs the position to turn magnetic north into true north.
      'latitude': latitude, 'longitude': longitude,
    }).listen((event) {
      if (!mounted || event is! Map) return;
      final at = (event['time'] as num?)?.toDouble();
      // Where the phone can feel its own turning, that comes on its own.
      if (event case {'rate': final List<dynamic> rate, 'up': final List<dynamic> up}) {
        if ((_direction(rate), _direction(up)) case (final rate?, final up?)) _sense.turned(rate, up, at ?? double.nan);
        if (_steady.waiting && _heading.value != null) _move();
        if (_silent && !_sense.stands) _lose();
        return;
      }
      if (event case {'field': final List<dynamic> field}) {
        if (_direction(field) case final field?) _sense.magnet(field);
        if (_steady.known) _show();
        return;
      }
      final heading = qiblaTrueHeading(event, _declination);
      if (heading == null) {
        // The own compass goes on without that of the system.
        _silent = true;
        if (!_sense.stands) _lose();
        return;
      }
      _silent = false;
      final accuracy = (event['accuracy'] as num).toDouble(), upright = _sense.upright;
      final there = _sense.compass(heading, accuracy: accuracy, level: qiblaLevel(accuracy), at: at,
        fromTop: event['top'] == true,
        // An iPhone in a car may give the direction of the road as its own.
        carried: event['carried'] == true);
      if (there) {
        _show();
      } else if (upright != _sense.upright) {
        setState(() {});
      }
    }, onError: (Object _) { unawaited(_subscription?.cancel()); _subscription = null; _lostTimer?.cancel(); _lostTimer = null; if (mounted) setState(() { _forget(); _noCompass = true; }); });
  }

  @override Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final level = _level.value;
    final ready = _bearing != null && _heading.value != null && level != null && level <= 2;
    final approximate = ready && level == 2;
    final turn = '${_degrees > 0 ? 'يمينًا' : 'يسارًا'} ${_degrees.abs()}°';
    final status = _noCompass ? 'لا توجد بوصلة في هذا الجهاز' : !ready ? (_sense.upright ? 'اخفض الهاتف ليكون أفقيًا' : 'حرّك الهاتف لمعايرة البوصلة') : _aligned ? 'أنت باتجاه القبلة' : approximate ? (_near ? 'اتجاه القبلة تقريبًا' : 'تقريبًا $turn') : _near ? (_proven ? 'ثبّت الهاتف للتأكد من الاتجاه' : 'لُفّ الهاتف يمينًا ويسارًا للتأكد') : 'اتجه $turn';
    return Scaffold(appBar: AppBar(title: const Text('اتجاه القبلة')), body: SafeArea(child:
      _loading ? const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [CircularProgressIndicator(), SizedBox(height: 18), Text('جارٍ تحديد موقعك…')])) :
      _error != null && _trouble != null ? _PlaceOff(trouble: _trouble!, onTurnOn: () => unawaited(_turnOnPlace())) :
      _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, textAlign: TextAlign.center), TextButton(onPressed: _start, child: const Text('إعادة المحاولة'))])) :
      ListView(padding: const EdgeInsets.all(16), children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.location_on_outlined, color: AppColors.emerald, size: 20), Flexible(child: Text(_savedPlace == null ? 'اتجاه القبلة من موقعك الحالي' : 'تعذر تحديد موقعك، الاتجاه من: $_savedPlace', style: theme.textTheme.bodySmall))]),
        if (_savedPlace != null && _trouble != null) Center(child: TextButton.icon(onPressed: () => unawaited(_turnOnPlace()), icon: const Icon(Icons.location_on_rounded, size: 19), label: const Text('تفعيل الموقع')))
        else const SizedBox(height: 16),
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 330), child: AspectRatio(aspectRatio: 1, child: ready
            ? ValueListenableBuilder(valueListenable: _heading, builder: (_, heading, _) => QiblaCompass(heading: heading!, relative: qiblaRelativeAngle(_bearing!, heading), aligned: _aligned))
            : const Center(child: Icon(Icons.explore_outlined, size: 100, color: AppColors.emerald)))),
          const SizedBox(height: 12), Text(status, textAlign: TextAlign.center, style: theme.textTheme.titleLarge?.copyWith(color: ready && _aligned ? AppColors.emerald : null)),
          const SizedBox(height: 4), Text(
            _noCompass ? 'اتجاه القبلة من موقعك ${_bearing?.round() ?? 0}° من الشمال باتجاه عقارب الساعة'
              : ready && !approximate ? 'حرّك الهاتف حتى تتطابق علامة القبلة مع المؤشر العلوي'
              : !ready && _needsHelp ? 'لا تصل قراءة من البوصلة. أبعد الهاتف عن المعادن وانزع الغطاء إن كان فيه مغناطيس، ثم حرّكه على شكل 8'
              : _metal ? 'يوجد حديد أو مغناطيس قريب يؤثر على البوصلة، أبعد الهاتف عنه'
              : 'حرّك الهاتف على شكل 8 حتى تتحسن الدقة', textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
        ]))),
        const SizedBox(height: 12), IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (icon, value, label) in [
            (Icons.explore_outlined, _bearing == null ? '—' : '${_bearing!.round()}°', 'الاتجاه'),
            (Icons.route_outlined, _distance == null ? '—' : _distance! < 1000 ? '${_distance!.round()} م' : '${(_distance! / 1000).round()} كم', 'إلى الكعبة'),
            (Icons.gps_fixed, level == null ? '—' : level == 0 ? 'جيدة' : level == 1 ? 'متوسطة' : 'ضعيفة', 'دقة البوصلة'),
          ]) Expanded(child: Card(child: Padding(padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6), child: Column(children: [
            Icon(icon, color: AppColors.emerald),
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: theme.textTheme.titleLarge)),
            Text(label, textAlign: TextAlign.center),
          ])))),
        ])),
        const SizedBox(height: 12), Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: dark ? AppColors.darkSecondarySurface : AppColors.lightSecondarySurface, borderRadius: BorderRadius.circular(22)), child: Row(children: [
          const Icon(Icons.phone_android, color: AppColors.goldAccent), const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('معايرة البوصلة', style: theme.textTheme.titleMedium), Text('ضع الهاتف بشكل أفقي وبعيدًا عن المعادن ومصادر التشويش.', style: theme.textTheme.bodySmall)])),
        ])),
      ])));
  }
}

/// The dial at rest, and under it what it waits for.
class _PlaceOff extends StatelessWidget {
  const _PlaceOff({required this.trouble, required this.onTurnOn});
  final PlaceTrouble trouble;
  final VoidCallback onTurnOn;

  @override Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final dial = (box.maxHeight - 330).clamp(120.0, 300.0);
    return SingleChildScrollView(child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: box.maxHeight),
      child: Padding(padding: const EdgeInsets.fromLTRB(18, 8, 18, 18), child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          ExcludeSemantics(child: Stack(alignment: Alignment.center, children: [
            Opacity(opacity: .32, child: SizedBox.square(dimension: dial, child: const QiblaCompass(heading: 0, relative: -52, aligned: false))),
            PlaceOffStar(size: dial * .44),
          ])),
          const SizedBox(height: 12),
          PlaceNeeded(title: 'القبلة تحتاج موقعك', purpose: 'ويظهر لك الاتجاه مباشرة', trouble: trouble, onTurnOn: onTurnOn, star: false),
        ]))));
  });
}

@visibleForTesting
class QiblaCompass extends StatelessWidget {
  const QiblaCompass({super.key, required this.heading, required this.relative, required this.aligned});
  final double heading, relative;
  final bool aligned;
  @override Widget build(BuildContext context) => Semantics(
    label: aligned ? 'أنت باتجاه القبلة' : 'اتجه ${relative > 0 ? 'يمينًا' : 'يسارًا'} ${relative.abs().round()} درجة',
    child: CustomPaint(painter: _CompassPainter(heading: heading, relative: relative, aligned: aligned)));
}

class _CompassPainter extends CustomPainter {
  const _CompassPainter({required this.heading, required this.relative, required this.aligned});
  final double heading, relative;
  final bool aligned;
  @override void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .45;
    final stroke = Paint()..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
    Offset at(double degrees, double distance) {
      final angle = degrees * math.pi / 180;
      return center + Offset(math.sin(angle), -math.cos(angle)) * radius * distance;
    }
    if (aligned) {
      canvas.drawCircle(center, radius + 5, Paint()..color = AppColors.emerald.withValues(alpha: .55)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
    }
    canvas.drawCircle(center, radius, Paint()..shader = const LinearGradient(colors: [AppColors.emerald, AppColors.forestGreen], begin: Alignment.topRight, end: Alignment.bottomLeft).createShader(Rect.fromCircle(center: center, radius: radius)));
    canvas.drawCircle(center, radius + 5, stroke..strokeWidth = aligned ? 4 : 1.5..color = aligned ? AppColors.softGold : AppColors.goldAccent.withValues(alpha: .6));

    for (var i = 0; i < 72; i++) {
      final main = i % 18 == 0, medium = i % 6 == 0;
      canvas.drawLine(at(i * 5 - heading, main ? .83 : medium ? .87 : .90), at(i * 5 - heading, .95),
        stroke..strokeWidth = main ? 2.4 : medium ? 1.8 : 1..color = AppColors.softGold.withValues(alpha: medium ? .95 : .45));
    }
    for (final entry in [('شمال', 0.0), ('شرق', 90.0), ('جنوب', 180.0), ('غرب', 270.0)]) {
      // A letter under the Kaaba would hide the only thing that matters here.
      if (qiblaRelativeAngle(entry.$2 - heading, relative).abs() < 22) continue;
      final text = TextPainter(text: TextSpan(text: entry.$1, style: TextStyle(color: entry.$2 == 0 ? AppColors.softGold : Colors.white.withValues(alpha: .85), fontSize: AppText.small, fontFamily: AppFonts.text)), textDirection: TextDirection.rtl)..layout();
      text.paint(canvas, at(entry.$2 - heading, .70) - Offset(text.width / 2, text.height / 2));
    }

    // The arc left to turn, from the phone's direction to the Kaaba.
    if (!aligned && relative.abs() > qiblaFacing) {
      canvas.drawArc(Rect.fromCircle(center: center, radius: radius * .46), -math.pi / 2, relative * math.pi / 180, false,
        stroke..strokeWidth = 3..color = AppColors.softGold.withValues(alpha: .45));
    }

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(relative * math.pi / 180);
    final needle = Path()
      ..moveTo(0, -radius * .58)..lineTo(radius * .085, 0)
      ..lineTo(0, radius * .05)..lineTo(-radius * .085, 0)..close();
    canvas.drawPath(needle, Paint()..color = AppColors.softGold);
    canvas.drawPath(Path()..moveTo(0, -radius * .58)..lineTo(radius * .085, 0)..lineTo(0, radius * .05)..close(), Paint()..color = AppColors.goldAccent.withValues(alpha: .55));
    canvas.restore();
    canvas.drawCircle(center, radius * .10, Paint()..color = AppColors.forestGreen);
    canvas.drawCircle(center, radius * .10, stroke..strokeWidth = 2..color = AppColors.softGold);

    // The Kaaba stays upright wherever it is on the dial.
    final target = at(relative, .74);
    canvas.drawCircle(target, radius * .185, Paint()..color = AppColors.softGold);
    final cube = Rect.fromCenter(center: target, width: radius * .20, height: radius * .22);
    canvas.drawRRect(RRect.fromRectAndRadius(cube, Radius.circular(radius * .015)), Paint()..color = const Color(0xFF1B1B1B));
    canvas.drawRect(Rect.fromLTWH(cube.left, cube.top + cube.height * .24, cube.width, cube.height * .13), Paint()..color = AppColors.goldAccent);
    canvas.drawRect(Rect.fromLTWH(cube.left + cube.width * .56, cube.top + cube.height * .52, cube.width * .22, cube.height * .48), Paint()..color = AppColors.goldAccent);

    final pointer = Path()..moveTo(center.dx, center.dy - radius + 8)..lineTo(center.dx - 10, center.dy - radius - 12)..lineTo(center.dx + 10, center.dy - radius - 12)..close();
    canvas.drawPath(pointer, Paint()..color = aligned ? AppColors.emerald : AppColors.goldAccent);
  }
  @override bool shouldRepaint(covariant _CompassPainter old) => old.heading != heading || old.relative != relative || old.aligned != aligned;
}
