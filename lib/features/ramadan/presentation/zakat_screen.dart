import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/arabic_count.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../widgets/app_day_picker.dart' show hijriCalendarOf;
import '../../../widgets/app_design_widgets.dart';
import '../data/ramadan_alerts.dart';
import 'ramadan_marks.dart';
import 'ramadan_page.dart';

const zakatTitle = 'طُهرة الصائم';

/// How much zakat al-fitr a family gives, and when.
class ZakatScreen extends StatefulWidget {
  const ZakatScreen({super.key, this.clock = DateTime.now});
  final DateTime Function() clock;

  @override
  State<ZakatScreen> createState() => _ZakatScreenState();
}

class _ZakatScreenState extends State<ZakatScreen> {
  static const _family = 'zakat_family', _most = 60;
  SharedPreferences? _prefs;
  int _people = 1;
  RamadanAlerts _alerts = const RamadanAlerts();

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        _prefs = prefs;
        _people = (prefs.getInt(_family) ?? 1).clamp(1, _most);
        _alerts = RamadanAlerts.read(prefs);
      });
    });
  }

  void _count(int by) {
    setState(() => _people = (_people + by).clamp(1, _most));
    _prefs?.setInt(_family, _people);
  }

  Future<void> _give(int? year) async {
    final prefs = _prefs;
    if (prefs == null) return;
    final prayers = context.read<PrayerTimesProvider?>();
    setState(() => _alerts = _alerts.withZakat(year));
    await _alerts.write(prefs);
    try {
      await prayers?.refreshNotifications();
    } catch (_) { /* The next opening of the app tries again. */ }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme, short = MediaQuery.sizeOf(context).height < 640;
    final heading = text.titleMedium?.copyWith(fontSize: 20);
    final date = hijriCalendarOf(context).dateOf(widget.clock());
    // It is given in Ramadan, and who forgot makes it up after the prayer.
    final year = date != null && (date.month == ramadan || date.month == ramadan + 1 && date.day <= 3)
        ? date.year : null;
    final given = year != null && _alerts.zakatGiven == year;
    Widget step(IconData icon, String name, int by) => IconButton.filled(
          tooltip: name,
          style: IconButton.styleFrom(backgroundColor: AppColors.softGold,
              foregroundColor: AppColors.forestGreen, fixedSize: const Size.square(46),
              disabledBackgroundColor: AppColors.softGold.withValues(alpha: .4)),
          onPressed: _people + by < 1 || _people + by > _most ? null : () => _count(by),
          icon: Icon(icon, size: 26),
        );
    Widget amount(int number, String noun) => Expanded(child: Column(children: [
          Text('$number', style: text.titleLarge?.copyWith(fontFamily: AppFonts.text,
              fontSize: short ? 30 : 46, height: 1.15)),
          Text(noun, style: text.bodyLarge?.copyWith(fontSize: AppText.row, color: ramadanBrown(context))),
        ]));
    final small = text.bodyMedium?.copyWith(fontSize: AppText.body);
    final strong = text.bodyLarge?.copyWith(fontSize: AppText.row, height: 1.4, fontWeight: FontWeight.w700);
    Widget time(Color color, String title, String line, {bool last = false}) => IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Column(children: [
              StarMark(color: color, size: 24),
              if (!last) Expanded(child: Container(width: 2, color: quietStar(context))),
            ]),
            const SizedBox(width: 12),
            Expanded(child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : short ? 6 : 14),
              child: short
                  ? Row(children: [
                      Text(title, style: strong),
                      const SizedBox(width: 8),
                      Expanded(child: FittedBox(fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerEnd, child: Text(line, style: small))),
                    ])
                  : Column(crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Text(title, style: strong), Text(line, style: small)]),
            )),
          ]),
        );
    return RamadanPage(
      title: zakatTitle,
      icon: Icons.grain_rounded,
      sky: short ? 94 : 128,
      head: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('كم عدد أفراد أسرتك؟', style: TextStyle(fontFamily: AppFonts.title, fontSize: 21,
              height: 1.4, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(height: 7),
          Row(mainAxisSize: MainAxisSize.min, children: [
            step(Icons.add_rounded, 'زِد فردًا', 1),
            SizedBox(width: 84, child: Text('$_people', key: const ValueKey('zakat-people'),
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 44, height: 1.15,
                    fontWeight: FontWeight.w700, color: Colors.white))),
            step(Icons.remove_rounded, 'أنقص فردًا', -1),
          ]),
        ]),
      ),
      foot: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 8),
        if (year == null)
          Text('في رمضان يظهر هنا زر «أخرجتها»، وبه تتوقف تنبيهات الزكاة.',
              textAlign: TextAlign.center, style: text.bodyLarge)
        else if (given) ...[
          Text('أُخرجت، تقبّل الله منك', textAlign: TextAlign.center,
              style: text.titleMedium?.copyWith(fontSize: AppText.card, color: ramadanBrown(context))),
          const SizedBox(height: 6),
          OutlinedButton(style: secondButtonStyle(context),
              onPressed: () => _give(null), child: const Text('لم أخرجها بعد')),
        ] else ...[
          Text('إذا ضغطتها تتوقف تنبيهات الزكاة', textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(fontSize: AppText.body)),
          const SizedBox(height: 6),
          FilledButton.icon(key: const ValueKey('zakat-given'), style: mainButtonStyle,
              onPressed: () => _give(year), icon: const Icon(Icons.check_rounded, size: 20),
              label: const Text('أخرجتها')),
        ],
      ]),
      children: [
        if (!short) ...[GoldHeading('مقدارها', style: heading), const SizedBox(height: 7)],
        RamadanCard(
          padding: EdgeInsets.symmetric(vertical: short ? 6 : 13),
          child: IntrinsicHeight(child: Row(children: [
            amount(_people, arabicNoun(_people,
                one: 'صاع', two: 'صاعان', few: 'آصُع', many: 'صاعًا', plain: 'صاع')),
            const VerticalDivider(width: 1),
            amount(_people * 3, 'كيلو تقريبًا'),
          ])),
        ),
        const SizedBox(height: 6),
        Text('صاع عن كل فرد من قوت البلد كالأرز، نحو 3 كيلو.\nالمصدر: الشيخ عبدالعزيز بن باز رحمه الله',
            textAlign: TextAlign.center, style: text.bodyMedium?.copyWith(fontSize: AppText.body)),
        SizedBox(height: short ? 3 : 10),
        GoldHeading('وقتها', style: heading),
        SizedBox(height: short ? 3 : 7),
        RamadanCard(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: short ? 8 : 13),
          child: Column(children: [
            time(AppColors.emerald, 'يجوز إخراجها', 'قبل العيد بيوم أو يومين'),
            time(AppColors.goldAccent, 'أفضل وقتها', 'صباح العيد قبل الصلاة'),
            time(Theme.of(context).brightness == Brightness.dark ? AppColors.softGold : AppColors.forestGreen,
                'لا تؤخّرها', 'عن صلاة العيد', last: true),
          ]),
        ),
      ],
    );
  }
}
