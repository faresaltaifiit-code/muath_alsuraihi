import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/prayer_notifications_service.dart';
import '../../../widgets/app_ask_sheet.dart';
import '../../../widgets/app_design_widgets.dart';

/// Android 14 and later send the adhan on time only if the person allows it in
/// the settings of the phone. Never shown where it is already allowed.
Future<void> askForExactAdhan(BuildContext context) async {
  if (!await prayerNotificationsService.needsExactPermission()) return;
  if (!context.mounted) return;
  final agreed = await showAppAskSheet(
    context,
    icon: Icons.alarm_on_rounded,
    title: 'الأذان في وقته بالضبط',
    text: 'يحتاج جوالك إلى إذنك مرة واحدة فقط.',
    points: const [
      (Icons.touch_app_outlined, 'اضغط «السماح» لتفتح إعدادات جوالك'),
      (Icons.toggle_on_outlined, 'فعّل الزر، ثم ارجع إلى التطبيق'),
      (Icons.schedule_rounded, 'بدونه قد يتأخر الأذان عن وقته'),
    ],
    yes: 'السماح',
    no: 'لاحقًا',
  );
  if (agreed) await prayerNotificationsService.requestExactPermission();
}

/// Offers the permission again as long as it is missing, and is otherwise not
/// there at all.
class ExactAdhanTile extends StatefulWidget {
  const ExactAdhanTile({super.key});

  @override
  State<ExactAdhanTile> createState() => _ExactAdhanTileState();
}

class _ExactAdhanTileState extends State<ExactAdhanTile>
    with WidgetsBindingObserver {
  bool _missing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_check());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _check() async {
    final missing = await prayerNotificationsService.needsExactPermission();
    if (mounted && missing != _missing) setState(() => _missing = missing);
  }

  @override
  Widget build(BuildContext context) => !_missing
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 10),
          child: AppListCard(children: [
            AppListRow(
              icon: Icons.alarm_on_rounded,
              color: AppColors.goldAccent,
              title: 'الأذان في وقته بالضبط',
              subtitle: 'اضغط للسماح به',
              onTap: () async {
                await askForExactAdhan(context);
                await _check();
              },
            ),
          ]),
        );
}
