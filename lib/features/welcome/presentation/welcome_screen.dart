import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/constants/app_colors.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../core/services/prayer_notifications_service.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../navigation/presentation/root_navigation_screen.dart';
import '../../prayer_times/presentation/prayer_times_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _controller = PageController();
  var _page = 0;

  bool _location = false, _finishing = false;
  bool? _prayers;
  bool _notificationsGranted = false, _choosingNotifications = false;
  bool _notificationChoiceMade = false;
  Future<void> _chooseLocation(bool enabled) async {
    if (!enabled) { setState(() => _location = false); return; }
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (mounted) setState(() => _location = permission == LocationPermission.always || permission == LocationPermission.whileInUse);
    } catch (_) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر طلب إذن الموقع'))); }
  }
  Future<void> _chooseNotification(bool enabled) async {
    if (_choosingNotifications) return;
    if (!enabled) {
      setState(() { _prayers = false; _notificationChoiceMade = true; });
      return;
    }
    setState(() => _choosingNotifications = true);
    try {
      _notificationsGranted = await prayerNotificationsService.notificationsAreEnabled() ||
          await prayerNotificationsService.requestPermission();
      if (!mounted) return;
      if (_notificationsGranted) {
        setState(() { _prayers = true; _notificationChoiceMade = true; });
      } else {
        await showPrayerNotificationPermissionHelp(context, context.read<PrayerTimesProvider>());
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر طلب إذن الإشعارات')),
      );
    } finally {
      if (mounted) setState(() => _choosingNotifications = false);
    }
  }
  static const _pages = <_WelcomePageData>[
    _WelcomePageData(icon: Icons.headphones_rounded, line: 'بسم الله الرحمن الرحيم', title: 'التلاوات والاستماع', points: [
      (Icons.graphic_eq_rounded, 'تلاوات القارئ معاذ السريحي'),
      (Icons.download_rounded, 'تنزيل للاستماع دون إنترنت'),
      (Icons.bedtime_rounded, 'مؤقت نوم وتحكم في سرعة القراءة'),
      (Icons.verified_rounded, 'مجاني بلا إعلانات أو اشتراكات'),
    ]),
    _WelcomePageData(icon: Icons.menu_book_rounded, title: 'المصحف والختمة', points: [
      (Icons.search_rounded, 'ابحث عن أي آية وانتقل إليها'),
      (Icons.fit_screen_rounded, '«ملاءمة النص»: الصفحة تملأ شاشة جوالك'),
      (Icons.palette_rounded, 'تلوين التجويد مع دليل للألوان'),
      (Icons.bookmarks_rounded, 'أربعة فواصل ملونة، وقلم للتظليل'),
      (Icons.event_available_rounded, 'خطة ختمة وورد يومي مع تذكير'),
    ]),
    _WelcomePageData(icon: Icons.mic_rounded, title: 'الحفظ والتسميع', points: [
      (Icons.repeat_rounded, '«كرّر للحفظ»: يعيد لك الآيات بصوت القارئ معاذ السريحي'),
      (Icons.record_voice_over_rounded, 'يتابعك كلمة بكلمة، ويلقّنك إذا توقفت'),
      (Icons.notifications_active_rounded, 'جرس عند الخطأ، وتختار: تكمل أو تعيد الكلمة'),
      (Icons.quiz_rounded, 'ترى أخطاءك على المصحف، و«اختبرني» يختبر حفظك'),
      (Icons.lock_rounded, 'صوتك يبقى على جهازك'),
    ]),
    _WelcomePageData(icon: Icons.favorite_rounded, title: 'زادك اليومي', points: [
      (Icons.wb_twilight, 'أذكار الصباح والمساء والنوم وبعد الصلاة'),
      (Icons.touch_app_rounded, 'عداد يتابع تقدمك، وسرعة الصوت حتى ×2'),
      (Icons.headphones_rounded, 'أذكار الصباح والمساء بصوت راشد الحليبة'),
      (Icons.menu_book_rounded, 'أدعية من القرآن والسنة'),
    ]),
    _WelcomePageData(icon: Icons.explore_rounded, title: 'الصلاة والقبلة', points: [
      (Icons.schedule_rounded, 'مواقيت الصلاة والإقامة حسب مدينتك'),
      (Icons.volume_up_rounded, 'أذان كامل أو أول تكبيرتين، بصوت معاذ السريحي أو أحمد النفيس'),
      (Icons.notifications_rounded, 'أو تنبيه بنغمة إشعارات جوالك'),
      (Icons.explore_rounded, 'اتجاه القبلة ومواقيت النوافل'),
    ]),
    _WelcomePageData(icon: Icons.tune_rounded, title: 'خصّص تجربتك'),
  ];

  Future<void> _finish({bool applyChoices = true}) async {
    if (_finishing || _choosingNotifications) return;
    setState(() => _finishing = true);
    final settings = context.read<SettingsProvider>();
    final prayers = context.read<PrayerTimesProvider>();
    if (applyChoices) unawaited(_applyChoices(prayers));
    await settings.completeWelcome();
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => const RootNavigationScreen()));
  }

  Future<void> _applyChoices(PrayerTimesProvider prayers) async {
    if (_location) { try { await prayers.useCurrentLocation(); } catch (_) {} }
    // Leaving the welcome pages unchanged must preserve the saved choice.
    if (!_notificationChoiceMade) return;
    if (_prayers == false) {
      try { await prayers.setAlertsEnabled(false, requestLocation: false); } catch (_) {}
    } else if (_notificationsGranted && _prayers == true) {
      try { await prayers.setAlertsEnabled(true, requestLocation: false, permissionGranted: true); } catch (_) {}
    }

  }

  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _pages.length - 1;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.topStart,
                child: isLast
                    ? const SizedBox(height: 48)
                    : TextButton(
                        onPressed: () => _finish(applyChoices: false),
                        child: const Text('\u062a\u062e\u0637\u064e\u0651'),
                      ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _pages.length,
                  onPageChanged: (value) => setState(() => _page = value),
                  itemBuilder: (context, index) => index == _pages.length - 1 ?
                    SingleChildScrollView(padding: _topSpace(context), child: Column(children: [
                      _WelcomeHero(
                        icon: _pages[index].icon,
                        animate: !reduceMotion && index == _page,
                        animationsAllowed: !reduceMotion,
                      ),
                      const SizedBox(height: 22),
                      Text(_pages[index].title, textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.displaySmall),
                      const SizedBox(height: 12),
                      const Text('يمكنك تغيير اختياراتك لاحقًا.', textAlign: TextAlign.center),
                      SwitchListTile(title: const Text('الموقع'), subtitle: const Text('لمواقيت الصلاة واتجاه القبلة'), value: _location, onChanged: _chooseLocation),
                      SwitchListTile(title: const Text('إشعارات الصلاة والأذكار'),
                        subtitle: const Text('تذكيرات يومية بمواعيد الصلاة والأذكار والعبادات'),
                        value: _prayers ?? context.watch<PrayerTimesProvider>().alertsEnabled,
                        onChanged: _choosingNotifications ? null : _chooseNotification),
                    ])) : _WelcomePage(
                    data: _pages[index],
                    animate: !reduceMotion && index == _page,
                    animationsAllowed: !reduceMotion,
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_pages.length, (index) => AnimatedContainer(
                  duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 250),
                  width: index == _page ? 26 : 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: index == _page ? AppColors.goldAccent : Theme.of(context).dividerColor,
                    borderRadius: BorderRadius.circular(99),
                  ),
                )),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: FilledButton.icon(
                  onPressed: _choosingNotifications || _finishing ? null : isLast
                      ? () => _finish()
                      : () => _controller.nextPage(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOut,
                          ),
                  // PageView advances toward the left in RTL. Keep the next
                  // arrow pointing left instead of mirroring it to the right.
                  icon: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Icon(
                      isLast
                          ? Icons.play_arrow_rounded
                          : Icons.arrow_back_rounded,
                    ),
                  ),
                  label: Text(isLast
                      ? 'ابدأ الآن'
                      : '\u0627\u0644\u062a\u0627\u0644\u064a'),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

// The circle keeps its place from page to page.
EdgeInsets _topSpace(BuildContext context) {
  final height = MediaQuery.sizeOf(context).height;
  return EdgeInsets.only(top: height < 700 ? 0 : height * .03);
}

class _WelcomePage extends StatelessWidget {
  const _WelcomePage({
    required this.data,
    required this.animate,
    required this.animationsAllowed,
  });
  final _WelcomePageData data;
  final bool animate;
  final bool animationsAllowed;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '${data.title}. ${data.points.map((point) => point.$2).join('. ')}',
        child: SingleChildScrollView(padding: _topSpace(context), child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _WelcomeHero(
              icon: data.icon,
              animate: animate,
              animationsAllowed: animationsAllowed,
            ),
            SizedBox(height: MediaQuery.sizeOf(context).height < 700 ? 10 : 22),
            if (data.line != null) ...[
              Text(data.line!, style: const TextStyle(color: AppColors.goldAccent, fontSize: 20, fontFamily: 'Amiri')),
              const SizedBox(height: 12),
            ],
            Text(data.title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.displaySmall),
            const SizedBox(height: 14),
            for (final (icon, text) in data.points) Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: AppColors.goldAccent.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, size: 22, color: AppColors.goldAccent),
                ),
                const SizedBox(width: 14),
                Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: 16, height: 1.4))),
              ]),
            ),
          ],
        )),
      );
}

class _WelcomeHero extends StatelessWidget {
  const _WelcomeHero({
    required this.icon,
    required this.animate,
    required this.animationsAllowed,
  });

  final IconData icon;
  final bool animate;
  final bool animationsAllowed;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        // Leaves room for the words on a small phone or with large text.
        dimension: MediaQuery.sizeOf(context).height < 700 ? 110 : 190,
        child: FittedBox(child: SizedBox.square(dimension: 276, child: Stack(
          alignment: Alignment.center,
          children: [
            if (animationsAllowed) ...[
              _PulseRing(delay: Duration.zero),
              const _PulseRing(delay: Duration(milliseconds: 1700)),
            ],
            AnimatedScale(
              scale: animate ? 1 : .96,
              duration: animationsAllowed
                  ? const Duration(milliseconds: 450)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              child: Container(
                width: 250,
                height: 250,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [AppColors.emerald, AppColors.forestGreen],
                  ),
                ),
                child: Center(
                  child: StarNumberBadge(
                    number: 0,
                    size: 138,
                    inverted: true,
                    child: Icon(icon, size: 64, color: AppColors.softGold),
                  ),
                ),
              ),
            ),
          ],
        ))),
      );
}

class _PulseRing extends StatefulWidget {
  const _PulseRing({required this.delay});
  final Duration delay;

  @override
  State<_PulseRing> createState() => _PulseRingState();
}

class _PulseRingState extends State<_PulseRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      _controller.repeat();
    } else {
      Future<void>.delayed(widget.delay, () {
        if (mounted) _controller.repeat();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        child: Container(
          width: 250,
          height: 250,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.goldAccent),
          ),
        ),
        builder: (context, child) {
          final progress = Curves.easeOut.transform(_controller.value);
          final scale = .96 + (.32 * progress);
          return Transform.scale(
            scale: scale,
          child: Opacity(
              opacity: (1 - progress) * .5,
            child: child,
          ),
          );
        },
      );
}

class _WelcomePageData {
  const _WelcomePageData({required this.icon, this.line, required this.title, this.points = const []});
  final IconData icon;
  final String? line;
  final String title;
  final List<(IconData, String)> points;
}
