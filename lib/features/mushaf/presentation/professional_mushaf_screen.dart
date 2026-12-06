import 'package:flutter/material.dart';
import 'package:mushaf_vector_view/mushaf_vector_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef Qcf4PageBuilder = Widget Function(BuildContext context, int page);

class ProfessionalMushafScreen extends StatefulWidget {
  const ProfessionalMushafScreen({
    super.key,
    this.onExit,
    this.pageBuilder,
    this.preferencesLoader,
  });

  final VoidCallback? onExit;
  @visibleForTesting
  final Qcf4PageBuilder? pageBuilder;
  @visibleForTesting
  final Future<SharedPreferences> Function()? preferencesLoader;

  @override
  State<ProfessionalMushafScreen> createState() =>
      _ProfessionalMushafScreenState();
}

class _ProfessionalMushafScreenState extends State<ProfessionalMushafScreen> {
  final PageController _pages = PageController();
  final ScrollController _vertical = ScrollController();
  final Map<int, TransformationController> _transforms = {};
  final Map<int, VoidCallback> _listeners = {};
  final ValueNotifier<bool> _zoomed = ValueNotifier(false);
  int _page = 1;
  int? _bookmark;
  double _pageHeight = 1;
  double _viewportHeight = 0;
  bool _showControls = false;
  Orientation? _orientation;
  Offset _doubleTap = Offset.zero;
  int _pageRevision = 0;

  TransformationController _transform(int page) =>
      _transforms.putIfAbsent(page, () {
        final controller = TransformationController();
        void listener() {
          if (page == _page) {
            _zoomed.value = controller.value.getMaxScaleOnAxis() > 1.01;
          }
        }
        _listeners[page] = listener;
        controller.addListener(listener);
        return controller;
      });

  @override
  void initState() {
    super.initState();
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
      _zoomed.value = false;
      final page = _page;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _jumpTo(page);
      });
    }
    _orientation = orientation;
  }

  Future<void> _restoreReading() async {
    final revision = _pageRevision;
    final preferences = await (widget.preferencesLoader?.call() ??
        SharedPreferences.getInstance());
    final saved = (preferences.getInt('qcf4_last_page') ?? 1).clamp(1, 4);
    if (!mounted) return;
    setState(() {
      if (_pageRevision == revision) _page = saved;
      _bookmark = preferences.getInt('qcf4_bookmark_page');
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pageRevision == revision) _jumpTo(saved);
    });
  }

  void _jumpTo(int page) {
    if (_orientation == Orientation.landscape && _vertical.hasClients) {
      _vertical.jumpTo(((page - 1) * _pageHeight)
          .clamp(0, _vertical.position.maxScrollExtent));
    } else if (_pages.hasClients) {
      _pages.jumpToPage(page - 1);
    }
  }

  void _changePage(int page) {
    if (_page == page) return;
    _pageRevision++;
    _transform(_page).value = Matrix4.identity();
    _transform(page).value = Matrix4.identity();
    setState(() => _page = page);
    _zoomed.value = false;
    SharedPreferences.getInstance().then((prefs) {
      prefs.setInt('qcf4_last_page', page);
    });
  }

  void _trackVerticalPage() {
    if (_orientation != Orientation.landscape || !_vertical.hasClients) return;
    final page = ((_vertical.offset + _viewportHeight / 2) / _pageHeight)
            .floor()
            .clamp(0, 3) +
        1;
    _changePage(page);
  }

  Future<void> _saveBookmark() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt('qcf4_bookmark_page', _page);
    if (mounted) setState(() => _bookmark = _page);
  }

  void _toggleZoom(int page) {
    final controller = _transform(page);
    if (controller.value.getMaxScaleOnAxis() > 1.01) {
      controller.value = Matrix4.identity();
    } else {
      controller.value = Matrix4.identity()
        ..translateByDouble(-_doubleTap.dx, -_doubleTap.dy, 0, 1)
        ..scaleByDouble(2, 2, 1, 1);
    }
  }

  @override
  void dispose() {
    for (final entry in _transforms.entries) {
      entry.value.removeListener(_listeners[entry.key]!);
      entry.value.dispose();
    }
    _zoomed.dispose();
    _pages.dispose();
    _vertical.removeListener(_trackVerticalPage);
    _vertical.dispose();
    super.dispose();
  }

  Widget _pageContent(BuildContext context, int page) =>
      widget.pageBuilder?.call(context, page) ??
      MushafVectorView(
        key: ValueKey('vector-page-$page'),
        asset: 'assets/mushaf-vector/${page.toString().padLeft(3, '0')}.ai',
        transformation: _transform(page),
      );

  Widget _portraitPage(int page, bool zoomed) => GestureDetector(
        onTap: () => setState(() => _showControls = !_showControls),
        onDoubleTapDown: (details) => _doubleTap = details.localPosition,
        onDoubleTap: () => _toggleZoom(page),
        child: InteractiveViewer(
          transformationController: _transform(page),
          minScale: 1,
          maxScale: 3,
          panEnabled: zoomed,
          child: SizedBox.expand(child: _pageContent(context, page)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final paper = dark ? const Color(0xff0d211a) : const Color(0xfff2ede1);
    final ink = dark ? const Color(0xffe9dfca) : const Color(0xff174a3a);
    return Scaffold(
      backgroundColor: paper,
      body: SafeArea(
        child: Stack(
          children: [
            Column(children: [
              SizedBox(
                height: 24,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('الجزء ١', style: TextStyle(color: ink, fontSize: 11)),
                      Text(_page == 1 ? 'الفاتحة' : 'البقرة',
                          style: TextStyle(color: ink, fontSize: 11)),
                    ],
                  ),
                ),
              ),
              Expanded(child: LayoutBuilder(builder: (context, box) {
                _pageHeight = box.maxWidth * 1.42;
                _viewportHeight = box.maxHeight;
                if (landscape) {
                  return ListView.builder(
                    key: const ValueKey('qcf4-landscape'),
                    controller: _vertical,
                    itemCount: 4,
                    padding: EdgeInsets.zero,
                    itemBuilder: (context, index) => GestureDetector(
                      onTap: () =>
                          setState(() => _showControls = !_showControls),
                      child: SizedBox(
                        width: box.maxWidth,
                        height: _pageHeight,
                        child: _pageContent(context, index + 1),
                      ),
                    ),
                  );
                }
                return ValueListenableBuilder<bool>(
                  valueListenable: _zoomed,
                  builder: (context, zoomed, _) => PageView.builder(
                    controller: _pages,
                    reverse: true,
                    itemCount: 4,
                    physics: zoomed
                        ? const NeverScrollableScrollPhysics()
                        : const PageScrollPhysics(),
                    onPageChanged: (index) => _changePage(index + 1),
                    itemBuilder: (context, index) =>
                        _portraitPage(index + 1, zoomed),
                  ),
                );
              })),
              SizedBox(
                height: 24,
                child: Text('الحزب ١  ·  $_page',
                    style: TextStyle(color: ink, fontSize: 11)),
              ),
            ]),
            if (_showControls)
              PositionedDirectional(
                top: 0,
                start: 0,
                end: 0,
                child: Material(
                  color: dark ? const Color(0xff174a3a) : const Color(0xffe9dfca),
                  child: Row(children: [
                    IconButton(
                      onPressed: widget.onExit,
                      icon: const Icon(Icons.arrow_back),
                      tooltip: 'رجوع',
                    ),
                    Expanded(
                      child: Text('صفحة $_page', textAlign: TextAlign.center),
                    ),
                    IconButton(
                      onPressed: _saveBookmark,
                      icon: const Icon(Icons.bookmark_add_outlined),
                      tooltip: 'حفظ علامة الصفحة',
                    ),
                    if (_bookmark != null)
                      IconButton(
                        onPressed: () {
                          _changePage(_bookmark!);
                          _jumpTo(_bookmark!);
                        },
                        icon: const Icon(Icons.bookmark),
                        tooltip: 'الانتقال للعلامة',
                      ),
                  ]),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
