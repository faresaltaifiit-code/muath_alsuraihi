import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/device_vibrate.dart';
import 'magnetic_declination.dart';

/// Initial great-circle bearing relative to geographic north.
double qiblaBearing(double latitude, double longitude) {
  if (!latitude.isFinite || !longitude.isFinite || latitude.abs() > 90 || longitude.abs() > 180) {
    throw ArgumentError('Invalid coordinates');
  }
  const kaabaLatitude = 21.422487;
  const kaabaLongitude = 39.826206;
  const radians = math.pi / 180;
  final lat = latitude * radians, targetLat = kaabaLatitude * radians;
  final lonDelta = (kaabaLongitude - longitude) * radians;
  final y = math.sin(lonDelta) * math.cos(targetLat);
  final x = math.cos(lat) * math.sin(targetLat) - math.sin(lat) * math.cos(targetLat) * math.cos(lonDelta);
  if (x.abs() < 1e-12 && y.abs() < 1e-12) throw StateError('Qibla direction is undefined at this location');
  return (math.atan2(y, x) / radians + 360) % 360;
}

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
    if (delta.abs() > 3 || !_armed) { _timer?.cancel(); _timer = null; return; }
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
  double? _bearing, _heading, _accuracy;
  String? _error;
  bool _loading = true, _aligned = false;
  bool _starting = false, _active = true;
  int _generation = 0;
  Timer? _helpTimer;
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
      _alignment.update(null, null);
      unawaited(_subscription?.cancel()); _subscription = null;
    } else if (state == AppLifecycleState.resumed) { _active = true; if (_subscription == null && !_starting) unawaited(_start()); }
  }
  @override void dispose() { _helpTimer?.cancel(); _alignment.dispose(); WidgetsBinding.instance.removeObserver(this); unawaited(_subscription?.cancel()); super.dispose(); }

  Future<void> _start() async {
    if (_subscription != null || _starting || !_active) return;
    _starting = true;
    final generation = _generation;
    if (mounted) setState(() { _loading = true; _error = null; _heading = null; _accuracy = null; _aligned = false; });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw StateError('فعّل خدمات الموقع ثم حاول مجددًا.');
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.deniedForever) throw StateError('فعّل إذن الموقع من إعدادات الجهاز.');
      if (permission == LocationPermission.denied) throw StateError('نحتاج إذن الموقع لحساب اتجاه القبلة.');
      final position = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high))
          .timeout(const Duration(seconds: 20));
      if (!position.accuracy.isFinite || position.accuracy < 0 || position.accuracy > 10000) {
        throw StateError('الموقع غير دقيق بما يكفي؛ فعّل الموقع الدقيق ثم حاول مجددًا.');
      }
      final bearing = qiblaBearing(position.latitude, position.longitude);
      if (!mounted || !_active || generation != _generation) return;
      setState(() { _bearing = bearing; _loading = false; _needsHelp = false; });
      _helpTimer?.cancel();
      _helpTimer = Timer(const Duration(seconds: 6), () {
        if (mounted && _heading == null) setState(() => _needsHelp = true);
      });
      final declination = magneticDeclination(position.latitude, position.longitude, DateTime.now());
      _subscription = _channel.receiveBroadcastStream({
        // Android needs the position to turn magnetic north into true north.
        'latitude': position.latitude, 'longitude': position.longitude,
      }).listen((event) {
        if (!mounted || event is! Map) return;
        final heading = qiblaTrueHeading(event, declination);
        if (heading == null) {
          _alignment.update(null, null);
          setState(() { _heading = null; _accuracy = null; _aligned = false; }); return;
        }
        final accuracy = (event['accuracy'] as num).toDouble();
        final delta = qiblaRelativeAngle(bearing, heading).abs();
        _alignment.update(delta, accuracy);
        setState(() { _heading = heading; _accuracy = accuracy; _aligned = delta <= 3 && accuracy <= qiblaReliableAccuracy && _alignment.confirmed; });
      }, onError: (Object _) { unawaited(_subscription?.cancel()); _subscription = null; if (mounted) setState(() => _error = 'تعذرت قراءة البوصلة؛ تحقق من إذن الموقع والمستشعر.'); });
    } catch (error) {
      if (mounted) setState(() { _loading = false; _error = error is StateError ? error.message : 'تعذر تحديد الموقع. حاول مجددًا.'; });
    } finally { _starting = false; if (mounted && _active && generation != _generation && _subscription == null) unawaited(_start()); }
  }

  @override Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final ready = _bearing != null && _heading != null && _accuracy != null && _accuracy! <= qiblaApproximateAccuracy;
    final approximate = ready && _accuracy! > qiblaReliableAccuracy;
    final angle = ready ? qiblaRelativeAngle(_bearing!, _heading!) : 0.0;
    final status = !ready ? 'حرّك الهاتف لمعايرة البوصلة' : _aligned ? 'أنت باتجاه القبلة' : approximate ? (angle.abs() <= 3 ? 'اتجاه القبلة تقريبًا' : 'تقريبًا ${angle > 0 ? 'يمينًا' : 'يسارًا'} ${angle.abs().round()}°') : angle.abs() <= 3 ? 'ثبّت الهاتف للتأكد من الاتجاه' : 'اتجه ${angle > 0 ? 'يمينًا' : 'يسارًا'} ${angle.abs().round()}°';
    return Scaffold(appBar: AppBar(title: const Text('اتجاه القبلة')), body: SafeArea(child:
      _loading ? const Center(child: CircularProgressIndicator()) :
      _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, textAlign: TextAlign.center), TextButton(onPressed: _start, child: const Text('إعادة المحاولة'))])) :
      ListView(padding: const EdgeInsets.all(16), children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.location_on_outlined, color: AppColors.emerald, size: 20), Text('اتجاه القبلة من موقعك الحالي', style: theme.textTheme.bodySmall)]),
        const SizedBox(height: 16),
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 330), child: AspectRatio(aspectRatio: 1, child: ready
            ? QiblaCompass(heading: _heading!, relative: angle, aligned: _aligned)
            : const Center(child: Icon(Icons.explore_outlined, size: 100, color: AppColors.emerald)))),
          const SizedBox(height: 12), Text(status, textAlign: TextAlign.center, style: theme.textTheme.titleLarge?.copyWith(color: ready && _aligned ? AppColors.emerald : null)),
          const SizedBox(height: 4), Text(
            ready && !approximate ? 'حرّك الهاتف حتى تتطابق علامة القبلة مع المؤشر العلوي'
              : !ready && _needsHelp ? 'لا تصل قراءة من البوصلة. أبعد الهاتف عن المعادن وانزع الغطاء إن كان فيه مغناطيس، ثم حرّكه على شكل 8'
              : 'حرّك الهاتف على شكل 8 حتى تتحسن الدقة', textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
        ]))),
        const SizedBox(height: 12), Row(children: [
          Expanded(child: Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(children: [const Icon(Icons.explore_outlined, color: AppColors.emerald), Text(_bearing == null ? '—' : '${_bearing!.round()}°', style: theme.textTheme.titleLarge), const Text('اتجاه القبلة')])))),
          Expanded(child: Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(children: [const Icon(Icons.gps_fixed, color: AppColors.emerald), Text(_accuracy == null ? '—' : _accuracy! <= 10 ? 'جيدة' : _accuracy! <= 20 ? 'متوسطة' : 'ضعيفة', style: theme.textTheme.titleLarge), const Text('دقة البوصلة')])))),
        ]),
        const SizedBox(height: 12), Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: dark ? AppColors.darkSecondarySurface : AppColors.lightSecondarySurface, borderRadius: BorderRadius.circular(22)), child: Row(children: [
          const Icon(Icons.phone_android, color: AppColors.goldAccent), const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('معايرة البوصلة', style: theme.textTheme.titleMedium), Text('ضع الهاتف بشكل أفقي وبعيدًا عن المعادن ومصادر التشويش.', style: theme.textTheme.bodySmall)])),
        ])),
      ])));
  }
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
    final radius = size.shortestSide * .46;
    final paint = Paint()..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, paint..shader = const LinearGradient(colors: [AppColors.emerald, AppColors.forestGreen], begin: Alignment.topRight, end: Alignment.bottomLeft).createShader(Rect.fromCircle(center: center, radius: radius)));
    canvas.drawCircle(center, radius + 5, Paint()..style = PaintingStyle.stroke..strokeWidth = aligned ? 3 : 1.3..color = aligned ? AppColors.emerald : AppColors.goldAccent.withValues(alpha: .5));
    canvas.save(); canvas.translate(center.dx, center.dy); canvas.rotate(-heading * math.pi / 180);
    for (var i = 0; i < 72; i++) {
      final angle = i * math.pi / 36;
      final outer = radius * .92, inner = radius * (i % 6 == 0 ? .82 : .87);
      canvas.drawLine(Offset(math.sin(angle) * inner, -math.cos(angle) * inner), Offset(math.sin(angle) * outer, -math.cos(angle) * outer), Paint()..color = AppColors.softGold.withValues(alpha: i % 6 == 0 ? 1 : .55)..strokeWidth = i % 6 == 0 ? 2 : 1);
    }
    canvas.restore();
    for (final entry in [('شمال', 0.0), ('شرق', 90.0), ('جنوب', 180.0), ('غرب', 270.0)]) {
      final angle = (entry.$2 - heading) * math.pi / 180;
      final text = TextPainter(text: TextSpan(text: entry.$1, style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'Tajawal')), textDirection: TextDirection.rtl)..layout();
      text.paint(canvas, center + Offset(math.sin(angle) * radius * .7 - text.width / 2, -math.cos(angle) * radius * .7 - text.height / 2));
    }
    canvas.drawCircle(center, radius * .38, Paint()..color = AppColors.softGold.withValues(alpha: .2)..style = PaintingStyle.stroke);
    final angle = relative * math.pi / 180;
    final direction = Offset(math.sin(angle), -math.cos(angle));
    final target = center + direction * radius * .90;
    canvas.drawLine(center, target, Paint()..color = AppColors.softGold..strokeWidth = 2);
    canvas.drawCircle(target, radius * .14, Paint()..color = AppColors.softGold);
    final cube = Rect.fromCenter(center: target, width: radius * .16, height: radius * .16);
    canvas.drawRRect(RRect.fromRectAndRadius(cube, const Radius.circular(2)), Paint()..color = AppColors.forestGreen);
    canvas.drawLine(Offset(cube.left, cube.top + cube.height * .3), Offset(cube.right, cube.top + cube.height * .3), Paint()..color = AppColors.goldAccent..strokeWidth = 2);
    canvas.drawCircle(center, radius * .12, Paint()..color = AppColors.forestGreen);
    canvas.drawCircle(center, radius * .12, Paint()..style = PaintingStyle.stroke..color = AppColors.softGold);
    final pointer = Path()..moveTo(center.dx, center.dy - radius - 2)..lineTo(center.dx - 8, center.dy - radius + 12)..lineTo(center.dx + 8, center.dy - radius + 12)..close();
    canvas.drawPath(pointer, Paint()..color = aligned ? AppColors.emerald : AppColors.goldAccent);
  }
  @override bool shouldRepaint(covariant _CompassPainter old) => old.heading != heading || old.relative != relative || old.aligned != aligned;
}
