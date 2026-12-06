import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

/// Displays the original PDF-compatible Illustrator asset without editing it.
class MushafVectorView extends StatelessWidget {
  const MushafVectorView({super.key, required this.asset});

  final String asset;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || !Platform.isIOS) {
      return const Center(child: Text('عرض المصحف المتجهي متاح على iOS للتجربة'));
    }
    return UiKitView(
      viewType: 'mushaf_vector_view/page',
      creationParams: <String, Object>{'asset': asset},
      creationParamsCodec: const StandardMessageCodec(),
      hitTestBehavior: PlatformViewHitTestBehavior.transparent,
    );
  }
}
