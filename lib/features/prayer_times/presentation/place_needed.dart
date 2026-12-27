import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_design_widgets.dart';

/// Why the phone does not give its place.
enum PlaceTrouble {
  /// The person was not asked yet, or may still be asked.
  permission,

  /// The person said no, and only the settings can change it.
  refused,

  /// The location of the whole phone is off.
  service,
}

/// What the phone knows without asking the person anything.
Future<PlaceTrouble?> placeTrouble() async {
  if (!await Geolocator.isLocationServiceEnabled()) return PlaceTrouble.service;
  return switch (await Geolocator.checkPermission()) {
    LocationPermission.denied || LocationPermission.unableToDetermine => PlaceTrouble.permission,
    LocationPermission.deniedForever => PlaceTrouble.refused,
    _ => null,
  };
}

/// Asks for the place, or opens the settings where asking is not enough. Null
/// means that it is allowed now.
Future<PlaceTrouble?> askForPlace() async {
  final trouble = await placeTrouble();
  if (trouble == PlaceTrouble.service) {
    await Geolocator.openLocationSettings();
  } else if (trouble == PlaceTrouble.refused) {
    await Geolocator.openAppSettings();
  } else if (trouble == PlaceTrouble.permission) {
    final asked = Stopwatch()..start();
    final answer = await Geolocator.requestPermission();
    if (answer == LocationPermission.denied) return PlaceTrouble.permission;
    if (answer != LocationPermission.deniedForever) return null;
    // Android tells of an old refusal only when it is asked, and then answers
    // at once. Whoever has just said no is not sent to the settings.
    if (asked.elapsedMilliseconds < 500) await Geolocator.openAppSettings();
    return PlaceTrouble.refused;
  }
  return trouble;
}

/// The button of Home and of the prayer times: the times follow the answer. When
/// the person comes back from the settings, the app looks for the place itself.
Future<PlaceTrouble?> turnOnPrayerPlace(PrayerTimesProvider prayers) async {
  if (prayers.isRefreshing) return null;
  try {
    final trouble = await askForPlace();
    if (trouble == null) await prayers.useCurrentLocation();
    return trouble;
  } catch (_) {
    return PlaceTrouble.permission;
  }
}

/// Says that a page needs the place of the phone, with a button that leads to it.
class PlaceNeeded extends StatelessWidget {
  const PlaceNeeded({
    super.key,
    required this.title,
    required this.purpose,
    required this.trouble,
    required this.onTurnOn,
    this.onChooseCity,
    this.star = true,
  });

  final String title;

  /// What the person gets: «ويظهر لك الاتجاه مباشرة».
  final String purpose;
  final PlaceTrouble trouble;
  final VoidCallback? onTurnOn;
  final VoidCallback? onChooseCity;
  final bool star;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final iPhone = defaultTargetPlatform == TargetPlatform.iOS;
    final reason = switch (trouble) {
      PlaceTrouble.permission => 'اسمح للتطبيق بموقعك، $purpose.',
      PlaceTrouble.refused => 'إذن الموقع مغلق. افتح الإعدادات واسمح للتطبيق بالموقع، ثم ارجع هنا، $purpose.',
      PlaceTrouble.service when iPhone =>
        'خدمات الموقع مغلقة في جوالك. تجدها في الإعدادات، ثم «الخصوصية والأمن». فعّلها وارجع هنا، $purpose.',
      PlaceTrouble.service => 'الموقع مغلق في جوالك. فعّله وارجع هنا، $purpose.',
    };
    const shape = Size.fromHeight(52);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (star) ...[const PlaceOffStar(size: 92), const SizedBox(height: 10)],
          Text(title, textAlign: TextAlign.center, style: text.headlineSmall),
          const SizedBox(height: 6),
          Text(reason, textAlign: TextAlign.center, style: text.bodyLarge?.copyWith(height: 1.6)),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: shape),
            onPressed: onTurnOn,
            icon: const Icon(Icons.location_on_rounded),
            label: Text(trouble == PlaceTrouble.refused ? 'افتح الإعدادات' : 'تفعيل الموقع'),
          ),
          if (onChooseCity != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  minimumSize: shape, side: const BorderSide(color: AppColors.goldAccent)),
              onPressed: onChooseCity,
              icon: const Icon(Icons.location_city_rounded),
              label: const Text('اختر مدينتك'),
            ),
          ],
        ]),
      ),
    );
  }
}

/// The star of the app with a place that is off.
class PlaceOffStar extends StatelessWidget {
  const PlaceOffStar({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: StarNumberBadge(
          number: 0,
          size: size,
          child: Icon(Icons.location_off_rounded, size: size * .37, color: AppColors.goldAccent),
        ),
      );
}

/// The message in place of the table of the prayers.
class PrayerPlaceNeeded extends StatefulWidget {
  const PrayerPlaceNeeded({super.key, required this.onChooseCity});
  final VoidCallback onChooseCity;

  @override
  State<PrayerPlaceNeeded> createState() => _PrayerPlaceNeededState();
}

class _PrayerPlaceNeededState extends State<PrayerPlaceNeeded> with WidgetsBindingObserver {
  PlaceTrouble _trouble = PlaceTrouble.permission;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_look());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_look());
  }

  Future<void> _look() async {
    try {
      final trouble = await placeTrouble();
      // Android forgets to tell of a refusal that the button has met already.
      if (!mounted || trouble == null ||
          trouble == PlaceTrouble.permission && _trouble == PlaceTrouble.refused) {
        return;
      }
      setState(() => _trouble = trouble);
    } catch (_) { /* The button asks again. */ }
  }

  Future<void> _turnOn() async {
    final trouble = await turnOnPrayerPlace(context.read<PrayerTimesProvider>());
    if (mounted && trouble != null) setState(() => _trouble = trouble);
  }

  @override
  Widget build(BuildContext context) => PlaceNeeded(
        title: 'المواقيت تحتاج موقعك',
        purpose: 'وتظهر لك مواقيت مدينتك مباشرة',
        trouble: _trouble,
        onTurnOn: () => unawaited(_turnOn()),
        onChooseCity: widget.onChooseCity,
      );
}
