import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const PreviewApp());

class PreviewApp extends StatelessWidget {
  const PreviewApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'معاينة المصحف',
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: MushafPreview(),
        ),
      );
}

class MushafPreview extends StatefulWidget {
  const MushafPreview({super.key, this.onExit});
  final VoidCallback? onExit;
  @override
  State<MushafPreview> createState() => _MushafPreviewState();
}

class _MushafPagePhysics extends PageScrollPhysics {
  const _MushafPagePhysics({super.parent});

  @override
  _MushafPagePhysics applyTo(ScrollPhysics? ancestor) =>
      _MushafPagePhysics(parent: buildParent(ancestor));

  @override
  SpringDescription get spring =>
      const SpringDescription(mass: 1, stiffness: 30, damping: 11);
}

class _PageCrop {
  const _PageCrop(this.left, this.top, this.width, this.height);
  final double left;
  final double top;
  final double width;
  final double height;

  double get visibleWidthFraction => width / 1260;
  double get aspect => (width * 3778 * 1800) / (1260 * height * 5400);
}

class _MushafPreviewState extends State<MushafPreview> {
  static const Map<int, _PageCrop> _crops = {
    0: _PageCrop(278, 405, 704, 990),
    1: _PageCrop(278, 405, 704, 990),
  };
  final Map<int, TransformationController> _transforms = {};
  final Map<int, VoidCallback> _listeners = {};
  final ValueNotifier<bool> _isZoomed = ValueNotifier(false);
  final _pages = PageController();
  final _verticalPages = ScrollController();
  int _page = 0;
  double _pageHeight = 1;
  double _viewportHeight = 0;
  final Map<int, int> _cacheWidths = {};
  int _screenPixels = 0;
  bool _showControls = false;
  int? _bookmarkPage;
  int? _bookmarkVerse;
  Orientation? _orientation;

  TransformationController _controller(int page) {
    return _transforms.putIfAbsent(page, () {
      final controller = TransformationController();
      void listener() {
        if (page == _page) _refreshZoom();
      }

      _listeners[page] = listener;
      controller.addListener(listener);
      return controller;
    });
  }

  void _refreshZoom() {
    _isZoomed.value = _controller(_page).value.getMaxScaleOnAxis() > 1.01;
  }

  @override
  void initState() {
    super.initState();
    _verticalPages.addListener(_onVerticalScroll);
    _loadBookmark();
  }

  void _onVerticalScroll() {
    if (_orientation != Orientation.landscape || !_verticalPages.hasClients)
      return;
    final page = ((_verticalPages.offset + _viewportHeight / 2) / _pageHeight)
        .floor()
        .clamp(0, 1);
    if (page != _page) {
      setState(() => _page = page);
      _refreshZoom();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final orientation = MediaQuery.orientationOf(context);
    if (_orientation != null && _orientation != orientation) {
      for (final controller in _transforms.values) {
        controller.value = Matrix4.identity();
      }
      _refreshZoom();
      final page = _page;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (orientation == Orientation.landscape && _verticalPages.hasClients) {
          _verticalPages.jumpTo((page * _pageHeight)
              .clamp(0.0, _verticalPages.position.maxScrollExtent));
        } else if (orientation == Orientation.portrait && _pages.hasClients) {
          _pages.jumpToPage(page);
        }
      });
    }
    _orientation = orientation;
    final width = (MediaQuery.sizeOf(context).width *
            MediaQuery.devicePixelRatioOf(context))
        .ceil();
    if (width != _screenPixels && width > 0) {
      final configuration = createLocalImageConfiguration(context);
      for (final entry in _cacheWidths.entries) {
        ResizeImage(
          AssetImage('assets/mushaf-preview/page-00${entry.key + 1}.png'),
          width: entry.value,
        ).evict(configuration: configuration);
      }
      _screenPixels = width;
      _cacheWidths.clear();
      for (final entry in _crops.entries) {
        _cacheWidths[entry.key] =
            (width / entry.value.visibleWidthFraction).ceil().clamp(1, 3778);
      }
      final widths = Map<int, int>.from(_cacheWidths);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_screenPixels != width) return;
        for (final entry in widths.entries) {
          precacheImage(
              ResizeImage(
                  AssetImage(
                      'assets/mushaf-preview/page-00${entry.key + 1}.png'),
                  width: entry.value),
              context);
        }
      });
    }
  }

  Future<void> _loadBookmark() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _bookmarkPage = preferences.getInt('mushaf_bookmark_page');
      _bookmarkVerse = preferences.getInt('mushaf_bookmark_verse');
    });
  }

  Future<void> _saveBookmark() async {
    final verse = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_page == 0 ? 'اختر آية من الفاتحة' : 'اختر آية من البقرة'),
        content: Wrap(
          spacing: 8,
          children: List.generate(
              _page == 0 ? 7 : 5,
              (index) => OutlinedButton(
                    onPressed: () => Navigator.pop(context, index + 1),
                    child: Text('${index + 1}'),
                  )),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'))
        ],
      ),
    );
    if (verse == null || !mounted) return;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt('mushaf_bookmark_page', _page);
    await preferences.setInt('mushaf_bookmark_verse', verse);
    if (!mounted) return;
    setState(() {
      _bookmarkPage = _page;
      _bookmarkVerse = verse;
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('تم حفظ العلامة')));
  }

  void _openBookmark() {
    if (_bookmarkPage == null) return;
    if (_orientation == Orientation.landscape && _verticalPages.hasClients) {
      _verticalPages.animateTo(
          (_bookmarkPage! * _pageHeight)
              .clamp(0.0, _verticalPages.position.maxScrollExtent),
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut);
    } else if (_pages.hasClients) {
      _pages.animateToPage(_bookmarkPage!,
          duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
          'العلامة: ${_bookmarkPage == 0 ? 'الفاتحة' : 'البقرة'}، الآية $_bookmarkVerse'),
    ));
  }

  @override
  void dispose() {
    for (final entry in _transforms.entries) {
      entry.value.removeListener(_listeners[entry.key]!);
      entry.value.dispose();
    }
    _isZoomed.dispose();
    _pages.dispose();
    _verticalPages.removeListener(_onVerticalScroll);
    _verticalPages.dispose();
    super.dispose();
  }

  Widget _pageImage(int index) => LayoutBuilder(
        builder: (context, box) {
          final crop = _crops[index]!;
          return SizedBox(
            key: ValueKey('mushaf-page-$index'),
            width: box.maxWidth,
            child: AspectRatio(
              aspectRatio: crop.aspect,
              child: ClipRect(
                child: LayoutBuilder(
                  builder: (context, area) => Stack(
                    fit: StackFit.expand,
                    children: [
                      const ColoredBox(color: Color(0xfff2ede1)),
                      Positioned(
                        left: -area.maxWidth * crop.left / crop.width,
                        top: -area.maxHeight * crop.top / crop.height,
                        width: area.maxWidth * 1260 / crop.width,
                        height: area.maxHeight * 1800 / crop.height,
                        child: ColorFiltered(
                          colorFilter: const ColorFilter.matrix([
                            1.27,
                            0,
                            0,
                            0,
                            0,
                            0,
                            1,
                            0,
                            0,
                            0,
                            0,
                            0,
                            1.12,
                            0,
                            0,
                            0,
                            0,
                            0,
                            1,
                            0,
                          ]),
                          child: Image.asset(
                            'assets/mushaf-preview/page-00${index + 1}.png',
                            cacheWidth: _cacheWidths[index],
                            gaplessPlayback: true,
                            fit: BoxFit.fill,
                            filterQuality: FilterQuality.high,
                            frameBuilder: (context, child, frame, sync) =>
                                frame == null && !sync
                                    ? const ColoredBox(color: Color(0xfff2ede1))
                                    : child,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );

  Widget _portraitPage(int index, bool zoomed) {
    final controller = _controller(index);
    return GestureDetector(
      onTap: () => setState(() => _showControls = !_showControls),
      onDoubleTap: () => controller.value = Matrix4.identity(),
      child: InteractiveViewer(
        transformationController: controller,
        minScale: 1,
        maxScale: 5,
        panEnabled: zoomed,
        child: SingleChildScrollView(
          physics: zoomed
              ? const NeverScrollableScrollPhysics()
              : const ClampingScrollPhysics(),
          child: _pageImage(index),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    const surahs = ['الفاتحة', 'البقرة'];
    return Scaffold(
      backgroundColor: const Color(0xfff2ede1),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                SizedBox(
                  height: 22,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('الجزء ١',
                            style: TextStyle(
                                fontSize: 11, color: Color(0xff174a3a))),
                        Text(surahs[_page],
                            style: const TextStyle(
                                fontSize: 11, color: Color(0xff174a3a))),
                      ],
                    ),
                  ),
                ),
                Expanded(child: LayoutBuilder(builder: (context, box) {
                  _pageHeight = box.maxWidth / _crops[_page]!.aspect;
                  _viewportHeight = box.maxHeight;
                  if (landscape) {
                    return ListView.builder(
                      key: const ValueKey('mushaf-landscape-list'),
                      controller: _verticalPages,
                      scrollCacheExtent: const ScrollCacheExtent.pixels(0),
                      itemCount: 2,
                      padding: EdgeInsets.zero,
                      itemBuilder: (context, index) => GestureDetector(
                        onTap: () =>
                            setState(() => _showControls = !_showControls),
                        child: _pageImage(index),
                      ),
                    );
                  }
                  return ValueListenableBuilder<bool>(
                    valueListenable: _isZoomed,
                    builder: (context, zoomed, _) => PageView.builder(
                      controller: _pages,
                      reverse: true,
                      itemCount: 2,
                      physics: zoomed
                          ? const NeverScrollableScrollPhysics()
                          : const _MushafPagePhysics(),
                      onPageChanged: (page) {
                        setState(() => _page = page);
                        _refreshZoom();
                      },
                      itemBuilder: (context, index) =>
                          _portraitPage(index, zoomed),
                    ),
                  );
                })),
                SizedBox(
                  height: 22,
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xffe9dfca),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: const Text('الحزب ١',
                              style: TextStyle(
                                  fontSize: 11, color: Color(0xff174a3a))),
                        ),
                        const SizedBox(width: 18),
                        Text('${_page + 1}',
                            style: const TextStyle(
                                fontSize: 11, color: Color(0xff174a3a))),
                      ]),
                ),
              ],
            ),
            if (_showControls)
              PositionedDirectional(
                top: 0,
                start: 0,
                end: 0,
                child: Material(
                  color: const Color(0xffe9dfca),
                  child: Row(children: [
                    IconButton(
                        onPressed: widget.onExit,
                        icon: const Icon(Icons.arrow_back),
                        tooltip: 'رجوع'),
                    Expanded(
                        child: Text('الصفحة ${_page + 1} من ٢',
                            textAlign: TextAlign.center)),
                    IconButton(
                        onPressed: _saveBookmark,
                        icon: const Icon(Icons.bookmark_add_outlined),
                        tooltip: 'حفظ علامة'),
                    if (_bookmarkPage != null)
                      IconButton(
                          onPressed: _openBookmark,
                          icon: const Icon(Icons.bookmark),
                          tooltip: 'الانتقال للعلامة'),
                  ]),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
