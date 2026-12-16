import 'package:flutter/widgets.dart';

/// Draws another look of a page that is open, without showing it yet.
typedef PrepareLook = Future<void> Function(List<double>? bounds, Size size);

/// The pages that are open now, by asset.
final Map<String, PrepareLook> livePages = {};

void addLivePage(String asset, PrepareLook prepare) =>
    livePages[asset] = prepare;

void removeLivePage(String asset, PrepareLook prepare) {
  if (livePages[asset] == prepare) livePages.remove(asset);
}
