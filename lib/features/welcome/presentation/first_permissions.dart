import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/prayer_notifications_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_ask_sheet.dart';
import '../../../widgets/app_design_widgets.dart';

/// Set when the person has been led to the questions of the phone, or had
/// nothing left to answer.
const _askedKey = 'first_permissions_asked';

/// Asks whoever passed the welcome pages without ever coming to the questions,
/// as when the app was closed before them.
Future<void> askMissedFirstPermissions(
  NavigatorState navigator,
  PrayerTimesProvider prayers, {
  Future<void> Function(BuildContext context)? onNotifications,
}) async {
  final preferences = await SharedPreferences.getInstance();
  if (preferences.getBool(_askedKey) == true) return;
  await askFirstPermissions(navigator, prayers,
      after: Future<void>.value(),
      location: true,
      notifications: true,
      onNotifications: onNotifications);
}

/// Tells once, over the home page after the welcome pages, why the phone will
/// ask, then lets it ask. Only what is missing is named, and nobody is asked
/// again for what they answered: not on the page of the choices, where
/// [location] and [notifications] tell what is still open, nor in the past.
Future<void> askFirstPermissions(
  NavigatorState navigator,
  PrayerTimesProvider prayers, {
  required Future<void> after,
  required bool location,
  required bool notifications,
  Future<void> Function(BuildContext context)? onNotifications,
}) async {
  try {
    await after;
    // The home page has come in by then.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final needsLocation = location &&
        !prayers.hasLocation &&
        await Geolocator.checkPermission() != LocationPermission.deniedForever;
    final needsNotifications = notifications &&
        !prayers.alertsEnabled &&
        !await prayers.alertsWereChosen();
    final preferences = await SharedPreferences.getInstance();
    if (!needsLocation && !needsNotifications) {
      await preferences.setBool(_askedKey, true);
      return;
    }
    if (!navigator.mounted) return;

    await showAppAskSheet(
      navigator.context,
      title: 'خطوة أخيرة',
      text: 'ليعمل التطبيق كما ينبغي، سيطلب جوالك إذنك',
      rows: [
        if (needsLocation)
          const _Permission(Icons.location_on_rounded, AppColors.emerald,
              'الموقع', 'لمواقيت الصلاة في مدينتك والقبلة'),
        if (needsNotifications)
          const _Permission(Icons.notifications_active_rounded,
              AppColors.goldAccent, 'الإشعارات', 'للأذان وأذكار الصباح والمساء'),
      ],
      yes: 'متابعة',
    );
    await preferences.setBool(_askedKey, true);

    // The phone asks one thing after the other. Finding the city takes a
    // while, and does not hold up the second question.
    var locating = Future<void>.value();
    if (needsLocation) {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        locating = prayers.useCurrentLocation();
      }
    }
    if (needsNotifications &&
        (await prayerNotificationsService.notificationsAreEnabled() ||
            await prayerNotificationsService.requestPermission())) {
      if (navigator.mounted) await onNotifications?.call(navigator.context);
      await locating;
      await prayers.setAlertsEnabled(true,
          requestLocation: false, permissionGranted: true);
    }
    await locating;
  } catch (error) {
    // Everything here can also be turned on in the settings.
    debugPrint('First permissions: $error');
  }
}

class _Permission extends StatelessWidget {
  const _Permission(this.icon, this.color, this.title, this.text);

  final IconData icon;
  final Color color;
  final String title, text;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : AppColors.forestGreen;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          TintedIconTile(
              icon: icon, color: dark ? AppColors.softGold : color, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: AppText.card,
                        fontWeight: FontWeight.w700,
                        color: ink)),
                Text(text,
                    style: TextStyle(
                        fontSize: AppText.row,
                        height: 1.4,
                        color: ink.withValues(alpha: .8))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
