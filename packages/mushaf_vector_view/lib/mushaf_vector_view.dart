import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

/// Displays the original PDF-compatible Illustrator asset without editing it.
class MushafVectorView extends StatefulWidget {
  const MushafVectorView({super.key, required this.asset, this.transformation, this.appearance = 'daytime'});

  final String asset;
  final TransformationController? transformation;
  final String appearance;

  @override
  State<MushafVectorView> createState() => _MushafVectorViewState();
}

class _MushafVectorViewState extends State<MushafVectorView> {
  MethodChannel? _channel;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didUpdateWidget(covariant MushafVectorView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.appearance != widget.appearance) _notifyAppearance();
  }

  void _notifyAppearance() {
    final channel = _channel;
    if (channel == null) return;
    unawaited(channel.invokeMethod<bool>('setAppearance', widget.appearance).then((success) {
      if (success == false) debugPrint('Emerald page unavailable; using original page');
    }).catchError((Object error) {
      debugPrint('Mushaf appearance update failed: $error');
    }));
  }

  @override
  void dispose() {
    _channel = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || !Platform.isIOS) {
      return const Center(child: Text('عرض المصحف المتجهي متاح على iOS للتجربة'));
    }
    return UiKitView(
      viewType: 'mushaf_vector_view/page',
      creationParams: <String, Object>{'asset': widget.asset},
      creationParamsCodec: const StandardMessageCodec(),
      hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      onPlatformViewCreated: (id) {
        if (!mounted) return;
        _channel = MethodChannel('mushaf_vector_view/page/$id');
        _notifyAppearance();
      },
    );
  }
}
