import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/device_vibrate.dart';
import 'magnetic_declination.dart';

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

double qiblaRelativeAngle(double bearing, double heading) => (bearing - heading + 540) % 360 - 180;

/// Above this the direction is shown as approximate and is never confirmed.
const qiblaReliableAccuracy = 20.0;

/// Above this the direction is not shown at all.
const qiblaApproximateAccuracy = 45.0;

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
  QiblaAlignmentGate(this.onAligned, {this.stability = const Duration(seconds: 1)});
  final VoidCallback onAligned;
  final Duration stability;
  Timer? _timer;
  bool _armed = true;
  bool get confirmed => !_armed;
  void update(double? delta, double? accuracy) {
    if (delta == null || accuracy == null || !delta.isFinite || !accuracy.isFinite || accuracy < 0 || accuracy > 20) {
      _timer?.cancel(); _timer = null; return;
    }
    if (delta.abs() > 5) { _armed = true; _timer?.cancel(); _timer = null; return; }
    // A hand is never quite still: the wait starts within three degrees, and
    // goes on unless the phone turns past five.
    if (!_armed || _timer == null && delta.abs() > 3) { _timer?.cancel(); _timer = null; return; }
    _timer ??= Timer(stability, () { _timer = null; _armed = false; onAligned(); });
  }
  void dispose() { _timer?.cancel(); _timer = null; }
}

class QiblaScreen extends StatefulWidget {
  const QiblaScreen({super.key});
  @override State<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends State<QiblaScreen> with WidgetsBindingObserver {
  static const _channel = EventChannel('com.faresaltaifi.muath_alsuraihi/qibla_heading');
  StreamSubscription<dynamic>? _subscription;
  double? _bearing, _heading, _accuracy, _distance;
  double _declination = 0;
  /// The saved prayer place, when the phone's own position is not available.
  String? _savedPlace;
  bool _noCompass = false;
  String? _error;
  bool _loading = true, _aligned = false;
  bool _starting = false, _active = true;
  int _generation = 0;
  Timer? _helpTimer, _lostTimer;
  bool _needsHelp = false;
  late final QiblaAlignmentGate _alignment = QiblaAlignmentGate(() {
    if (!mounted || !_active) return;
    setState(() => _aligned = true);
    unawaited(deviceVibrate(60, HapticFeedback.heavyImpact));
  });

  @override void initState() { super.initState(); WidgetsBinding.instance.addObserver(this); unawaited(_start()); }
  @override void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _active = false; _generation++;
      _lostTimer?.cancel(); _lostTimer = null;
      _alignment.update(null, null);
      unawaited(_subscription?.cancel()); _subscription = null;
    } else if (state == AppLifecycleState.resumed) { _active = true; if (_subscription == null && !_starting) unawaited(_start()); }
  }
  @override void dispose() { _helpTimer?.cancel(); _lostTimer?.cancel(); _alignment.dispose(); WidgetsBinding.instance.removeObserver(this); unawaited(_subscription?.cancel()); super.dispose(); }

  Future<void> _start() async {
    if (_subscription != null || _starting || !_active) return;
    _starting = true;
    final generation = _generation;
    if (mounted) setState(() { _loading = true; _error = null; _noCompass = false; _heading = null; _accuracy = null; _aligned = false; });
    bool current() => mounted && _active && generation == _generation;
    try {
      String? problem;
      if (!await Geolocator.isLocationServiceEnabled()) {
        problem = 'فعّل خدمات الموقع ثم حاول مجددًا.';
      } else {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.deniedForever) problem = 'فعّل إذن الموقع من إعدادات الجهاز.';
        if (permission == LocationPermission.denied) problem = 'نحتاج إذن الموقع لحساب اتجاه القبلة.';
      }
      if (problem == null) {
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
      if (problem == null || _subscription != null || !current()) return;
      // Without a position the place saved for the prayer times still gives the direction.
      final saved = await SharedPreferences.getInstance();
      final latitude = saved.getDouble('prayer_latitude'), longitude = saved.getDouble('prayer_longitude');
      if (!current()) return;
      if (latitude != null && longitude != null && qiblaPositionError(latitude, longitude, 10000) <= qiblaPositionLimit) {
        _use(latitude, longitude, saved: saved.getString('prayer_location_label') ?? 'موقعك المحفوظ');
      } else {
        setState(() { _loading = false; _error = problem; });
      }
    } catch (error) {
      if (current() && _subscription == null) setState(() { _loading = false; _error = 'تعذر تحديد الموقع. حاول مجددًا.'; });
    } finally { _starting = false; if (mounted && _active && generation != _generation && _subscription == null) unawaited(_start()); }
  }

  void _use(double latitude, double longitude, {String? saved}) {
    _declination = magneticDeclination(latitude, longitude, DateTime.now());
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
      if (mounted && _heading == null) setState(() => _needsHelp = true);
    });
    _subscription = _channel.receiveBroadcastStream({
      // Android needs the position to turn magnetic north into true north.
      'latitude': latitude, 'longitude': longitude,
    }).listen((event) {
      if (!mounted || event is! Map) return;
      final heading = qiblaTrueHeading(event, _declination);
      if (heading == null) {
        _alignment.update(null, null);
        if (_aligned) setState(() => _aligned = false);
        // A short interruption must not take the dial away.
        if (_heading != null) {
          _lostTimer ??= Timer(const Duration(seconds: 3), () {
            _lostTimer = null;
            if (mounted) setState(() { _heading = null; _accuracy = null; _needsHelp = true; });
          });
        }
        return;
      }
      _lostTimer?.cancel(); _lostTimer = null;
      final accuracy = (event['accuracy'] as num).toDouble();
      final delta = qiblaRelativeAngle(_bearing!, heading).abs();
      _alignment.update(delta, accuracy);
      setState(() { _heading = heading; _accuracy = accuracy; _aligned = delta <= 5 && accuracy <= qiblaReliableAccuracy && _alignment.confirmed; });
    }, onError: (Object _) { unawaited(_subscription?.cancel()); _subscription = null; _lostTimer?.cancel(); _lostTimer = null; if (mounted) setState(() { _heading = null; _noCompass = true; }); });
  }

  @override Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ready = _bearing != null && _heading != null && _accuracy != null && _accuracy! <= qiblaApproximateAccuracy;
    final approximate = ready && _accuracy! > qiblaReliableAccuracy;
    final angle = ready ? qiblaRelativeAngle(_bearing!, _heading!) : 0.0;
    final status = _noCompass ? 'لا توجد بوصلة في هذا الجهاز' : !ready ? 'حرّك الهاتف لمعايرة البوصلة' : _aligned ? 'أنت باتجاه القبلة' : approximate ? (angle.abs() <= 3 ? 'اتجاه القبلة تقريبًا' : 'تقريبًا ${angle > 0 ? 'يمينًا' : 'يسارًا'} ${angle.abs().round()}°') : angle.abs() <= 3 ? 'ثبّت الهاتف للتأكد من الاتجاه' : 'اتجه ${angle > 0 ? 'يمينًا' : 'يسارًا'} ${angle.abs().round()}°';
    return Scaffold(appBar: AppBar(title: const Text('اتجاه القبلة')), body: SafeArea(child:
      _loading ? const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [CircularProgressIndicator(), SizedBox(height: 18), Text('جارٍ تحديد موقعك…')])) :
      _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, textAlign: TextAlign.center), TextButton(onPressed: _start, child: const Text('إعادة المحاولة'))])) :
      ListView(padding: const EdgeInsets.all(16), children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.location_on_outlined, color: AppColors.emerald, size: 20), Flexible(child: Text(_savedPlace == null ? 'اتجاه القبلة من موقعك الحالي' : 'تعذر تحديد موقعك، الاتجاه من: $_savedPlace', style: theme.textTheme.bodySmall))]),
        const SizedBox(height: 16),
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 330), child: AspectRatio(aspectRatio: 1, child: ready
            ? _TurningCompass(bearing: _bearing!, heading: _heading!, aligned: _aligned)
            : const Center(child: Icon(Icons.explore_outlined, size: 100, color: AppColors.emerald)))),
          const SizedBox(height: 12), Text(status, textAlign: TextAlign.center, style: theme.textTheme.titleLarge?.copyWith(color: ready && _aligned ? AppColors.emerald : null)),
          const SizedBox(height: 4), Text(
            _noCompass ? 'اتجاه القبلة من موقعك ${_bearing?.round() ?? 0}° من الشمال باتجاه عقارب الساعة'
              : ready && !approximate ? 'حرّك الهاتف حتى تتطابق علامة القبلة مع المؤشر العلوي'
              : !ready && _needsHelp ? 'لا تصل قراءة من البوصلة. أبعد الهاتف عن المعادن وانزع الغطاء إن كان فيه مغناطيس، ثم حرّكه على شكل 8'
              : 'حرّك الهاتف على شكل 8 حتى تتحسن الدقة', textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
        ]))),
        const SizedBox(height: 12), IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (icon, value, label) in [
            (Icons.explore_outlined, _bearing == null ? '—' : '${_bearing!.round()}°', 'الاتجاه'),
            (Icons.route_outlined, _distance == null ? '—' : _distance! < 1000 ? '${_distance!.round()} م' : '${(_distance! / 1000).round()} كم', 'إلى الكعبة'),
            (Icons.gps_fixed, _accuracy == null ? '—' : _accuracy! <= 10 ? 'جيدة' : _accuracy! <= 20 ? 'متوسطة' : 'ضعيفة', 'دقة البوصلة'),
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

/// Turns the dial smoothly between readings, always along the shorter side.
class _TurningCompass extends StatefulWidget {
  const _TurningCompass({required this.bearing, required this.heading, required this.aligned});
  final double bearing, heading;
  final bool aligned;
  @override State<_TurningCompass> createState() => _TurningCompassState();
}

class _TurningCompassState extends State<_TurningCompass> {
  late double _turn = widget.heading;
  @override void didUpdateWidget(_TurningCompass old) {
    super.didUpdateWidget(old);
    _turn += qiblaRelativeAngle(widget.heading, _turn);
  }
  @override Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: _turn),
    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
    curve: Curves.easeOut,
    builder: (_, turn, _) => QiblaCompass(heading: turn % 360, relative: qiblaRelativeAngle(widget.bearing, turn), aligned: widget.aligned),
  );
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
      final text = TextPainter(text: TextSpan(text: entry.$1, style: TextStyle(color: entry.$2 == 0 ? AppColors.softGold : Colors.white.withValues(alpha: .85), fontSize: 13, fontFamily: 'Tajawal')), textDirection: TextDirection.rtl)..layout();
      text.paint(canvas, at(entry.$2 - heading, .70) - Offset(text.width / 2, text.height / 2));
    }

    // The arc left to turn, from the phone's direction to the Kaaba.
    if (!aligned && relative.abs() > 3) {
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
