import 'package:flutter/material.dart';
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

class _MushafPreviewState extends State<MushafPreview> {
  final _transform = TransformationController();
  final _pages = PageController();
  int _page = 0;
  bool _zoomed = false;
  bool _showControls = false;
  int? _bookmarkPage;
  int? _bookmarkVerse;
  Offset? _swipeStart;
  double _swipeDelta = 0;
  bool _wasMultiTouch = false;
  double _baseScale = 1;
  double _viewportWidth = 0;
  bool _landscape = false;

  void _resetView() {
    _transform.value = Matrix4.identity()
      ..translateByDouble(-(_baseScale - 1) * _viewportWidth / 2, 0, 0, 1)
      ..scaleByDouble(_baseScale, _baseScale, 1, 1);
  }

  @override
  void initState() {
    super.initState();
    _transform.addListener(_onTransform);
    _loadBookmark();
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
    _resetView();
    _pages.animateToPage(_bookmarkPage!,
        duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
          'العلامة: ${_bookmarkPage == 0 ? 'الفاتحة' : 'البقرة'}، الآية $_bookmarkVerse'),
    ));
  }

  void _onTransform() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > _baseScale * 1.01;
    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }

  @override
  void dispose() {
    _transform.removeListener(_onTransform);
    _transform.dispose();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xfff2ede1),
        body: SafeArea(
          child: Column(
            children: [
              if (_showControls)
                Row(children: [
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
              Expanded(
                child: LayoutBuilder(builder: (context, viewport) {
                  final landscape = viewport.maxWidth > viewport.maxHeight;
                  final scale = landscape
                      ? (viewport.maxWidth / (viewport.maxHeight * 699 / 985))
                          .clamp(1.0, 4.0)
                      : 1.0;
                  if (_landscape != landscape ||
                      (scale - _baseScale).abs() > .01 ||
                      (_viewportWidth - viewport.maxWidth).abs() > .5) {
                    _landscape = landscape;
                    _baseScale = scale;
                    _viewportWidth = viewport.maxWidth;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _resetView();
                    });
                  }
                  return PageView.builder(
                    controller: _pages,
                    itemCount: 2,
                    physics: const NeverScrollableScrollPhysics(),
                    onPageChanged: (page) {
                      _resetView();
                      setState(() => _page = page);
                    },
                    itemBuilder: (context, index) => GestureDetector(
                      onTap: () =>
                          setState(() => _showControls = !_showControls),
                      child: InteractiveViewer(
                        transformationController: _transform,
                        minScale: _baseScale,
                        maxScale: 8,
                        panEnabled: _zoomed || _landscape,
                        onInteractionStart: (details) {
                          _swipeStart = details.focalPoint;
                          _swipeDelta = 0;
                          _wasMultiTouch = details.pointerCount > 1 || _zoomed;
                        },
                        onInteractionUpdate: (details) {
                          if (details.pointerCount > 1 || _zoomed)
                            _wasMultiTouch = true;
                          if (_swipeStart != null) {
                            _swipeDelta =
                                details.focalPoint.dx - _swipeStart!.dx;
                          }
                        },
                        onInteractionEnd: (details) {
                          if (_wasMultiTouch ||
                              _zoomed ||
                              _swipeDelta.abs() < 60) return;
                          final target = _swipeDelta > 0 ? 1 : 0;
                          if (_pages.page?.round() != target) {
                            _pages.animateToPage(target,
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOut);
                          }
                        },
                        child: OrientationBuilder(
                          builder: (context, orientation) => Center(
                            child: AspectRatio(
                              aspectRatio: 699 / 985,
                              child: ClipRect(
                                child: LayoutBuilder(
                                  builder: (context, box) => Stack(
                                    clipBehavior: Clip.hardEdge,
                                    children: [
                                      Positioned(
                                        left: -box.maxWidth * 280 / 699,
                                        top: -box.maxHeight * 408 / 985,
                                        width: box.maxWidth * 1260 / 699,
                                        height: box.maxHeight * 1800 / 985,
                                        child: ColorFiltered(
                                          colorFilter:
                                              const ColorFilter.matrix([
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
                                            'assets/mushaf-preview/page-00${1 + index}.png',
                                            fit: BoxFit.fill,
                                            filterQuality: FilterQuality.high,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      );
}

