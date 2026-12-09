import 'dart:async';
import 'dart:convert';
import 'mushaf_remote_page.dart';
import '../data/mushaf_remote_store.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mushaf_vector_view/mushaf_vector_view.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/mushaf_appearance.dart';
import 'mushaf_appearance_picker.dart';
import '../data/mushaf_trial_index.dart';
import '../data/mushaf_catalog.dart';
import '../data/mushaf_content_bounds.dart';
import '../data/mushaf_safe_fit_bounds.dart';
import 'mushaf_trial_index_sheet.dart';
import 'mushaf_audio_controls.dart';
import '../../../core/constants/app_colors.dart';

typedef Qcf4PageBuilder = Widget Function(BuildContext context, int page);

class ProfessionalMushafScreen extends StatefulWidget {
  const ProfessionalMushafScreen({
    super.key,
    this.onExit,
    this.pageBuilder,
    this.preferencesLoader,
    this.onListen,
    this.catalog,
    this.onConfirmRead,
  });

  final MushafCatalog? catalog;
  final Future<String> Function(int page)? onConfirmRead;
  final VoidCallback? onExit;
  @visibleForTesting
  final Qcf4PageBuilder? pageBuilder;
  @visibleForTesting
  final Future<SharedPreferences> Function()? preferencesLoader;
  final Future<String?> Function(int surahNumber)? onListen;

  @override
  State<ProfessionalMushafScreen> createState() =>
      _ProfessionalMushafScreenState();
}

class _ProfessionalMushafScreenState extends State<ProfessionalMushafScreen> with WidgetsBindingObserver {
  final PageController _pages = PageController();
  final ScrollController _vertical = ScrollController();
  final Map<int, TransformationController> _transforms = {};
  final Map<int, VoidCallback> _listeners = {};
  final ValueNotifier<bool> _zoomed = ValueNotifier(false);
  final ValueNotifier<double> _zoomScale = ValueNotifier(1);
  double _preferredZoom = 1;
  double _landscapeZoom = 1;
  bool _fitText = false;
  bool _modeChanged = false;
  static const _modeKey = 'mushaf_reading_fit_text_v224';
  Rect? _fitBounds(int page) => _fitText ? mushafSafeFitBounds[page] : null;
  MushafCatalog get _catalog => widget.catalog ?? trialCatalog;
  int get _pageCount => _catalog.pages.length;
  bool get _fullEdition => _pageCount > 4;
  MushafPageEntry _entry(int page) => _catalog.page(page)!;
  int _page = 1;
  int? _bookmark;
  int? _bookmarkVerse;
  int? _bookmarkSurah;
  bool _confirmingRead = false;
  Timer? _saveTimer;
  SharedPreferences? _preferences;
  bool _restoringOffset = false;
  double? _landscapeOffsetPerWidth;
  double _pageWidth = 1;
  double _viewportHeight = 0;
  double _toolbarHeight = 0;
  final GlobalKey _toolbarKey = GlobalKey();
  bool _showControls = true;
  MushafAppearance _appearance = MushafAppearance.daytime;
  bool _appearanceChanged = false;
  Orientation? _orientation;
  Offset _doubleTap = Offset.zero;
  int _pageRevision = 0;

  double _pageHeight(int page) {
    final canvas = _fitBounds(page)?.size ?? mushafFullPageCanvas(page);
    return _pageWidth * _landscapeZoom * canvas.height / canvas.width;
  }

  double _contentFitZoom(int page) {
    if (_pageWidth <= 1 || _viewportHeight <= 0) return 1;
    return _geometry(page).contentFitZoom;
  }

  MushafPageGeometry _geometry(int page) => MushafPageGeometry(
      page, Size(_pageWidth, _viewportHeight), source: _fitBounds(page));

  void _keepLinesVisible(int page, {bool scaling = false, bool panning = false}) {
    if (_orientation != Orientation.portrait) return;
    final controller = _transform(page);
    final matrix = controller.value;
    final scale = matrix.getMaxScaleOnAxis();
    final position = matrix.getTranslation();
    if (scale <= 1.001) return;
    final geometry = _geometry(page);
    // One-finger panning may reveal the original page edges and header.
    final x = panning ? position.x : geometry.keepContentHorizontallyVisible(scale, position.x);
    var y = geometry.constrainPageY(scale, position.y);
    if (scaling && geometry.renderedContent.height * scale <= _viewportHeight) {
      final range = geometry.contentFitZoom - 1;
      final progress = range <= 0 ? 0.0 : ((scale - 1) / range).clamp(0.0, 1.0);
      y = geometry.constrainPageY(scale, y + (geometry.centerContentY(scale) - y) * progress);
    }
    if ((x - position.x).abs() > 0.01 || (y - position.y).abs() > 0.01) {
      controller.value = matrix.clone()..setTranslationRaw(x, y, position.z);
    }
  }

  double _pageOffset(int page) {
    var offset = 0.0;
    for (var p = 1; p < page; p++) {
      offset += _pageHeight(p);
    }
    return offset;
  }

  TransformationController _transform(int page) =>
      _transforms.putIfAbsent(page, () {
        final controller = TransformationController();
        void listener() {
          if (page == _page) {
            final scale = controller.value.getMaxScaleOnAxis();
            _zoomed.value = scale > 1.01;
            _zoomScale.value = scale;
          }
        }
        _listeners[page] = listener;
        controller.addListener(listener);
        return controller;
      });

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _vertical.addListener(_trackVerticalPage);
    _restoreReading();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final orientation = MediaQuery.orientationOf(context);
    if (_orientation != null && _orientation != orientation) {
      for (final controller in _transforms.values) {
        controller.value = Matrix4.identity();
      }
      _landscapeZoom = _preferredZoom;
      _zoomed.value = false;
      final page = _page;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _jumpTo(page);
          _applyZoom(_preferredZoom);
        }
      });
    }
    _orientation = orientation;
  }

  Future<void> _restoreReading() async {
    final revision = _pageRevision;
    final preferences = await (widget.preferencesLoader?.call() ??
        SharedPreferences.getInstance());
    _preferences = preferences;
    Map<String, dynamic>? position;
    try {
      final raw = preferences.getString('mushaf_reading_position');
      if (raw != null) position = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) { position = null; }
    final saved = ((position?['page'] as num?)?.toInt() ?? preferences.getInt('qcf4_last_page') ?? 1).clamp(1, _pageCount);
    final savedOffset = (position?['landscapeOffsetPerWidth'] as num?)?.toDouble();
    _landscapeOffsetPerWidth = savedOffset;
    if (!_modeChanged) {
      _fitText = preferences.getBool(_modeKey) ?? false;
      // Do not inherit the old reader's accidental immersive zoom on upgrade.
      _preferredZoom = preferences.containsKey(_modeKey)
          ? (preferences.getDouble('mushaf_preferred_zoom') ?? 1).clamp(1.0, 3.0)
          : 1.0;
      _landscapeZoom = _preferredZoom;
    }
    if (!mounted) return;
    setState(() {
      if (_pageRevision == revision) _page = saved;
      final savedBookmark = preferences.getInt('qcf4_bookmark_page');
      _bookmark = savedBookmark != null && savedBookmark >= 1 &&
          savedBookmark <= _pageCount ? savedBookmark : null;
      _bookmarkVerse = preferences.getInt('qcf4_bookmark_verse');
      _bookmarkSurah = preferences.getInt('mushaf_bookmark_surah');
      if (!_appearanceChanged) {
        final savedAppearance = migrateMushafAppearanceName(preferences.getString(MushafAppearancePreferences.key));
        _appearance = MushafAppearance.values.firstWhere(
          (value) => value.name == savedAppearance,
          orElse: () => preferences.getBool('mushaf_emerald_preview') == true
              ? MushafAppearance.emerald : MushafAppearance.daytime,
        );
      }
    });
    if (MushafRemoteStore.pilotEnabled && widget.pageBuilder == null) {
      MushafRemoteStore.instance.prefetchAfter(_page);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pageRevision == revision) {
        if (_orientation == Orientation.landscape && savedOffset != null && savedOffset.isFinite && savedOffset >= 0 && _vertical.hasClients) {
          _restoringOffset = true;
          _vertical.jumpTo((savedOffset * _pageWidth).clamp(0, _vertical.position.maxScrollExtent));
          _restoringOffset = false;
        } else {
          _jumpTo(saved);
        }
        _applyZoom(_preferredZoom);
      }
    });
  }

  void _jumpTo(int page) {
    if (_orientation == Orientation.landscape && _vertical.hasClients) {
      _vertical.jumpTo(_pageOffset(page)
          .clamp(0, _vertical.position.maxScrollExtent));
    } else if (_pages.hasClients) {
      _pages.jumpToPage(page - 1);
    }
  }

  void _changePage(int page) {
    if (_page == page) return;
    _pageRevision++;
    if (_orientation != Orientation.landscape) {
      _transform(_page).value = Matrix4.identity();
      _transform(page).value = Matrix4.identity();
    }
    setState(() => _page = page);
    if (MushafRemoteStore.pilotEnabled && widget.pageBuilder == null) {
      MushafRemoteStore.instance.prefetchAfter(page);
    }
    if (_orientation != Orientation.landscape) {
      _zoomed.value = false;
      _applyZoom(_preferredZoom);
    }
    _scheduleSave();
  }

  void _trackVerticalPage() {
    if (_orientation != Orientation.landscape || !_vertical.hasClients || _restoringOffset) return;
    if (_pageWidth > 0) _landscapeOffsetPerWidth = _vertical.offset / _pageWidth;
    final middle = _vertical.offset + _viewportHeight / 2;
    var page = 1;
    while (page < _pageCount && middle >= _pageOffset(page + 1)) {
      page++;
    }
    _changePage(page);
    _scheduleSave();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 300), _saveReadingPosition);
  }

  void _saveReadingPosition() {
    final prefs = _preferences;
    if (prefs == null) return;
    final position = <String, Object>{'page': _page};
    if (_orientation == Orientation.landscape && _landscapeOffsetPerWidth != null) {
      position['landscapeOffsetPerWidth'] = _landscapeOffsetPerWidth!;
    }
    prefs.setString('mushaf_reading_position', jsonEncode(position));
    prefs.setInt('qcf4_last_page', _page);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _saveTimer?.cancel();
      _saveReadingPosition();
    }
  }

  Future<void> _saveBookmark([int? verse, int? surah]) async {
    final page = _page;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt('qcf4_bookmark_page', page);
    if (verse == null) {
      await preferences.remove('qcf4_bookmark_verse');
      await preferences.remove('mushaf_bookmark_surah');
    } else {
      await preferences.setInt('qcf4_bookmark_verse', verse);
      await preferences.setInt('mushaf_bookmark_surah', surah ?? _entry(page).ranges.first.surah);
    }
    if (mounted) {
      setState(() { _bookmark = page; _bookmarkVerse = verse; _bookmarkSurah = surah; });
      _bookmarkNotice('تم حفظ العلامة');
    }
  }

  String _bookmarkName(int page) {
    final ranges = _entry(page).ranges;
    for (final range in ranges) {
      if (range.surah == _bookmarkSurah) return range.name;
    }
    return ranges.first.name;
  }

  Future<void> _confirmRead() async {
    if (_confirmingRead || widget.onConfirmRead == null) return;
    final page = _page;
    setState(() => _confirmingRead = true);
    try {
      final message = await widget.onConfirmRead!(page);
      if (mounted) _bookmarkNotice(message);
    } catch (_) {
      if (mounted) _bookmarkNotice('تعذر حفظ تقدم الختمة، حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _confirmingRead = false);
    }
  }

  void _bookmarkNotice(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2), behavior: SnackBarBehavior.floating));
  }

  Future<void> _deleteBookmark() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('qcf4_bookmark_page');
    await prefs.remove('qcf4_bookmark_verse');
    await prefs.remove('mushaf_bookmark_surah');
    if (!mounted) return;
    setState(() { _bookmark = null; _bookmarkVerse = null; _bookmarkSurah = null; });
    _bookmarkNotice('تم حذف العلامة');
  }

  Future<void> _chooseBookmarkVerse() async {
    final current = _page;
    final ranges = _entry(current).ranges;
    final selection = await showModalBottomSheet<(int, int)>(context: context, showDragHandle: true,
      builder: (context) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('حفظ موضع القراءة · سورة ${ranges.first.name}', style: Theme.of(context).textTheme.titleLarge),
        Flexible(child: ListView(shrinkWrap: true, children: [
          for (final range in ranges) ...[
            if (ranges.length > 1) ListTile(title: Text('سورة ${range.name}')),
            for (var n = range.firstVerse; n <= range.lastVerse; n++)
              ListTile(title: Text('الآية $n'), onTap: () => Navigator.pop(context, (range.surah, n))),
          ],
        ])),
      ])));
    if (selection != null && mounted && _page == current) {
      await _saveBookmark(selection.$2, selection.$1);
    }
  }

  void _toggleZoom(int page) {
    final controller = _transform(page);
    if (controller.value.getMaxScaleOnAxis() > 1.01) {
      controller.value = Matrix4.identity();
    } else {
      _applyZoom(_fitText || _contentFitZoom(page) <= 1.001 ? 2.0 : _contentFitZoom(page), focus: _doubleTap);
    }
    _savePreferredZoom();
  }

  void _applyZoom(double scale, {Offset? focus}) {
    const maxZoom = 3.0;
    final bounded = scale.clamp(1.0, maxZoom);
    if (_orientation == Orientation.landscape) {
      if ((_landscapeZoom - bounded).abs() < 0.001) {
        _zoomScale.value = bounded;
        return;
      }
      final ratio = bounded / _landscapeZoom;
      final previous = _vertical.hasClients ? _vertical.offset : _pageOffset(_page);
      _restoringOffset = true;
      setState(() => _landscapeZoom = bounded);
      _zoomScale.value = bounded;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_vertical.hasClients) {
          _vertical.jumpTo((previous * ratio).clamp(0.0, _vertical.position.maxScrollExtent));
          _landscapeOffsetPerWidth = _vertical.offset / _pageWidth;
        }
        _restoringOffset = false;
        _scheduleSave();
      });
      return;
    }
    if (bounded == 1) {
      _zoomScale.value = 1;
      _zoomed.value = false;
      _transform(_page).value = Matrix4.identity();
      return;
    }
    final focusY = _orientation == Orientation.landscape && _vertical.hasClients
        ? (_vertical.offset - _pageOffset(_page) + _viewportHeight / 2)
            .clamp(0.0, _pageHeight(_page))
        : _viewportHeight / 2;
    final viewportPoint = focus ?? Offset(_pageWidth / 2, focusY);
    final scenePoint = _transform(_page).toScene(viewportPoint);
    final height = _orientation == Orientation.landscape ? _pageHeight(_page) : _viewportHeight;
    var x = (viewportPoint.dx - scenePoint.dx * bounded).clamp(_pageWidth * (1 - bounded), 0.0);
    if (_orientation != Orientation.landscape) x = _geometry(_page).keepContentHorizontallyVisible(bounded, x);
    var y = (viewportPoint.dy - scenePoint.dy * bounded).clamp(height * (1 - bounded), 0.0);
    if (_orientation != Orientation.landscape) {
      final geometry = _geometry(_page);
      y = geometry.constrainPageY(bounded, y);
      {
        final range = geometry.contentFitZoom - 1;
        final progress = range <= 0 ? 0.0 : ((bounded - 1) / range).clamp(0.0, 1.0);
        y = geometry.constrainPageY(bounded, y + (geometry.preferredContentY(bounded) - y) * progress);
      }
    }
    _transform(_page).value = Matrix4.identity()
      ..translateByDouble(x, y, 0, 1)
      ..scaleByDouble(bounded, bounded, 1, 1);
  }

  void _measureToolbar() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_showControls) return;
      final height = _toolbarKey.currentContext?.size?.height;
      if (height != null && (height - _toolbarHeight).abs() > 0.5) {
        setState(() => _toolbarHeight = height);
      }
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
  }

  Future<void> _savePreferredZoom() async {
    _preferredZoom = (_orientation == Orientation.landscape
        ? _landscapeZoom : _transform(_page).value.getMaxScaleOnAxis()).clamp(1.0, 3.0);
    final preferences = _preferences ?? await SharedPreferences.getInstance();
    await preferences.setBool(_modeKey, _fitText);
    await preferences.setDouble('mushaf_preferred_zoom', _preferredZoom);
  }

  void _adjustZoom(double delta) {
    final step = _orientation == Orientation.landscape || _fitText
        ? delta : delta * (_contentFitZoom(_page) - 1).clamp(0.25, 2.0);
    _applyZoom((_zoomScale.value + step).clamp(1, 3));
    _savePreferredZoom();
  }

  void _setFitText(bool value) {
    if (_fitText == value) return;
    final page = _page;
    _modeChanged = true;
    _restoringOffset = true;
    setState(() { _fitText = value; _landscapeZoom = 1; });
    for (final controller in _transforms.values) {
      controller.value = Matrix4.identity();
    }
    _zoomed.value = false;
    _zoomScale.value = 1;
    _preferredZoom = 1;
    unawaited(_savePreferredZoom());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_orientation == Orientation.landscape) _jumpTo(page);
      if (_vertical.hasClients && _orientation == Orientation.landscape) {
        _landscapeOffsetPerWidth = _vertical.offset / _pageWidth;
      }
      _restoringOffset = false;
      _scheduleSave();
    });
  }

  @override
  void dispose() {
    if (MushafRemoteStore.pilotEnabled && widget.pageBuilder == null) {
      MushafRemoteStore.instance.stopPrefetch();
    }
    _saveTimer?.cancel();
    _saveReadingPosition();
    WidgetsBinding.instance.removeObserver(this);
    for (final entry in _transforms.entries) {
      entry.value.removeListener(_listeners[entry.key]!);
      entry.value.dispose();
    }
    _zoomed.dispose();
    _zoomScale.dispose();
    _pages.dispose();
    _vertical.removeListener(_trackVerticalPage);
    _vertical.dispose();
    super.dispose();
  }

  Widget _pageContent(BuildContext context, int page) =>
      widget.pageBuilder?.call(context, page) ??
      (MushafRemoteStore.pilotEnabled
        ? MushafRemotePage(
            key: ValueKey('remote-page-$page'), page: page,
            transformation: _orientation == Orientation.landscape ? null : _transform(page),
            readingBounds: _fitBounds(page),
            appearance: resolveMushafAppearance(_appearance, Theme.of(context).brightness).name,
          )
        : MushafVectorView(
        key: ValueKey('vector-page-$page'),
        asset: 'assets/mushaf-vector/${page.toString().padLeft(3, '0')}.aiz',
        transformation: _orientation == Orientation.landscape ? null : _transform(page),
        readingBounds: _fitBounds(page),
        appearance: resolveMushafAppearance(_appearance, Theme.of(context).brightness).name,
      ));

  Widget _portraitPage(int page, bool zoomed) => GestureDetector(
        onTap: _toggleControls,
        onDoubleTapDown: (details) => _doubleTap = details.localPosition,
        onDoubleTap: () => _toggleZoom(page),
        child: InteractiveViewer(
          transformationController: _transform(page),
          minScale: 1,
          maxScale: 3,
          panEnabled: zoomed,
          onInteractionUpdate: (details) => _keepLinesVisible(page,
              scaling: details.pointerCount > 1, panning: details.pointerCount == 1),
          onInteractionEnd: (_) => _savePreferredZoom(),
          child: SizedBox.expand(child: _pageContent(context, page)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final resolved = resolveMushafAppearance(_appearance, Theme.of(context).brightness);
    final palette = mushafNightPalettes[resolved];
    final dark = resolved == MushafAppearance.emerald || resolved == MushafAppearance.black;
    final paper = palette?.background ?? const Color(0xfff2ede1);
    final foreground = palette?.ink ?? const Color(0xff102a20);
    if (_showControls) _measureToolbar();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
      backgroundColor: paper,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned(
              top: _showControls ? _toolbarHeight : 24,
              bottom: 0, left: 0, right: 0,
              child: LayoutBuilder(builder: (context, box) {
                final resized = (_pageWidth - box.maxWidth).abs() > 0.5 ||
                    (_viewportHeight - box.maxHeight).abs() > 0.5;
                _pageWidth = box.maxWidth;
                _viewportHeight = box.maxHeight;
                if (resized && !landscape && _transforms.containsKey(_page)) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted || _orientation != Orientation.portrait) return;
                    final scale = _transform(_page).value.getMaxScaleOnAxis();
                    if (scale > 3.001) {
                      _applyZoom(3);
                    } else {
                      _keepLinesVisible(_page);
                    }
                  });
                }
                if (landscape) {
                  return ListView.builder(
                    key: const ValueKey('qcf4-landscape'),
                    controller: _vertical,
                    itemExtentBuilder: _fullEdition
                        ? (index, dimensions) => _pageHeight(index + 1)
                        : null,
                    itemCount: _pageCount,
                    scrollCacheExtent: ScrollCacheExtent.pixels(box.maxHeight),
                    padding: EdgeInsets.zero,
                    itemBuilder: (context, index) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _toggleControls,
                      child: SizedBox(
                        width: box.maxWidth,
                        height: _pageHeight(index + 1),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: _landscapeZoom > 1.001
                              ? const ClampingScrollPhysics()
                              : const NeverScrollableScrollPhysics(),
                          child: SizedBox(
                            width: box.maxWidth * _landscapeZoom,
                            height: _pageHeight(index + 1),
                            child: _pageContent(context, index + 1),
                          ),
                        ),
                      ),
                    ),
                  );
                }
                return ValueListenableBuilder<bool>(
                  valueListenable: _zoomed,
                  builder: (context, zoomed, _) => PageView.builder(
                    controller: _pages,
                    allowImplicitScrolling: true,
                    reverse: false,
                    itemCount: _pageCount,
                    physics: zoomed
                        ? const NeverScrollableScrollPhysics()
                        : const PageScrollPhysics(),
                    onPageChanged: (index) => _changePage(index + 1),
                    itemBuilder: (context, index) => _fullEdition
                        ? _portraitPage(index + 1, zoomed)
                        : _KeepReadingPageAlive(
                            child: _portraitPage(index + 1, zoomed),
                          ),
                  ),
                );
              })),
              if (!_showControls)
                PositionedDirectional(
                  top: 0, start: 8, end: 8,
                  child: IgnorePointer(child: SizedBox(height: 24, child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fullEdition ? 'الجزء ${_entry(_page).juz}' : 'الجزء ١', style: TextStyle(color: foreground, fontSize: 12)),
                      Text('${_entry(_page).ranges.first.name} · صفحة $_page',
                          style: TextStyle(color: foreground, fontSize: 12)),
                    ],
                  ))),
                ),
              PositionedDirectional(
                top: 0,
                start: 0,
                end: 0,
                child: NotificationListener<SizeChangedLayoutNotification>(
                  onNotification: (_) { _measureToolbar(); return false; },
                  child: SizeChangedLayoutNotifier(child:
                  !_showControls ? const SizedBox.shrink() : Material(
                  key: _toolbarKey,
                  color: resolved == MushafAppearance.emerald ? const Color(0xff174a3a) : (palette?.background ?? const Color(0xffe9dfca)),
                  child: IconTheme.merge(
                    data: IconThemeData(color: foreground),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(color: foreground),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [Row(children: [
                    IconButton(
                      onPressed: widget.onExit,
                      icon: const Icon(Icons.arrow_back),
                      tooltip: 'رجوع',
                    ),
                    Expanded(
                      child: Text('${_entry(_page).ranges.first.name} · صفحة $_page',
                          textAlign: TextAlign.center),
                    ),
                    IconButton(
                      tooltip: 'استمع للسورة',
                      icon: const MushafAudioIcon(),
                      onPressed: widget.onListen == null ? null : () async {
                        final ranges = _entry(_page).ranges;
                        final number = ranges.length == 1 ? ranges.first.surah :
                            await showModalBottomSheet<int>(
                              context: context,
                              showDragHandle: true,
                              builder: (context) => SafeArea(child: ListView(
                                shrinkWrap: true,
                                children: [
                                  for (final range in ranges)
                                    ListTile(title: Text('سورة ${range.name}'),
                                      onTap: () => Navigator.pop(context, range.surah)),
                                ],
                              )),
                            );
                        if (!mounted || number == null) return;
                        final error = await widget.onListen!(number);
                        if (mounted && error != null) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
                        }
                      },
                    ),
                    IconButton(
                      tooltip: 'الفهرس', icon: const Icon(Icons.list_alt),
                      onPressed: () async {
                        final page = await showTrialIndex(context, catalog: _catalog);
                        if (page != null && mounted) { _changePage(page); _jumpTo(page); }
                      },
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'العلامة المرجعية',
                      icon: Icon(_bookmark == null ? Icons.bookmark_border : Icons.bookmark,
                          color: _bookmark == null ? foreground : AppColors.goldAccent),
                      onSelected: (action) {
                        if (action == 'save') {
                          _saveBookmark();
                        } else if (action == 'verse') {
                          _chooseBookmarkVerse();
                        } else if (action == 'open' && _bookmark != null) {
                          _changePage(_bookmark!);
                          _jumpTo(_bookmark!);
                        } else if (action == 'delete') {
                          _deleteBookmark();
                        }
                      },
                      itemBuilder: (context) => [
                        if (_bookmark != null)
                          PopupMenuItem(enabled: false, child: Text('سورة ${_bookmarkName(_bookmark!)} · صفحة $_bookmark${_bookmarkVerse == null ? '' : ' · الآية $_bookmarkVerse'}')),
                        if (_bookmark != null)
                          const PopupMenuItem(value: 'open', child: Row(children: [Icon(Icons.bookmark_added_outlined), SizedBox(width: 8), Expanded(child: Text('الانتقال للعلامة'))])),
                        const PopupMenuItem(value: 'save', child: Row(children: [Icon(Icons.bookmark_add_outlined), SizedBox(width: 8), Expanded(child: Text('حفظ علامة الصفحة'))])),
                        const PopupMenuItem(value: 'verse', child: Row(children: [Icon(Icons.format_list_numbered), SizedBox(width: 8), Expanded(child: Text('حفظ عند آية محددة'))])),
                        if (_bookmark != null)
                          const PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete_outline, color: Colors.red), SizedBox(width: 8), Expanded(child: Text('حذف العلامة المرجعية', style: TextStyle(color: Colors.red)))])),
                      ],
                    ),
                    IconButton(
                      tooltip: 'مظهر المصحف',
                      onPressed: () async {
                        final selected = await showMushafAppearancePicker(context, _appearance);
                        if (selected == null || !mounted) return;
                        setState(() { _appearanceChanged = true; _appearance = selected; });
                        await MushafAppearancePreferences().write(selected);
                      },
                      icon: const Icon(Icons.palette_outlined),
                    ),
                  ]),
                    if (widget.onConfirmRead != null)
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: foreground),
                        onPressed: _confirmingRead ? null : _confirmRead,
                        icon: const Icon(Icons.check_circle_outline),
                        label: Text('أتممت قراءة صفحة $_page'),
                      ),
                    ValueListenableBuilder<double>(
                      valueListenable: _zoomScale,
                      builder: (context, scale, _) => LayoutBuilder(
                        builder: (context, constraints) {
                          final zoom = Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                            IconButton(tooltip: 'تصغير', onPressed: () => _adjustZoom(-0.25), icon: const Icon(Icons.remove_circle_outline)),
                            Text('${(scale * 100).round()}٪'),
                            IconButton(tooltip: 'تكبير', onPressed: () => _adjustZoom(0.25), icon: const Icon(Icons.add_circle_outline)),
                            TextButton(style: TextButton.styleFrom(foregroundColor: foreground), onPressed: () { _applyZoom(1); _savePreferredZoom(); }, child: const Text('إعادة الحجم')),
                            TextButton(
                              style: TextButton.styleFrom(foregroundColor: foreground),
                              onPressed: () => _setFitText(!_fitText),
                              child: Text(_fitText ? 'صفحة كاملة' : 'ملاءمة النص'),
                            ),
                          ]);
                          if (constraints.maxWidth < 540) {
                            return Column(mainAxisSize: MainAxisSize.min, children: [const MushafAudioControls(), zoom]);
                          }
                          return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            const Flexible(child: MushafAudioControls()), zoom,
                          ]);
                        },
                      ),
                    ),
                  ]))),
                ),
                ),
                ),
              ),
          ],
        ),
      ),
    ));
  }
}

// Retain visited native views during portrait paging to avoid recreating them
// when the reader returns. The preview has at most four pages.
class _KeepReadingPageAlive extends StatefulWidget {
  const _KeepReadingPageAlive({required this.child});
  final Widget child;

  @override
  State<_KeepReadingPageAlive> createState() => _KeepReadingPageAliveState();
}

class _KeepReadingPageAliveState extends State<_KeepReadingPageAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
