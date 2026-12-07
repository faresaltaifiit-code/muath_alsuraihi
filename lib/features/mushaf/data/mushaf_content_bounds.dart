import 'dart:ui';
import 'dart:math' as math;

/// PDF-space bounds of Quran Text and Aya No. form XObjects, expanded by
/// eight PDF points for diacritics and verse ornaments. Y is PDF-space.
/// The separate ArtBox bounds match the native renderer's 2-point margin.
const mushafContentBounds = <int, Rect>{
  1: Rect.fromLTRB(103.314, 193.481, 279.662, 414.886),
  2: Rect.fromLTRB(103.138, 193.133, 279.363, 415.076),
  3: Rect.fromLTRB(37.4478, 66.0264, 298.86, 481.504),
  4: Rect.fromLTRB(83.5156, 64.3281, 345.65, 481.899),
};
const mushafArtBounds = <int, Rect>{
  1: Rect.fromLTRB(83.1103, 121.925, 299.567, 425.161),
  2: Rect.fromLTRB(83.1101, 121.925, 299.567, 425.161),
  3: Rect.fromLTRB(19.4805, 31.1826, 316.709, 520.176),
  4: Rect.fromLTRB(65.9683, 31.1826, 363.197, 520.176),
};

/// Mirrors the native renderer: ArtBox fit into the viewport, PDF Y flipped.
class MushafPageGeometry {
  MushafPageGeometry(int page, this.viewport)
      : art = mushafArtBounds[page]!, content = mushafContentBounds[page]!;

  final Size viewport;
  final Rect art;
  final Rect content;

  double get fit => math.min(viewport.width / art.width, viewport.height / art.height);
  Rect get renderedArt => Rect.fromLTWH(
      (viewport.width - art.width * fit) / 2,
      (viewport.height - art.height * fit) / 2,
      art.width * fit, art.height * fit);
  Rect get renderedContent => Rect.fromLTRB(
      renderedArt.left + (content.left - art.left) * fit,
      renderedArt.top + (art.bottom - content.bottom) * fit,
      renderedArt.left + (content.right - art.left) * fit,
      renderedArt.top + (art.bottom - content.top) * fit);

  double get contentFitZoom =>
      (math.max(1.0, viewport.width - 2) / renderedContent.width).clamp(1.0, 3.0);

  /// Fit the complete text in both dimensions without cropping diacritics.
  double get immersiveZoom => math.min(contentFitZoom,
      math.max(1.0, viewport.height - 2) / renderedContent.height).clamp(1.0, 3.0);

  /// Translation that centers the complete content after scaling.
  Offset immersiveOffset(double zoom) => Offset(
      viewport.width / 2 - renderedContent.center.dx * zoom,
      viewport.height / 2 - renderedContent.center.dy * zoom);

  double keepContentHorizontallyVisible(double zoom, double x) {
    final lower = math.max(viewport.width * (1 - zoom), -renderedContent.left * zoom);
    final upper = math.min(0.0, viewport.width - renderedContent.right * zoom);
    return lower <= upper ? x.clamp(lower, upper) : x;
  }

  /// Keep the entire original page reachable, including header and page number.
  double constrainPageY(double zoom, double y) {
    final a = -renderedArt.top * zoom;
    final b = viewport.height - renderedArt.bottom * zoom;
    final lower = math.max(viewport.height * (1 - zoom), math.min(a, b));
    final upper = math.min(0.0, math.max(a, b));
    return lower <= upper ? y.clamp(lower, upper) : y.clamp(viewport.height * (1 - zoom), 0.0);
  }

  double centerContentY(double zoom) =>
      constrainPageY(zoom, viewport.height / 2 - renderedContent.center.dy * zoom);

  /// Start at the first line if the content is taller than the viewport.
  double preferredContentY(double zoom) => renderedContent.height * zoom > viewport.height
      ? constrainPageY(zoom, -renderedContent.top * zoom)
      : centerContentY(zoom);
}
