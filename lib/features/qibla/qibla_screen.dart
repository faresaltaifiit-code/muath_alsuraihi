import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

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

  @override void initState() { super.initState(); WidgetsBinding.instance.addObserver(this); unawaited(_start()); }
  @override void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _active = false; _generation++;
      unawaited(_subscription?.cancel()); _subscription = null;
    } else if (state == AppLifecycleState.resumed) { _active = true; if (_subscription == null && !_starting) unawaited(_start()); }
  }
  @override void dispose() { WidgetsBinding.instance.removeObserver(this); unawaited(_subscription?.cancel()); super.dispose(); }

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
      setState(() { _bearing = bearing; _loading = false; });
      _subscription = _channel.receiveBroadcastStream().listen((event) {
        if (!mounted || event is! Map) return;
        final heading = event['heading'], accuracy = event['accuracy'];
        if (event['ready'] != true || heading is! num || accuracy is! num || !heading.isFinite || !accuracy.isFinite || heading < 0 || heading >= 360 || accuracy < 0) {
          setState(() { _heading = null; _accuracy = null; _aligned = false; }); return;
        }
        final delta = qiblaRelativeAngle(bearing, heading.toDouble()).abs();
        final aligned = delta <= 3 && accuracy <= 10;
        if (aligned && !_aligned) unawaited(HapticFeedback.lightImpact());
        setState(() { _heading = heading.toDouble(); _accuracy = accuracy.toDouble(); _aligned = aligned; });
      }, onError: (Object _) { unawaited(_subscription?.cancel()); _subscription = null; if (mounted) setState(() => _error = 'تعذرت قراءة البوصلة؛ تحقق من إذن الموقع والمستشعر.'); });
    } catch (error) {
      if (mounted) setState(() { _loading = false; _error = error is StateError ? error.message : 'تعذر تحديد الموقع. حاول مجددًا.'; });
    } finally { _starting = false; if (mounted && _active && generation != _generation && _subscription == null) unawaited(_start()); }
  }

  @override Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ready = _bearing != null && _heading != null && _accuracy != null && _accuracy! <= 20;
    final angle = ready ? qiblaRelativeAngle(_bearing!, _heading!) : 0.0;
    return Scaffold(appBar: AppBar(title: const Text('اتجاه القبلة')), body: SafeArea(child: Center(child:
      Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        if (_loading) const CircularProgressIndicator()
        else if (_error != null) ...[Text(_error!, textAlign: TextAlign.center), TextButton(onPressed: _start, child: const Text('إعادة المحاولة'))]
        else ...[
          Icon(Icons.explore_outlined, size: 55, color: theme.colorScheme.primary),
          const SizedBox(height: 20),
          Transform.rotate(angle: angle * math.pi / 180, child: Icon(Icons.navigation, size: 140, color: theme.colorScheme.primary)),
          const SizedBox(height: 20),
          Text(!ready ? 'حرّك الهاتف على شكل ٨ لمعايرة البوصلة' : _aligned ? 'أنت باتجاه القبلة' : 'حرّك الهاتف حتى يشير السهم للأعلى', textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text('أبعد الهاتف عن المعادن ومصادر التشويش', style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
        ],
      ])))));
  }
}
