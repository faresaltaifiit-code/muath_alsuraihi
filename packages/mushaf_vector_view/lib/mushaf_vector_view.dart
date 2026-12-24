import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'live_pages.dart';
import 'page_motion.dart';
import 'page_picture.dart';

/// Displays the original PDF-compatible Illustrator asset without editing it.
class MushafVectorView extends StatefulWidget {
  const MushafVectorView(
      {super.key,
      required this.asset,
      this.transformation,
      this.appearance = 'daytime',
      this.readingBounds,
      this.lineCuts,
      this.frameSides,
      this.tajweed = false,
      this.localOriginalPath,
      this.localAppearancePath,
      this.strictRemoteFiles = false,
      this.onFirstDraw});

  final String asset;
  final String? localOriginalPath;
  final String? localAppearancePath;
  final bool strictRemoteFiles;
  final TransformationController? transformation;
  final String appearance;
  final Rect? readingBounds;

  /// Where the lines can move apart to fill a tall screen, as `x, y` pairs in
  /// PDF points from the top left of the page. Used with [readingBounds] only.
  final List<List<double>>? lineCuts;

  /// The inner edges of the page frame, left then right. Negative on a side
  /// without it. The frame is drawn on between the lines.
  final List<double>? frameSides;

  /// Shows the tajweed colours on the letters.
  final bool tajweed;
  final VoidCallback? onFirstDraw;

  /// Told by the reader while its pages are being turned or scrolled.
  static set moving(bool value) => mushafPagesMoving.value = value;

  /// Draws a page that is open in another fit, before it is shown that way.
  /// Null when the page is not open, so there is nothing to wait for.
  static Future<void>? prepare(String asset,
          {required Rect? readingBounds, required Size size}) =>
      livePages[asset]?.call(encodeBounds(readingBounds), size);

  /// Whether the pages are drawn below everything of the app, where no colour
  /// can pass behind their letters.
  static bool get belowApp => _MushafVectorViewState._native;

  static List<double>? encodeBounds(Rect? bounds) => bounds == null
      ? null
      : [bounds.left, bounds.top, bounds.right, bounds.bottom];

  @override
  State<MushafVectorView> createState() => _MushafVectorViewState();
}

class _MushafVectorViewState extends State<MushafVectorView> {
  /// Set when this iPhone could not make page pictures. The page is then shown
  /// by its own iOS view, as in earlier versions.
  static bool _useNativeView = false;
  static bool get _native => !kIsWeb && Platform.isIOS && _useNativeView;

  MethodChannel? _channel;

  @override
  void initState() {
    super.initState();
    if (_native) addLivePage(widget.asset, _prepareLook);
  }

  void _pictureUnavailable() {
    _useNativeView = true;
    addLivePage(widget.asset, _prepareLook);
    setState(() {});
  }

  Future<void> _prepareLook(List<double>? bounds, Size size) async {
    final zoom = widget.transformation?.value;
    try {
      await _channel?.invokeMethod<void>('prepareLook', <String, Object?>{
        'readingBounds': bounds,
        'viewSize': <double>[size.width, size.height],
        // The earlier look fades out from where the reader left it.
        if (zoom != null)
          'zoom': <double>[
            zoom.entry(0, 0),
            zoom.entry(0, 3),
            zoom.entry(1, 3)
          ],
      });
    } catch (error) {
      debugPrint('Mushaf look could not be prepared: $error');
    }
  }

  @override
  void didUpdateWidget(covariant MushafVectorView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.asset != widget.asset && _native) {
      removeLivePage(oldWidget.asset, _prepareLook);
      addLivePage(widget.asset, _prepareLook);
    }
    if (oldWidget.appearance != widget.appearance) _notifyAppearance();
    if (oldWidget.readingBounds != widget.readingBounds) _notifyBounds();
    if (oldWidget.tajweed != widget.tajweed) _notifyTajweed();
  }

  void _notifyTajweed() {
    final channel = _channel;
    if (channel == null) return;
    unawaited(channel
        .invokeMethod<void>('setTajweed', widget.tajweed)
        .catchError((Object error) {
      debugPrint('Mushaf tajweed update failed: $error');
    }));
  }

  void _notifyBounds() {
    final channel = _channel;
    if (channel == null) return;
    unawaited(channel
        .invokeMethod<void>('setReadingBounds',
            MushafVectorView.encodeBounds(widget.readingBounds))
        .catchError((Object error) {
      debugPrint('Mushaf reading bounds update failed: $error');
    }));
  }

  void _notifyAppearance() {
    final channel = _channel;
    if (channel == null) return;
    unawaited(channel
        .invokeMethod<bool>('setAppearance', widget.appearance)
        .then((success) {
      if (success == false)
        debugPrint('Requested Mushaf appearance unavailable or superseded');
    }).catchError((Object error) {
      debugPrint('Mushaf appearance update failed: $error');
    }));
  }

  @override
  void dispose() {
    removeLivePage(widget.asset, _prepareLook);
    _channel?.setMethodCallHandler(null);
    _channel = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb && (Platform.isAndroid || (Platform.isIOS && !_native))) {
      return MushafPagePicture(
          asset: widget.asset,
          localOriginalPath: widget.localOriginalPath,
          localAppearancePath: widget.localAppearancePath,
          strictRemoteFiles: widget.strictRemoteFiles,
          appearance: widget.appearance,
          readingBounds: MushafVectorView.encodeBounds(widget.readingBounds),
          lineCuts: widget.lineCuts,
          frameSides: widget.frameSides,
          tajweed: widget.tajweed,
          transformation: widget.transformation,
          onFirstDraw: widget.onFirstDraw,
          onUnavailable: Platform.isIOS ? _pictureUnavailable : null);
    }
    if (kIsWeb || !Platform.isIOS) {
      return const Center(
          child: Text('عرض المصحف المتجهي متاح على iOS للتجربة'));
    }
    return LayoutBuilder(
        builder: (context, constraints) => _iosPage(constraints.biggest));
  }

  Widget _iosPage(Size size) {
    final initialAppearance = widget.appearance;
    final initialBounds = widget.readingBounds;
    final initialTajweed = widget.tajweed;
    return UiKitView(
      viewType: 'mushaf_vector_view/page',
      creationParams: <String, Object?>{
        'asset': widget.asset,
        'localOriginalPath': widget.localOriginalPath,
        'localAppearancePath': widget.localAppearancePath,
        'strictRemoteFiles': widget.strictRemoteFiles,
        'appearance': initialAppearance,
        'readingBounds': MushafVectorView.encodeBounds(initialBounds),
        'lineCuts': widget.lineCuts,
        'frameSides': widget.frameSides,
        'tajweed': initialTajweed,
        // A nearby page is drawn before it appears, when iOS has no size yet.
        if (size.isFinite) 'viewSize': <double>[size.width, size.height],
      },
      creationParamsCodec: const StandardMessageCodec(),
      hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      onPlatformViewCreated: (id) {
        if (!mounted) return;
        _channel = MethodChannel('mushaf_vector_view/page/$id');
        _channel!.setMethodCallHandler((call) async {
          if (call.method == 'firstDraw' && mounted) widget.onFirstDraw?.call();
        });
        if (widget.onFirstDraw != null) {
          unawaited(_channel!.invokeMethod<void>('requestFirstDraw'));
        }
        if (widget.appearance != initialAppearance) _notifyAppearance();
        if (widget.readingBounds != initialBounds) _notifyBounds();
        if (widget.tajweed != initialTajweed) _notifyTajweed();
      },
    );
  }
}
