import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../widgets/app_design_widgets.dart';

const _soon = 'قريبًا';

/// «مِشكاة رمضان»: everything the section will hold. Nothing in it opens yet.
class MishkatScreen extends StatelessWidget {
  const MishkatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void later() => showAppMessage(context, _soon);
    Widget tile(IconData icon, Color color, String title) =>
        SquareTile(icon: icon, color: color, title: title, subtitle: _soon, onTap: later);
    Widget row(IconData icon, Color color, String title) => AppListCard(children: [
          AppListRow(icon: icon, color: color, title: title, subtitle: _soon,
              trailing: const AppChevron(), onTap: later),
        ]);
    const gap = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(title: const Text('مِشكاة رمضان')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(18, 6, 18, 20 + MediaQuery.paddingOf(context).bottom),
        children: [
          row(Icons.menu_book_rounded, AppColors.emerald, 'ختمة رمضان'),
          gap,
          SquarePair(
            tile(Icons.volunteer_activism_rounded, AppColors.goldAccent, 'القنوت والأدعية'),
            tile(Icons.mosque_rounded, AppColors.emerald, 'صفة العمرة'),
          ),
          gap,
          SquarePair(
            tile(Icons.help_outline_rounded, AppColors.emerald, 'نوازل الصيام'),
            tile(Icons.grain_rounded, AppColors.goldAccent, 'زكاة الفطر'),
          ),
          gap,
          row(Icons.notifications_active_outlined, AppColors.goldAccent, 'تنبيهات رمضان'),
        ],
      ),
    );
  }
}
