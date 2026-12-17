import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'live_pages.dart';
import 'page_motion.dart';

/// Shows a page drawn by the PDF engine of the phone from the verified original.
///
/// Flutter holds the finished page as one picture. Turning a page only moves
/// that picture: nothing is drawn or laid out again.
///
/// The picture is drawn at the size of the screen, then again in more detail
/// when the reader zooms in, so the lines stay sharp.
class MushafPagePicture extends StatefulWidget {
  const MushafPagePicture({
    super.key,
    required this.asset,
    required this.appearance,
    required this.strictRemoteFiles,
    this.localOriginalPath,
    this.localAppearancePath,
    this.readingBounds,
    this.lineCuts,
    this.frameSides,
    this.tajweed = false,
    this.transformation,
    this.onFirstDraw,
    this.onUnavailable,
  });

  final String asset;
  final String appearance;
  final bool strictRemoteFiles;
  final String? localOriginalPath;
  final String? localAppearancePath;
  final List<double>? readingBounds;
  final List<List<double>>? lineCuts;
  final List<double>? frameSides;
  final bool tajweed;
  final TransformationController? transformation;
  final VoidCallback? onFirstDraw;

  /// The phone could not make a picture at all, so another way must be used.
  final VoidCallback? onUnavailable;

  @override
  State<MushafPagePicture> createState() => _PagePictureState();
}

/// One finished picture of a page, and the fit and size it was drawn for.
class _Look {
  _Look(this.image, this.bounds, this.appearance, this.tajweed, this.size,
      this.detail, this.canvas);
  final ui.Image image;
  final List<double>? bounds;
  final String appearance;
  final bool tajweed;
  final Size size;
  final double detail;

  /// Width and height, in PDF units, of what was fitted inside [size].
  final List<double> canvas;
}

class _PagePictureState extends State<MushafPagePicture>
    with SingleTickerProviderStateMixin {
  static const _channel = MethodChannel('mushaf_vector_view/render');
  static const _maxPixels = 12000000.0;
  static int _nextView = 0;

  final int _view = _nextView++;
  int _revision = 0;
  _Look? _look;

  /// The next look, drawn before the reader sees it.
  _Look? _prepared;
  Matrix4? _preparedFrom;

  /// The earlier look, fading out above the new one.
  _Look? _leaving;
  Matrix4? _leavingFrom;
  late final AnimationController _fade = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 220), value: 1)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(_dropLeaving);
      }
    });
  bool _failed = false;
  bool _announced = false;
  Timer? _zoomTimer;
  Size _size = Size.zero;
  double _ratio = 1;

  @override
  void initState() {
    super.initState();
    addLivePage(widget.asset, _prepareLook);
    widget.transformation?.addListener(_zoomChanged);
  }

  @override
  void didUpdateWidget(covariant MushafPagePicture old) {
    super.didUpdateWidget(old);
    if (old.transformation != widget.transformation) {
      old.transformation?.removeListener(_zoomChanged);
      widget.transformation?.addListener(_zoomChanged);
    }
    if (old.asset != widget.asset) {
      removeLivePage(old.asset, _prepareLook);
      addLivePage(widget.asset, _prepareLook);
    }
    if (old.asset != widget.asset ||
        old.appearance != widget.appearance ||
        old.tajweed != widget.tajweed ||
        old.localOriginalPath != widget.localOriginalPath ||
        old.localAppearancePath != widget.localAppearancePath ||
        !_sameBounds(old.readingBounds, widget.readingBounds)) {
      _announced = false;
      final ready = _prepared;
      _prepared = null;
      if (ready != null &&
          old.asset == widget.asset &&
          _wanted(ready)) {
        _size = ready.size;
        _show(ready, from: _preparedFrom);
        _announce(_revision);
      } else {
        _discard(ready?.image);
        unawaited(_render());
      }
    }
  }

  /// Whether a picture has the fit and the colours asked for now.
  bool _wanted(_Look look) =>
      look.appearance == widget.appearance &&
      look.tajweed == widget.tajweed &&
      _sameBounds(look.bounds, widget.readingBounds);

  static bool _sameSize(Size a, Size b) =>
      (a.width - b.width).abs() < .5 && (a.height - b.height).abs() < .5;

  static bool _sameBounds(List<double>? a, List<double>? b) {
    if (a == null || b == null) return a == b;
    for (var i = 0; i < 4; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _revision++;
    _zoomTimer?.cancel();
    widget.transformation?.removeListener(_zoomChanged);
    removeLivePage(widget.asset, _prepareLook);
    unawaited(_channel.invokeMethod<void>('release', _view).catchError((_) {}));
    _fade.dispose();
    _look?.image.dispose();
    _prepared?.image.dispose();
    _leaving?.image.dispose();
    super.dispose();
  }

  double get _wantedDetail {
    final zoom = widget.transformation?.value.getMaxScaleOnAxis() ?? 1;
    final pixels = _size.width * _size.height * _ratio * _ratio;
    final limit = pixels > 0 ? math.sqrt(_maxPixels / pixels) : 1.0;
    return math.min(zoom < 1.05 ? 1.0 : zoom, limit * .99);
  }

  void _zoomChanged() {
    _zoomTimer?.cancel();
    _zoomTimer = Timer(const Duration(milliseconds: 180), () {
      if (mounted && (_wantedDetail - (_look?.detail ?? 1)).abs() > .12)
        unawaited(_render());
    });
  }

  void _layout(Size size, double ratio) {
    if (_sameSize(size, _size) && ratio == _ratio) return;
    _size = size;
    _ratio = ratio;
    final ready = _prepared;
    if (ready != null && _wanted(ready) && _sameSize(ready.size, size)) {
      _prepared = null;
      setState(() => _show(ready));
      return;
    }
    unawaited(_render());
  }

  /// A picture leaves memory only after the frame that stops showing it.
  void _discard(ui.Image? image) {
    if (image == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => image.dispose());
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _dropLeaving() {
    _discard(_leaving?.image);
    _leaving = null;
    _leavingFrom = null;
  }

  /// Shows a finished picture. Another fit or colour fades in softly.
  void _show(_Look next, {Matrix4? from}) {
    final previous = _look;
    _look = next;
    _failed = false;
    if (previous == null) return;
    if (previous.appearance == next.appearance &&
        previous.tajweed == next.tajweed &&
        _sameBounds(previous.bounds, next.bounds)) {
      _discard(previous.image);
      return;
    }
    _dropLeaving();
    _leaving = previous;
    _leavingFrom = from;
    _fade.forward(from: 0);
  }

  void _announce(int revision) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != _revision || _announced) return;
      _announced = true;
      widget.onFirstDraw?.call();
    });
  }

  Future<void> _prepareLook(List<double>? bounds, Size size) async {
    if (!size.isFinite || size.isEmpty || _look == null) return;
    final revision = ++_revision;
    final from = widget.transformation?.value.clone();
    try {
      final look = await _draw(revision, bounds, size, 1);
      if (look == null) return;
      _discard(_prepared?.image);
      _prepared = look;
      _preparedFrom = from;
    } catch (error) {
      debugPrint('Mushaf look could not be prepared: $error');
    }
  }

  Future<void> _render() async {
    if (!_size.isFinite || _size.isEmpty) return;
    final revision = ++_revision;
    try {
      final look =
          await _draw(revision, widget.readingBounds, _size, _wantedDetail);
      if (look == null) return;
      setState(() => _show(look));
      _announce(revision);
    } catch (error) {
      debugPrint('Mushaf page could not be drawn: $error');
      final unavailable = widget.onUnavailable;
      if (mounted && unavailable != null && _look == null &&
          !(error is PlatformException && error.code == 'page_unavailable')) {
        unavailable();
        return;
      }
      // A failed sharper copy leaves the page that is already shown.
      if (mounted && revision == _revision && (_look == null || !_announced)) {
        setState(() => _failed = true);
      }
    }
  }

  /// Whether any part of the page can be seen now.
  bool get _inView {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final screen = Offset.zero & MediaQuery.sizeOf(context);
    final area = box.localToGlobal(Offset.zero) & box.size;
    return screen.deflate(1).overlaps(area);
  }

  /// A page out of sight waits until the pages are at rest.
  Future<void> _waitForRest() async {
    while (mounted && mushafPagesMoving.value && !_inView) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
  }

  /// How large the printed page is inside [size], as the renderer places it.
  static double _fitScale(_Look look, Size size) =>
      math.min(size.width / look.canvas[0], size.height / look.canvas[1]);

  /// Null when a newer request replaced this one.
  Future<_Look?> _draw(
      int revision, List<double>? bounds, Size size, double detail) async {
    final appearance = widget.appearance;
    final tajweed = widget.tajweed;
    final pixelLimit =
        math.sqrt(_maxPixels / (size.width * size.height * _ratio * _ratio));
    final scale = _ratio * math.min(detail, pixelLimit * .99);
    final width = math.max(1, (size.width * scale).round());
    final height = math.max(1, (size.height * scale).round());
    final drawn = await _channel.invokeMapMethod<String, Object?>('render', {
      'view': _view,
      'revision': revision,
      'asset': widget.asset,
      'localOriginalPath': widget.localOriginalPath,
      'localAppearancePath': widget.localAppearancePath,
      'strictRemoteFiles': widget.strictRemoteFiles,
      'appearance': appearance,
      'readingBounds': bounds,
      'lineCuts': bounds == null ? null : widget.lineCuts,
      'frameSides': widget.frameSides,
      'tajweed': tajweed,
      'width': width,
      'height': height,
      // The page in view is drawn before the nearby ones.
      'visible': _inView,
    });
    if (drawn == null || !mounted || revision != _revision) return null;
    await _waitForRest();
    if (!mounted || revision != _revision) return null;
    final pixels = drawn['pixels']! as Uint8List;
    final canvas = (drawn['canvas']! as List).cast<double>();
    final decoded = Completer<ui.Image>();
    ui.decodeImageFromPixels(
        pixels, width, height, ui.PixelFormat.rgba8888, decoded.complete);
    final image = await decoded.future;
    if (!mounted || revision != _revision) {
      image.dispose();
      return null;
    }
    return _Look(image, bounds, appearance, tajweed, size, detail, canvas);
  }

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(builder: (context, constraints) {
      final size = constraints.biggest;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _layout(size, ratio);
      });
      if (_failed) {
        return const Center(
            child: Text('تعذّر فتح صفحة المصحف',
                style: TextStyle(color: Colors.red)));
      }
      // The page for a new size may be ready before the size changes.
      final ready = _prepared;
      final look = ready != null &&
              _look != null &&
              _wanted(_look!) &&
              _wanted(ready) &&
              _sameSize(ready.size, size)
          ? ready
          : _look;
      if (look == null) return const SizedBox.expand();
      final page = RawImage(
          image: look.image,
          fit: BoxFit.fill,
          // One pixel of the picture is one pixel of the screen, unless the
          // reader zoomed in.
          filterQuality:
              look.detail > 1 ? FilterQuality.medium : FilterQuality.low);
      // Until a new size is drawn, the page already sits where it will be.
      final factor = _fitScale(look, size) / _fitScale(look, look.size);
      final width = look.size.width * factor;
      final height = look.size.height * factor;
      final leaving = _leaving;
      return Stack(clipBehavior: Clip.none, children: [
        Positioned(
            left: (size.width - width) / 2,
            top: (size.height - height) / 2,
            width: width,
            height: height,
            child: page),
        // Gives the stack its size.
        const SizedBox.expand(),
        if (leaving != null)
          // Left exactly where it was, whatever the new size is.
          Positioned(
              left: 0,
              top: 0,
              width: leaving.size.width,
              height: leaving.size.height,
              child: Transform(
                  transform: _leavingFrom ?? Matrix4.identity(),
                  child: RawImage(
                      image: leaving.image,
                      fit: BoxFit.contain,
                      opacity: ReverseAnimation(_fade),
                      filterQuality: FilterQuality.medium))),
      ]);
    });
  }
}
