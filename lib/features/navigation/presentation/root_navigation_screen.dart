import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

import '../../../core/constants/app_colors.dart';
import '../../home/presentation/home_screen.dart';
import '../../mushaf/presentation/professional_mushaf_screen.dart';
import '../../mushaf/presentation/mushaf_hub_screen.dart';
import '../../mushaf/data/mushaf_full_catalog.dart';
import '../../khatma/presentation/khatma_screen.dart';
import '../../khatma/data/khatma_store.dart';
import '../../library/presentation/library_screens.dart';
import '../../more/presentation/more_screen.dart';
import '../../surahs/presentation/recitations_screen.dart';
import '../../../providers/player_provider.dart';
import '../../../providers/recitations_provider.dart';
import '../../../widgets/mini_player.dart';

class RootNavigationScreen extends StatefulWidget {
  const RootNavigationScreen({super.key});
  @override
  State<RootNavigationScreen> createState() => _RootNavigationScreenState();
}

class _RootNavigationScreenState extends State<RootNavigationScreen> {
  int _index = 0;
  bool _focusSurahsSearch = false;
  bool _readingKhatma = false;
  bool _readerOpen = false;
  bool _openingReader = false;
  int _readerReturnIndex = 0;

  Future<void> _openReading({int? page, bool khatma = false}) async {
    if (_openingReader || _readerOpen) return;
    _openingReader = true;
    try {
      if (page != null) {
        if (fullMushafCatalog.page(page) == null) return;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('mushaf_reading_position', jsonEncode({'page': page}));
        await prefs.setInt('qcf4_last_page', page);
      }
      if (!mounted) return;
      setState(() {
        _readerReturnIndex = _index;
        _index = 2;
        _readingKhatma = khatma;
        _readerOpen = true;
      });
    } finally { _openingReader = false; }
  }

  void _closeReader() => setState(() {
    _index = _readerReturnIndex;
    _readerOpen = false;
    _readingKhatma = false;
  });

  void _openSurahs({bool focusSearch = false}) {
    setState(() {
      _index = 1;
      _focusSurahsSearch = focusSearch;
    });
  }

  Future<void> _openKhatma() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (sheetContext) =>
      KhatmaScreen(onOpenPage: (page) async {
        if (page < 1 || page > fullMushafCatalog.pages.length) {
          ScaffoldMessenger.of(sheetContext).showSnackBar(const SnackBar(
            content: Text('هذه الصفحة غير متاحة في النسخة التجريبية بعد.')));
          return;
        }
        if (!sheetContext.mounted || !mounted) return;
        Navigator.of(sheetContext).pop();
        await _openReading(page: page, khatma: true);
      })));
    if (mounted) setState(() {});
  }

  Future<String> _confirmKhatmaPage(int page) async {
    final store = await KhatmaStore.load();
    try {
      if (!store.isActive) return 'لا توجد ختمة نشطة.';
      final before = store.pagesRead;
      await store.markPageRead(page);
      if (store.pagesRead == before) return 'هذه الصفحة مسجلة مسبقًا.';
      if (!store.isActive) return 'أتممت ختمتك، تقبّل الله منك.';
      if (store.todayTarget > 0 && store.todayRead == store.todayTarget) {
        return 'أتممت ورد اليوم، تقبّل الله منك';
      }
      return 'تم تسجيل الصفحة $page في ختمتك.';
    } finally { store.dispose(); }
  }

  @override
  Widget build(BuildContext context) {
    final recitations = context.watch<RecitationsProvider>();
    final player = context.watch<PlayerProvider>();
    final showMiniPlayer =
        player.currentSurah != null && player.hasPlaybackInSession;
    context.read<PlayerProvider>().setPlaylist(recitations.surahs);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
      body: Column(
        children: [
          Expanded(
            child: IndexedStack(
              index: _index,
              children: [
                HomeScreen(onOpenSurahs: _openSurahs,
                  onOpenMushaf: () => setState(() { _index = 2; _readingKhatma = false; }),
                  onResumeReading: () => _openReading(),
                  onOpenKahf: () => _openReading(page: 293),
                  onOpenKhatma: _openKhatma),
                RecitationsScreen(focusSearch: _focusSurahsSearch),
                if (_readerOpen)
                  ProfessionalMushafScreen(
                    catalog: fullMushafCatalog,
                    onConfirmRead: _readingKhatma ? _confirmKhatmaPage : null,
                    onExit: _closeReader,
                    onListen: (number) async {
                      final matches = recitations.surahs.where((item) => item.number == number && item.available);
                      if (matches.isEmpty) return 'تلاوة هذه السورة غير متوفرة حاليًا.';
                      try {
                        await player.prepareSurah(matches.first, autoplay: true);
                        return player.error;
                      } catch (_) {
                        return 'تعذر تشغيل التلاوة. حاول مرة أخرى.';
                      }
                    },
                  )
                else
                  MushafHubScreen(
                    onResume: () => _openReading(),
                    onOpenPage: (page) => _openReading(page: page),
                    onOpenKhatma: _openKhatma,
                  ),
                const FavoritesScreen(),
                const MoreScreen(),
              ],
            ),
          ),
          if (showMiniPlayer && !_readerOpen)
            const Padding(
              padding: EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
              child: MiniPlayer(),
            ),
        ],
      ),
      bottomNavigationBar: _readerOpen ? null : DecoratedBox(
        decoration: BoxDecoration(
          border:
              Border(top: BorderSide(color: Theme.of(context).dividerColor)),
        ),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (value) => setState(() {
            _index = value;
            _readingKhatma = false;
            _focusSurahsSearch = false;
          }),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: _SelectedNavIcon(Icons.home_outlined),
                label: 'الرئيسية'),
            NavigationDestination(
                icon: Icon(Icons.menu_book_outlined),
                selectedIcon: _SelectedNavIcon(Icons.menu_book_outlined),
                label: 'التلاوات'),
            NavigationDestination(
                icon: Icon(Icons.auto_stories_outlined),
                selectedIcon: _SelectedNavIcon(Icons.auto_stories_outlined),
                label: 'المصحف'),
            NavigationDestination(
                icon: Icon(Icons.favorite_border_rounded),
                selectedIcon: _SelectedNavIcon(Icons.favorite_border_rounded),
                label: 'المفضلة'),
            NavigationDestination(
                icon: Icon(Icons.more_horiz_rounded),
                selectedIcon: _SelectedNavIcon(Icons.more_horiz_rounded),
                label: 'المزيد'),
          ],
        ),
      ),
    ));
  }
}

class _SelectedNavIcon extends StatelessWidget {
  const _SelectedNavIcon(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        width: 54,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.goldAccent.withValues(alpha: .22),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Icon(icon),
      );
}
