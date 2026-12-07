import 'dart:ui';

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
