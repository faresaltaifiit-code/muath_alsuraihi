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
  final Map<int, TransformationController> _transforms = {};
  final Map<int, VoidCallback> _listeners = {};
  final ValueNotifier<bool> _isZoomed = ValueNotifier(false);
  final _pages = PageController();
  int _page = 0;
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
    _loadBookmark();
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
    }
    _orientation = orientation;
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
    _pages.animateToPage(_bookmarkPage!,
        duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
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
                child: ValueListenableBuilder<bool>(
                  valueListenable: _isZoomed,
                  builder: (context, zoomed, _) => PageView.builder(
                    controller: _pages,
                    reverse: true,
                    itemCount: 2,
                    physics: zoomed
                        ? const NeverScrollableScrollPhysics()
                        : const PageScrollPhysics(),
                    onPageChanged: (page) {
                      setState(() => _page = page);
                      _refreshZoom();
                    },
                    itemBuilder: (context, index) {
                      final controller = _controller(index);
                      return LayoutBuilder(builder: (context, box) {
                        return GestureDetector(
                          onTap: () =>
                              setState(() => _showControls = !_showControls),
                          onDoubleTap: () =>
                              controller.value = Matrix4.identity(),
                          child: InteractiveViewer(
                            transformationController: controller,
                            minScale: 1,
                            maxScale: 5,
                            panEnabled: zoomed,
                            child: SingleChildScrollView(
                              physics: zoomed
                                  ? const NeverScrollableScrollPhysics()
                                  : const ClampingScrollPhysics(),
                              child: SizedBox(
                                width: box.maxWidth,
                                child: AspectRatio(
                                  aspectRatio: 3778 / 5400,
                                  child: ColorFiltered(
                                    colorFilter: const ColorFilter.matrix([
                                      1.27, 0, 0, 0, 0,
                                      0, 1, 0, 0, 0,
                                      0, 0, 1.12, 0, 0,
                                      0, 0, 0, 1, 0,
                                    ]),
                                    child: Image.asset(
                                      'assets/mushaf-preview/page-00${1 + index}.png',
                                      key: ValueKey('mushaf-page-$index'),
                                      fit: BoxFit.contain,
                                      filterQuality: FilterQuality.high,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      });
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}
