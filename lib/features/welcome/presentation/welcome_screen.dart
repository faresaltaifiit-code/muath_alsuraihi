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
import '../../../widgets/app_signs.dart';
import '../../../widgets/text_size_choice.dart';
import '../../more/presentation/notification_settings_screen.dart';
import '../../navigation/presentation/root_navigation_screen.dart';
import '../../prayer_times/presentation/prayer_adhan_settings.dart';
import '../../prayer_times/presentation/exact_adhan.dart';
import '../../prayer_times/presentation/prayer_settings_screen.dart';
import '../../prayer_times/presentation/prayer_sky.dart';
import '../../tasmee/voice_share.dart';
import 'first_permissions.dart';
import 'welcome_widgets_preview.dart';

/// For whoever is past the welcome pages, when the app opens.
Future<void> askMissedPermissions(NavigatorState navigator, PrayerTimesProvider prayers) =>
    askMissedFirstPermissions(navigator, prayers, onNotifications: askForExactAdhan);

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
  /// Asked already on the page of the choices, whatever the answer was.
  bool _locationAsked = false, _notificationsAsked = false;
  Future<void> _chooseLocation(bool enabled) async {
    _locationAsked = true;
    if (!enabled) { setState(() => _location = false); return; }
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (mounted) setState(() => _location = permission == LocationPermission.always || permission == LocationPermission.whileInUse);
    } catch (_) { if (mounted) showAppMessage(context, 'تعذر طلب إذن الموقع'); }
  }
  Future<void> _chooseNotification(bool enabled) async {
    if (_choosingNotifications) return;
    _notificationsAsked = true;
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
    _WelcomePageData(icon: AppSign.quran, line: 'بسم الله الرحمن الرحيم', title: 'القرآن الكريم', sky: PrayerSky.fajr, points: [
      (AppSign.quran, 'مصحف مجمع الملك فهد بألوان التجويد'),
      (AppSign.listen, 'تلاوات القارئ معاذ السريحي، مع التنزيل'),
      (AppSign.chat, 'تفسير كل آية، ومعاني الكلمات بلمسة'),
      (AppSign.marker, 'بحث في الآيات، وفواصل وقلم للتظليل'),
      (AppSign.heart, 'مجاني بلا إعلانات أو اشتراكات'),
    ]),
    _WelcomePageData(icon: AppSign.recite, title: 'الحفظ والتسميع', sky: PrayerSky.morning, points: [
      (AppSign.recite, 'يتابعك كلمة بكلمة، ويلقّنك إذا توقفت'),
      (AppSign.quran, 'سمّع على صفحة المصحف نفسها'),
      (AppSign.marker, 'ابدأ من أي آية، وينتقل معك بين السور'),
      (AppSign.daily, '«كرّر للحفظ» و«اختبرني» يثبّتان حفظك'),
      (AppSign.privacy, VoiceShare.available ? 'لا يُرسل صوتك إلا بموافقتك' : 'صوتك يبقى على جهازك'),
    ]),
    _WelcomePageData(icon: AppSign.mosque, title: 'صلاتك وزادك اليومي', sky: PrayerSky.asr, points: [
      (AppSign.mosque, 'مواقيت الصلاة لمدينتك، والأذان والقبلة'),
      (AppSign.bell, 'تنبيه لكل صلاة في الأيام التي تختارها'),
      (AppSign.dusk, 'الأذكار والرقية بصوت د. راشد الحليبة'),
      (AppSign.clock, 'التقويم الهجري، ومناسباتك مع تذكير'),
      (AppSign.khatma, 'خطة ختمة، وسورة الملك قبل النوم'),
    ]),
    _WelcomePageData(title: 'أضف مُعين إلى شاشة جوالك', sky: PrayerSky.maghrib, words: 560, points: [
      (AppSign.clock, 'الصلاة القادمة والوقت الباقي عليها'),
      (AppSign.khatma, 'ورد الختمة وما قرأته اليوم'),
    ]),
    _WelcomePageData(icon: AppSign.bell, title: 'خصّص تجربتك', sky: PrayerSky.maghrib, words: 543),
    _WelcomePageData(title: 'اختر حجم الخط', sky: PrayerSky.isha, words: 330),
  ];
  static final _choicesPage = _pages.length - 2;

  Future<void> _finish() async {
    if (_finishing || _choosingNotifications) return;
    setState(() => _finishing = true);
    final settings = context.read<SettingsProvider>();
    final prayers = context.read<PrayerTimesProvider>();
    // Taken before saving: the app shows Home in place of this page at once,
    // while the phone still saves, and the questions must come all the same.
    final navigator = Navigator.of(context);
    final choices = _applyChoices(prayers);
    await settings.completeWelcome();
    if (mounted) {
      unawaited(navigator.pushReplacement(MaterialPageRoute<void>(builder: (_) => const RootNavigationScreen())));
    }
    await askFirstPermissions(
      navigator,
      prayers,
      after: choices,
      location: !_locationAsked,
      notifications: !_notificationsAsked,
      onNotifications: askForExactAdhan,
    );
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
  Widget _choices(BuildContext context) {
    final prayers = context.watch<PrayerTimesProvider>();
    final notifications = _prayers ?? prayers.alertsEnabled;
    return _OnePage(
      words: _pages[_choicesPage].words,
      children: [
        // Room for the shadda over the title.
        const SizedBox(height: 8),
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
  Widget _textSize(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _OnePage(
      words: _pages.last.words,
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
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
      body: Column(children: [_SkyHead(_pages[_page]), Expanded(child: SafeArea(
        top: false, child: Padding(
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
                    if (index == _choicesPage) return _choices(context);
                    return index == _pages.length - 1
                        ? _textSize(context)
                        : _WelcomePage(_pages[index]);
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
                    color: index == _page ? AppColors.goldAccent : AppColors.trackOf(context),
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
      )),
      ]),
      ),
    );
  }
}

/// A page that is seen at once. The picture above takes the height that the
/// words leave, and a very small phone shrinks the page a little. It scrolls
/// only with enlarged text, or on a phone that is held sideways.
class _OnePage extends StatelessWidget {
  const _OnePage({required this.words, required this.children, this.hero, this.largest = 0});

  /// The usual height of what is under the picture.
  final double words;
  final double largest;
  final Widget Function(double size)? hero;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final page = Column(children: [
          ?hero?.call((box.maxHeight - words).clamp(0, largest)),
          ...children,
        ]);
        return MediaQuery.textScalerOf(context).scale(16) > 19 || box.maxHeight < words * .7
            ? SingleChildScrollView(child: page)
            : FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: SizedBox(width: box.maxWidth, child: page),
              );
      });
}

class _WelcomePage extends StatelessWidget {
  const _WelcomePage(this.data);
  final _WelcomePageData data;

  @override
  Widget build(BuildContext context) {
    final icon = data.icon;
    final points = [
      ...data.points,
      if (icon == null)
        Theme.of(context).platform == TargetPlatform.iOS
            ? (AppSign.quran, 'آيات وأدعية متجددة')
            : (AppSign.privacy, 'تراها دون أن تفتح التطبيق'),
    ];
    return _OnePage(
      words: icon == null ? 270 : data.words,
      largest: 320,
      hero: icon != null ? null : (size) => SizedBox(height: size < 200 ? 200 : size,
          child: const FittedBox(fit: BoxFit.scaleDown, child: WelcomeWidgetsPreview())),
      children: [
        const SizedBox(height: 12),
        if (data.line != null)
          Text(data.line!, style: const TextStyle(color: AppColors.goldAccent, fontSize: AppText.card, fontFamily: AppFonts.title)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: icon == null
              ? const _WidgetsTitle()
              : Text(data.title, style: Theme.of(context).textTheme.displaySmall),
        ),
        const SizedBox(height: 10),
        for (final (index, (sign, text)) in points.indexed) Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            TintedIconTile(sign: sign, color: index.isEven ? AppColors.emerald : AppColors.goldAccent, size: 44),
            const SizedBox(width: 14),
            Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: AppText.row, height: 1.4))),
          ]),
        ),
      ],
    );
  }
}

/// The title with the name of the app in it, its damma low as everywhere.
class _WidgetsTitle extends StatelessWidget {
  const _WidgetsTitle();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.displaySmall?.copyWith(fontSize: 30);
    return Semantics(
      label: 'أضف مُعين إلى شاشة جوالك',
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text('أضف', style: style),
        const SizedBox(width: 8),
        AppNameText(name: 'مُعين', style: style),
        const SizedBox(width: 8),
        Text('إلى شاشة جوالك', style: style),
      ]),
    );
  }
}

class _WelcomePageData {
  const _WelcomePageData({this.icon, this.line, required this.title, this.points = const [], this.words = 370, required this.sky});
  /// The usual height of what is under the sky.
  final double words;
  /// The day goes on from page to page, from fajr to the night.
  final PrayerSky sky;
  /// The page of the widgets has a picture of them instead.
  final AppSign? icon;
  final String? line;
  final String title;
  final List<(AppSign, String)> points;
}

/// The sky of Home over every page, with the sign of the page. It takes the
/// height that the words leave.
class _SkyHead extends StatelessWidget {
  const _SkyHead(this.data);
  final _WelcomePageData data;

  /// The dots and the button at the foot.
  static const _foot = 120.0;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context), edge = MediaQuery.paddingOf(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final signed = data.words < 500;
    final larger = MediaQuery.textScalerOf(context).scale(16) / 16;
    final least = edge.top + SkyCurve.deep + (signed ? 82 : 6);
    final height = (size.height - edge.bottom - _foot - data.words * larger)
        .clamp(least, edge.top + SkyCurve.deep + (signed ? 200 : 84));
    return AnimatedContainer(
      duration: still ? Duration.zero : const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      height: height,
      child: Material(
        color: AppColors.forestGreen,
        shape: const SkyCurve(),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(builder: (context, box) => Stack(children: [
          Positioned.fill(child: PrayerSkyView(
            sky: data.sky,
            ground: box.maxHeight - SkyCurve.deep,
            day: data.sky == PrayerSky.morning ? .3 : null,
          )),
          if (signed)
            Positioned(
              top: edge.top, bottom: SkyCurve.deep,
              // The other side is the mosque's.
              right: size.width * .10, width: size.width * .38,
              child: ExcludeSemantics(child: AnimatedSwitcher(
                duration: still ? Duration.zero : const Duration(milliseconds: 300),
                child: FittedBox(
                  key: ValueKey(data.title),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: StarNumberBadge(
                      number: 0, size: 128, inverted: true,
                      child: data.icon == null
                          ? const TextSizeSign(color: AppColors.softGold, size: 52)
                          : Theme(data: ThemeData.dark(),
                              child: AppSignView(data.icon!, color: AppColors.goldAccent, size: 74)),
                    ),
                  ),
                ),
              )),
            ),
        ])),
      ),
    );
  }
}
