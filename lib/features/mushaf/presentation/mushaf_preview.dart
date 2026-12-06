import 'package:flutter/material.dart';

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
  const MushafPreview({super.key});
  @override
  State<MushafPreview> createState() => _MushafPreviewState();
}

class _MushafPreviewState extends State<MushafPreview> {
  final _transform = TransformationController();
  final _pages = PageController(initialPage: 1);
  int _page = 0;
  bool _zoomed = false;
  bool _showControls = true;
  Offset? _swipeStart;
  double _swipeDelta = 0;
  bool _wasMultiTouch = false;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_onTransform);
  }

  void _onTransform() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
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
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'معاينة تجريبية · الصفحة ${_page + 1} من ٢',
                    style: const TextStyle(color: Color(0xff174a3a)),
                  ),
                ),
              Expanded(
                child: PageView.builder(
                  controller: _pages,
                  itemCount: 2,
                  physics: const NeverScrollableScrollPhysics(),
                  onPageChanged: (page) {
                    _transform.value = Matrix4.identity();
                    setState(() => _page = 1 - page);
                  },
                  itemBuilder: (context, index) => GestureDetector(
                    onTap: () => setState(() => _showControls = !_showControls),
                    child: InteractiveViewer(
                      transformationController: _transform,
                      minScale: 1,
                      maxScale: 5,
                      panEnabled: _zoomed,
                      onInteractionStart: (details) {
                        _swipeStart = details.focalPoint;
                        _swipeDelta = 0;
                        _wasMultiTouch = details.pointerCount > 1 || _zoomed;
                      },
                      onInteractionUpdate: (details) {
                        if (details.pointerCount > 1 || _zoomed)
                          _wasMultiTouch = true;
                        if (_swipeStart != null) {
                          _swipeDelta = details.focalPoint.dx - _swipeStart!.dx;
                        }
                      },
                      onInteractionEnd: (details) {
                        if (_wasMultiTouch || _zoomed || _swipeDelta.abs() < 60)
                          return;
                        final target = _swipeDelta < 0 ? 0 : 1;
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
                                          'assets/mushaf-preview/page-00${2 - index}.png',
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
                ),
              ),
              if (_showControls)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'اسحب للصفحة التالية، وكبّر بإصبعين',
                    style: TextStyle(color: Color(0xff174a3a)),
                  ),
                ),
            ],
          ),
        ),
      );
}

