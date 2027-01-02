import 'dart:async';

import 'package:flutter/material.dart';
import 'package:muath_alsuraihi/widgets/quiet_loading.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_strings.dart';
import 'core/services/prayer_notifications_service.dart';
import 'core/services/carplay_bridge.dart';
import 'core/theme/app_theme.dart';
import 'features/calendar/presentation/calendar_screen.dart';
import 'features/ramadan/presentation/mishkat_screen.dart';
import 'features/siraj/presentation/departed_screen.dart';
import 'features/siraj/presentation/tree_screen.dart';
import 'features/siraj/presentation/unseen_screen.dart';
import 'features/prayer_times/presentation/prayer_times_screen.dart';
import 'features/azkar/azkar_screen.dart';
import 'features/more/presentation/update_notice.dart';
import 'features/navigation/presentation/root_navigation_screen.dart';
import 'features/welcome/presentation/welcome_screen.dart';
import 'features/welcome/presentation/opening_splash.dart';
import 'features/tasmee/voice_share.dart';
import 'widgets/text_size_choice.dart';
import 'providers/recitations_provider.dart';
import 'providers/player_provider.dart';
import 'providers/favorites_provider.dart';
import 'providers/downloads_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/prayer_times_provider.dart';

/// Owns the single audio engine and its catalog, including without a phone view.
class AppRuntime {
  final catalog = RecitationsProvider();
  final player = PlayerProvider();
  final favorites = FavoritesProvider();
  final downloads = DownloadsProvider();
  late final carPlay = CarPlayController(
    catalog: catalog, downloads: downloads, favorites: favorites, player: player,
  );

  void start() {
    carPlay.start();
    unawaited(catalog.loadSurahs());
    unawaited(player.initialize());
    unawaited(favorites.load());
    unawaited(downloads.load());
    // What could not be deleted when sharing was stopped, as without internet.
    unawaited(VoiceShare.deleteSent());
  }
}

class MuathAlsuraihiApp extends StatefulWidget {
  const MuathAlsuraihiApp({super.key, required this.runtime});
  final AppRuntime runtime;

  @override
  State<MuathAlsuraihiApp> createState() => _MuathAlsuraihiAppState();
}

class _MuathAlsuraihiAppState extends State<MuathAlsuraihiApp>
    with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _prayerNotifications = prayerNotificationsService;
  StreamSubscription<PrayerNotificationAction>? _notificationSubscription;
  PrayerNotificationAction? _pendingPrayerNotification;
  bool _isOpeningPrayerNotification = false;
  bool _skipOpeningSplash = false;
  Route<void>? _prayerTimesRoute, _readingRoute;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _notificationSubscription = PrayerNotificationEvents.actions.listen(
      _queuePrayerNotification,
    );
    // Keep notification taps available even before the prayer screen is built.
    unawaited(_prayerNotifications.initialize());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_refreshPrayersOnOpen());
      unawaited(_askMissedPermissions());
    });
    final launchAction = PrayerNotificationEvents.takePendingAction();
    if (launchAction != null) _queuePrayerNotification(launchAction);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshPrayersOnOpen());
      if (_pendingPrayerNotification != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_openPendingPrayerNotification());
        });
        WidgetsBinding.instance.ensureVisualUpdate();
      }
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      unawaited(widget.runtime.player.savePosition());
    }
  }

  /// The questions of the first opening, if they were never reached, and then
  /// the word of a new version.
  Future<void> _askMissedPermissions() async {
    final context = _navigatorKey.currentContext;
    if (!mounted || context == null) return;
    final settings = context.read<SettingsProvider>();
    final prayers = context.read<PrayerTimesProvider>();
    while (mounted && !(settings.isLoaded && prayers.isLoaded)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    // The welcome pages lead to the questions themselves, and a tapped
    // notification leads somewhere else.
    if (!mounted || !settings.hasSeenWelcome || _skipOpeningSplash) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    await askMissedPermissions(navigator, prayers);
    // Home is seen first.
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted && navigator.mounted) await tellOfUpdate(navigator, free: homeIsInView);
  }

  Future<void> _refreshPrayersOnOpen() async {
    final context = _navigatorKey.currentContext;
    if (!mounted || context == null) return;
    final prayers = context.read<PrayerTimesProvider>();
    while (mounted && !prayers.isLoaded) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (!mounted || prayers.isRefreshing) return;
    await prayers.refreshAuthorizedLocation();
    if (!mounted || prayers.isRefreshing) return;
    await prayers.refreshPrayerTimes();
  }

  void _queuePrayerNotification(PrayerNotificationAction action) {
    if (!mounted) return;

    if (!_skipOpeningSplash) {
      setState(() => _skipOpeningSplash = true);
    }

    _pendingPrayerNotification = action;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_openPendingPrayerNotification());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _openPendingPrayerNotification() async {
    if (_isOpeningPrayerNotification || !mounted) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    _isOpeningPrayerNotification = true;
    try {
      // A notification can cold-launch the app before its navigator and player
      // provider exist. Retry for the first few frames instead of dropping the
      // tap; this makes "open notification → play full adhan" reliable.
      for (var attempt = 0; attempt < 12; attempt++) {
        final action = _pendingPrayerNotification;
        final navigator = _navigatorKey.currentState;
        final context = navigator?.context;
        if (!mounted || action == null) return;
        final lifecycle = WidgetsBinding.instance.lifecycleState;
        if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
        if (navigator != null && context != null) {
          _pendingPrayerNotification = null;
          await _handlePrayerNotification(action, navigator, context);
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    } finally {
      _isOpeningPrayerNotification = false;
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (_pendingPrayerNotification != null && mounted &&
          (lifecycle == null || lifecycle == AppLifecycleState.resumed)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_openPendingPrayerNotification());
        });
        WidgetsBinding.instance.ensureVisualUpdate();
      }
    }
  }

  Future<void> _handlePrayerNotification(
    PrayerNotificationAction action,
    NavigatorState navigator,
    BuildContext context,
  ) async {
    if (action == PrayerNotificationAction.openKahf) {
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => const RootNavigationScreen(initialMushafPage: 293))).then<void>((_) {}));
      return;
    }
    if (action == PrayerNotificationAction.openMorningAzkar || action == PrayerNotificationAction.openEveningAzkar || action == PrayerNotificationAction.openSleepAzkar) {
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => AzkarScreen(initialCategory: action == PrayerNotificationAction.openMorningAzkar ? 'الصباح' : action == PrayerNotificationAction.openSleepAzkar ? 'النوم' : 'المساء'))).then<void>((_) {}));
      return;
    }
    if (action == PrayerNotificationAction.openPrayerTimes) {
      // Repeated widget taps must not stack the same page.
      if (_prayerTimesRoute?.isActive == true) return;
      final route = MaterialPageRoute<void>(builder: (_) => const PrayerTimesScreen());
      _prayerTimesRoute = route;
      unawaited(navigator.push(route).then<void>((_) {}));
      return;
    }
    if (action == PrayerNotificationAction.openCalendar) {
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => const CalendarScreen())).then<void>((_) {}));
      return;
    }
    if (action == PrayerNotificationAction.askOfSiraj) {
      sirajAskRequest.value = PrayerNotificationEvents.sirajQuestion;
      return;
    }
    final siraj = switch (action) {
      PrayerNotificationAction.openKinTree => const TreeScreen(),
      PrayerNotificationAction.openUnseen => const UnseenScreen(),
      PrayerNotificationAction.openDeparted => const DepartedScreen(),
      _ => null,
    };
    if (siraj != null) {
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => siraj)).then<void>((_) {}));
      return;
    }
    if (action == PrayerNotificationAction.openMishkat) {
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => const MishkatScreen())).then<void>((_) {}));
      return;
    }
    if (action == PrayerNotificationAction.openReading) {
      if (_readingRoute?.isActive == true) return;
      final route = MaterialPageRoute<void>(builder: (_) => const RootNavigationScreen(resumeReading: true));
      _readingRoute = route;
      unawaited(navigator.push(route).then<void>((_) {}));
      return;
    }
    if (action == PrayerNotificationAction.openKhatma) {
      khatmaOpenRequest.value = true;
      return;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notificationSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(
            value: widget.runtime.catalog),
        ChangeNotifierProvider.value(value: widget.runtime.player),
        ChangeNotifierProvider.value(value: widget.runtime.favorites),
        ChangeNotifierProvider.value(value: widget.runtime.downloads),
        ChangeNotifierProvider(create: (_) => SettingsProvider()..load()),
        ChangeNotifierProvider(
          create: (_) => PrayerTimesProvider(
            notificationsService: _prayerNotifications,
          )..load(),
        ),
      ],
      child: Consumer<SettingsProvider>(
        builder: (context, settings, _) => MaterialApp(
          navigatorKey: _navigatorKey,
          title: AppStrings.appName,
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: settings.themeMode,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: OpeningSplash(
              first: settings.isLoaded ? !settings.hasSeenWelcome : null,
              skip: _skipOpeningSplash,
              child: AppTextSize(
                size: settings.textSize,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
          home: !settings.isLoaded
              ? const Scaffold(body: QuietLoading())
              : settings.hasSeenWelcome
                  ? const RootNavigationScreen()
                  : const WelcomeScreen(),
        ),
      ),
    );
  }
}
