import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/prayer_notifications_service.dart';
import '../../../core/utils/ready_preferences.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_layout.dart';
import '../data/dear.dart';
import '../data/siraj_reminders.dart';

/// The present moment, set by tests.
@visibleForTesting
DateTime Function() sirajClock = DateTime.now;

DateTime get sirajNow => sirajClock(); // ignore: invalid_use_of_visible_for_testing_member

/// Everyone in «سِراج الودّ», one and the same on all its pages.
final sirajKeeper = SirajKeeper._();

class SirajKeeper extends ValueNotifier<Siraj> {
  SirajKeeper._() : super(const Siraj());

  /// Reads them again, at once where the settings are ready.
  Future<void> load() async {
    if (readyPreferences case final prefs?) {
      value = Siraj.read(prefs);
    } else {
      value = Siraj.read(await SharedPreferences.getInstance());
    }
  }

  Dear? of(int slot) => value.people.where((dear) => dear.slot == slot).firstOrNull;

  /// Writes [siraj], then sets its reminders. [ask] is for one that was just
  /// asked for: the phone may have to allow it.
  Future<void> save(BuildContext context, Siraj siraj, {bool ask = false}) async {
    final calendar = context.read<PrayerTimesProvider>().hijriCalendar;
    value = siraj;
    await siraj.write(await SharedPreferences.getInstance());
    var told = true;
    try {
      if (ask) told = await prayerNotificationsService.requestPermission();
      await prayerNotificationsService.setSiraj(sirajCandidates(siraj, calendar, sirajNow));
    } catch (_) {
      // It is written all the same, and scheduled when the times are next.
    }
    if (ask && !told && context.mounted) {
      showAppMessage(context, 'حُفظ. اسمح بالإشعارات ليصلك التذكير');
    }
  }
}
