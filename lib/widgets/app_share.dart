import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'app_layout.dart';

/// The phone's own list for sharing or copying: the only way to share from any
/// page. [button] is what was pressed; an iPhone shows nothing at all unless it
/// is told where on the screen the list comes from.
Future<bool> shareFrom(BuildContext button, {String? text, String? image}) async {
  assert((text == null) != (image == null));
  final origin = _placeOf(button);
  try {
    image == null
        ? await Share.share(text!, sharePositionOrigin: origin)
        : await Share.shareXFiles([XFile(image)], sharePositionOrigin: origin);
    return true;
  } catch (_) {
    if (button.mounted) {
      showAppMessage(button, 'تعذّرت المشاركة الآن. حاول مرة أخرى.');
    }
    return false;
  }
}

/// The part of the button that is on the screen, or the middle of the screen.
Rect _placeOf(BuildContext button) {
  final ui.FlutterView view = View.of(button);
  final screen = Offset.zero & view.physicalSize / view.devicePixelRatio;
  final box = button.findRenderObject();
  if (box is RenderBox && box.hasSize) {
    final seen =
        (box.localToGlobal(Offset.zero) & box.size).intersect(screen);
    if (seen.width >= 1 && seen.height >= 1) return seen;
  }
  return Rect.fromCenter(center: screen.center, width: 2, height: 2);
}
