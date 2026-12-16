import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shows a page drawn by the Android PDF engine from the verified original.
///
/// The picture is drawn at the size of the screen, then again in more detail
/// when the reader zooms in, so the lines stay sharp.
class MushafAndroidPage extends StatefulWidget {
  const MushafAndroidPage({
    super.key,
    required this.asset,
    required this.appearance,
    required this.strictRemoteFiles,
    this.localOriginalPath,
    this.localAppearancePath,
    this.readingBounds,
    this.transformation,
    this.onFirstDraw,
  });

  final String asset;
  final String appearance;
  final bool strictRemoteFiles;
  final String? localOriginalPath;
  final String? localAppearancePath;
  final List<double>? readingBounds;
  final TransformationController? transformation;
  final VoidCallback? onFirstDraw;

  @override
  State<MushafAndroidPage> createState() => _MushafAndroidPageState();
}

class _MushafAndroidPageState extends State<MushafAndroidPage> {
  static const _channel = MethodChannel('mushaf_vector_view/render');
  static const _maxPixels = 12000000.0;
  static int _nextView = 0;

  final int _view = _nextView++;
  int _revision = 0;
  ui.Image? _image;
  bool _failed = false;
  bool _announced = false;
  Timer? _zoomTimer;
  Size _size = Size.zero;
  double _ratio = 1;
  double _detail = 1;

  @override
  void initState() {
    super.initState();
    widget.transformation?.addListener(_zoomChanged);
  }

  @override
  void didUpdateWidget(covariant MushafAndroidPage old) {
    super.didUpdateWidget(old);
    if (old.transformation != widget.transformation) {
      old.transformation?.removeListener(_zoomChanged);
      widget.transformation?.addListener(_zoomChanged);
    }
    if (old.asset != widget.asset ||
        old.appearance != widget.appearance ||
        old.localOriginalPath != widget.localOriginalPath ||
        old.localAppearancePath != widget.localAppearancePath ||
        !_sameBounds(old.readingBounds, widget.readingBounds)) {
      _announced = false;
      unawaited(_render());
    }
  }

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
    unawaited(_channel.invokeMethod<void>('release', _view).catchError((_) {}));
    _image?.dispose();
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
      if (mounted && (_wantedDetail - _detail).abs() > .12) unawaited(_render());
    });
  }

  void _layout(Size size, double ratio) {
    if (size == _size && ratio == _ratio) return;
    _size = size;
    _ratio = ratio;
    unawaited(_render());
  }

  Future<void> _render() async {
    if (!_size.isFinite || _size.isEmpty) return;
    final revision = ++_revision;
    final detail = _wantedDetail;
    final width = math.max(1, (_size.width * _ratio * detail).round());
    final height = math.max(1, (_size.height * _ratio * detail).round());
    try {
      final pixels = await _channel.invokeMethod<Uint8List>('render', {
        'view': _view,
        'revision': revision,
        'asset': widget.asset,
        'localOriginalPath': widget.localOriginalPath,
        'localAppearancePath': widget.localAppearancePath,
        'strictRemoteFiles': widget.strictRemoteFiles,
        'appearance': widget.appearance,
        'readingBounds': widget.readingBounds,
        'width': width,
        'height': height,
      });
      if (pixels == null || !mounted || revision != _revision) return;
      final decoded = Completer<ui.Image>();
      ui.decodeImageFromPixels(
          pixels, width, height, ui.PixelFormat.rgba8888, decoded.complete);
      final image = await decoded.future;
      if (!mounted || revision != _revision) {
        image.dispose();
        return;
      }
      final previous = _image;
      setState(() {
        _image = image;
        _detail = detail;
        _failed = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        previous?.dispose();
        if (!mounted || revision != _revision || _announced) return;
        _announced = true;
        widget.onFirstDraw?.call();
      });
    } catch (error) {
      debugPrint('Mushaf page could not be drawn: $error');
      // A failed sharper copy leaves the page that is already shown.
      if (mounted && revision == _revision && (_image == null || !_announced)) {
        setState(() => _failed = true);
      }
    }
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
      final image = _image;
      if (image == null) return const SizedBox.expand();
      return RawImage(
          image: image,
          width: size.width,
          height: size.height,
          // Keeps the letters in shape until the new size is drawn.
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium);
    });
  }
}
