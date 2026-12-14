import 'package:flutter/material.dart';
import '../../prayer_times/presentation/prayer_times_screen.dart';

/// Keep existing navigation entry points while presenting one settings page.
class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => const PrayerTimesScreen();
}
