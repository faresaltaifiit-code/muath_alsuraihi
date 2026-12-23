import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_colors.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/prayer_times_provider.dart';
import '../../../core/services/prayer_notifications_service.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../../widgets/text_size_choice.dart';
import '../../more/presentation/notification_settings_screen.dart';
import '../../navigation/presentation/root_navigation_screen.dart';
import '../../prayer_times/presentation/prayer_adhan_settings.dart';
import '../../prayer_times/presentation/exact_adhan.dart';
import '../../prayer_times/presentation/prayer_settings_screen.dart';
import '../../tasmee/voice_share.dart';
import 'welcome_widgets_preview.dart';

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
    } catch (_) { if (mounted) showAppMessage(context, 'تعذر طلب إذن الموقع'); }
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
        await askForExactAdhan(context);
      } else {
        await showPrayerNotificationPermissionHelp(context, context.read<PrayerTimesProvider>());
      }
    } catch (_) {
      if (mounted) showAppMessage(context, 'تعذر طلب إذن الإشعارات');
    } finally {
      if (mounted) setState(() => _choosingNotifications = false);
    }
  }
  static final _pages = <_WelcomePageData>[
    _WelcomePageData(icon: Icons.headphones_rounded, line: 'بسم الله الرحمن الرحيم', title: 'التلاوات والاستماع', points: [
      (Icons.graphic_eq_rounded, 'تلاوات القارئ معاذ السريحي'),
      (Icons.download_rounded, 'تنزيل للاستماع دون إنترنت'),
      (Icons.bedtime_rounded, 'مؤقت نوم وتحكم في سرعة القراءة'),
      (Icons.verified_rounded, 'مجاني بلا إعلانات أو اشتراكات'),
    ]),
    _WelcomePageData(icon: Icons.menu_book_rounded, title: 'المصحف والختمة', points: [
      (Icons.search_rounded, 'ابحث عن أي آية وانتقل إليها'),
      (Icons.play_arrow_rounded, 'اسمع من أي آية في الصفحة'),
      (Icons.palette_rounded, 'تلوين التجويد مع دليل للألوان'),
      (Icons.bookmarks_rounded, 'أربعة فواصل ملونة، وقلم للتظليل'),
      (Icons.event_available_rounded, 'خطة ختمة وورد يومي مع تذكير'),
    ]),
    _WelcomePageData(icon: Icons.mic_rounded, title: 'الحفظ والتسميع', points: [
      (Icons.record_voice_over_rounded, 'يتابعك كلمة بكلمة، ويلقّنك إذا توقفت'),
      (Icons.touch_app_rounded, 'ابدأ التسميع من أي مكان في الصفحة'),
      (Icons.replay_rounded, 'بعد الخطأ: أكمل من عنده أو أعد من البداية'),
      (Icons.repeat_rounded, '«كرّر للحفظ» و«اختبرني» يثبّتان حفظك'),
      (Icons.lock_rounded, VoiceShare.available ? 'لا يُرسل صوتك إلا بموافقتك' : 'صوتك يبقى على جهازك'),
    ]),
    _WelcomePageData(icon: Icons.favorite_rounded, title: 'زادك اليومي', points: [
      (Icons.wb_twilight, 'أذكار الصباح والمساء والنوم وبعد الصلاة'),
      (Icons.healing_rounded, 'الرقية الشرعية من القرآن والسنة'),
      (Icons.headphones_rounded, 'الأذكار والرقية بصوت د. راشد الحليبة'),
      (Icons.spa_rounded, 'آيات السكينة بصوت أحمد النفيس'),
      (Icons.touch_app_rounded, 'أدعية مختارة، وعداد يتابع تقدمك'),
    ]),
    _WelcomePageData(icon: Icons.explore_rounded, title: 'الصلاة والقبلة', points: [
      (Icons.schedule_rounded, 'مواقيت أم القرى حسب مدينتك، دون إنترنت'),
      (Icons.volume_up_rounded, 'الأذان بصوت معاذ السريحي أو أحمد النفيس'),
      (Icons.wb_sunny_rounded, 'الشروق والضحى وقيام الليل'),
      (Icons.calendar_month_rounded, 'التاريخ الهجري يتحدث تلقائيًا'),
      (Icons.explore_rounded, 'اتجاه القبلة'),
    ]),
    _WelcomePageData(title: 'أضف مُعين إلى شاشة جوالك', points: [
      (Icons.schedule_rounded, 'الصلاة القادمة والوقت الباقي عليها'),
      (Icons.event_available_rounded, 'ورد الختمة وما قرأته اليوم'),
    ]),
    _WelcomePageData(icon: Icons.tune_rounded, title: 'خصّص تجربتك'),
    _WelcomePageData(title: 'اختر حجم الخط'),
  ];
  static final _choicesPage = _pages.length - 2;

  Future<void> _finish() async {
    if (_finishing || _choosingNotifications) return;
    setState(() => _finishing = true);
    final settings = context.read<SettingsProvider>();
    final prayers = context.read<PrayerTimesProvider>();
    unawaited(_applyChoices(prayers));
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

  /// The choices of the person, all on one page.
  Widget _choices(BuildContext context, bool animate, bool animationsAllowed) {
    final prayers = context.watch<PrayerTimesProvider>();
    final notifications = _prayers ?? prayers.alertsEnabled;
    return _OnePage(
      words: 545,
      hero: (size) => size < 70 ? const SizedBox.shrink() : _WelcomeHero(
        icon: _pages[_choicesPage].icon!,
        size: size,
        animate: animate,
        animationsAllowed: animationsAllowed,
      ),
      children: [
        Text(_pages[_choicesPage].title, textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.displaySmall?.copyWith(fontSize: 32)),
        Text('يمكنك تغيير اختياراتك لاحقًا', style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 10),
        AppListCard(children: [
          AppListRow(
            icon: Icons.location_on_rounded,
            title: 'الموقع',
            subtitle: prayers.hasLocation ? prayers.locationLabel : 'لمواقيت الصلاة واتجاه القبلة',
            oneLine: true,
            // A city that is already known is kept; it changes in the settings.
            trailing: prayers.hasLocation
                ? const Icon(Icons.check_circle_rounded, color: AppColors.emerald)
                : Switch(key: const ValueKey('welcome-location'), value: _location, onChanged: _chooseLocation),
          ),
          AppListRow(
            icon: Icons.notifications_active_outlined,
            color: AppColors.goldAccent,
            title: 'إشعارات الصلاة والأذكار',
            subtitle: 'الأذان والأذكار وسورة الكهف',
            oneLine: true,
            trailing: Switch(
              key: const ValueKey('welcome-notifications'),
              value: notifications,
              onChanged: _choosingNotifications ? null : _chooseNotification,
            ),
          ),
          AdhanVoiceTile(enabled: notifications),
          AppListRow(
            icon: Icons.schedule_rounded,
            title: 'تذكير قبل الأذان',
            subtitle: 'لكل الصلوات، بالدقائق',
            oneLine: true,
            enabled: notifications,
            footer: IgnorePointer(
              ignoring: !notifications,
              child: AppTabs<int>(
                tabs: const {0: 'بدون', 5: '5', 10: '10', 15: '15'},
                selected: prayers.preAdhanReminderMinutes,
                onSelected: prayers.setPreAdhanReminderMinutes,
              ),
            ),
          ),
          QiyamVerseRow(prayers, enabled: notifications),
        ]),
      ],
    );
  }

  /// The last page: the size of the words, seen on a dhikr as it is chosen.
  Widget _textSize(BuildContext context, bool animate, bool animationsAllowed) {
    final text = Theme.of(context).textTheme;
    return _OnePage(
      words: 390,
      hero: (size) => _WelcomeHero(
        size: size < 90 ? 90 : size,
        animate: animate,
        animationsAllowed: animationsAllowed,
      ),
      children: [
        const SizedBox(height: 12),
        Text(_pages.last.title, textAlign: TextAlign.center, style: text.displaySmall?.copyWith(fontSize: 32)),
        const SizedBox(height: 6),
        Text('يمكنك تغييره لاحقًا من «المزيد»', textAlign: TextAlign.center, style: text.bodyMedium),
        const SizedBox(height: 14),
        SizedBox(width: double.infinity, child: Card(child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(children: [
            Text('سُبْحَانَ اللَّهِ وَبِحَمْدِهِ', textAlign: TextAlign.center,
                style: text.titleLarge?.copyWith(height: 1.75, fontWeight: FontWeight.w400)),
            Text('هكذا يظهر النص في التطبيق', textAlign: TextAlign.center, style: text.bodyLarge),
          ]),
        ))),
        const SizedBox(height: 14),
        const TextSizeChoice(),
      ],
    );
  }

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
              const SizedBox(height: 16),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _pages.length,
                  onPageChanged: (value) => setState(() => _page = value),
                  itemBuilder: (context, index) {
                    final animate = !reduceMotion && index == _page;
                    if (index == _choicesPage) return _choices(context, animate, !reduceMotion);
                    return index == _pages.length - 1
                        ? _textSize(context, animate, !reduceMotion)
                        : _WelcomePage(data: _pages[index], animate: animate, animationsAllowed: !reduceMotion);
                  },
                ),
              ),
              const SizedBox(height: 12),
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

/// A page that is seen at once. The picture above takes the height that the
/// words leave, and a very small phone shrinks the page a little. It scrolls
/// only with enlarged text, or on a phone that is held sideways.
class _OnePage extends StatelessWidget {
  const _OnePage({required this.words, required this.hero, required this.children, this.largest = 190});

  static const _rings = 14.0;

  /// The usual height of what is under the picture.
  final double words;
  final double largest;
  final Widget Function(double size) hero;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final page = Column(children: [
          // The rings around the circle open into this space.
          const SizedBox(height: _rings),
          hero((box.maxHeight - words - _rings).clamp(0, largest)),
          ...children,
        ]);
        return MediaQuery.textScalerOf(context).scale(16) > 19 || box.maxHeight < words * .8
            ? SingleChildScrollView(child: page)
            : FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: SizedBox(width: box.maxWidth, child: page),
              );
      });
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
  Widget build(BuildContext context) {
    final icon = data.icon;
    final points = [
      ...data.points,
      if (icon == null)
        Theme.of(context).platform == TargetPlatform.iOS
            ? (Icons.menu_book_rounded, 'آيات وأدعية متجددة')
            : (Icons.phonelink_lock_rounded, 'تراها دون أن تفتح التطبيق'),
    ];
    return _OnePage(
      // The circle keeps its place from page to page.
      words: icon == null ? 270 : 390,
      largest: icon == null ? 320 : 190,
      hero: (size) => icon == null
          ? SizedBox(height: size < 200 ? 200 : size, child: const FittedBox(fit: BoxFit.scaleDown, child: WelcomeWidgetsPreview()))
          : _WelcomeHero(
              icon: icon,
              size: size < 110 ? 110 : size,
              animate: animate,
              animationsAllowed: animationsAllowed,
            ),
      children: [
        const SizedBox(height: 12),
        if (data.line != null)
          Text(data.line!, style: const TextStyle(color: AppColors.goldAccent, fontSize: AppText.card, fontFamily: 'Amiri')),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(data.title, style: Theme.of(context).textTheme.displaySmall?.copyWith(fontSize: icon == null ? 30 : null)),
        ),
        const SizedBox(height: 10),
        for (final (icon, text) in points) Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            TintedIconTile(icon: icon, color: AppColors.goldAccent, size: 42),
            const SizedBox(width: 14),
            Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: AppText.row, height: 1.4))),
          ]),
        ),
      ],
    );
  }
}

class _WelcomeHero extends StatelessWidget {
  const _WelcomeHero({
    this.icon,
    required this.size,
    required this.animate,
    required this.animationsAllowed,
  });

  /// The page of the size of the words has its letters instead.
  final IconData? icon;
  final double size;
  final bool animate;
  final bool animationsAllowed;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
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
                    child: icon == null
                        ? const TextSizeSign(color: AppColors.softGold, size: 56)
                        : Icon(icon, size: 64, color: AppColors.softGold),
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
  const _WelcomePageData({this.icon, this.line, required this.title, this.points = const []});
  /// The page of the widgets has a picture of them instead.
  final IconData? icon;
  final String? line;
  final String title;
  final List<(IconData, String)> points;
}
