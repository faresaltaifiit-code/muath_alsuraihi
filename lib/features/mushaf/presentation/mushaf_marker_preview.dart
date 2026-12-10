import 'package:flutter/material.dart';

import '../data/mushaf_marker_geometry.dart';

/// Opt-in experimental outline of an end-of-verse marker.
/// Does not highlight or modify Quran text.
/// Intercepts taps only on exact marker bounds when selection is enabled.
class MushafMarkerPreview extends StatelessWidget {
  const MushafMarkerPreview({
    super.key,
    required this.page,
    required this.geometry,
    required this.surah,
    required this.verse,
    required this.child,
    this.rendererReady = false,
    this.readingBounds,
    this.onMarkerTap,
  });

  final int page;
  final Future<MushafMarkerGeometry> geometry;
  final int? surah;
  final int? verse;
  final Rect? readingBounds;
  final Widget child;
  /// True only after the native renderer confirms the current page is drawn.
  final bool rendererReady;
  /// The caller must enable interaction only for a verified rendered page.
  final ValueChanged<MushafMarker>? onMarkerTap;

  static const outlineKey = ValueKey(
    'mushaf-marker-preview-outline',
  );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<MushafMarkerGeometry>(
      future: geometry,
      builder: (context, snapshot) {
        return LayoutBuilder(
          builder: (context, constraints) {
            Rect? outline;
            final interactiveMarkers = <(MushafMarker, Rect)>[];

            if (rendererReady && onMarkerTap != null && snapshot.hasData &&
                constraints.hasBoundedWidth && constraints.hasBoundedHeight) {
              final p = snapshot.data!.pages[page];
              if (p != null) {
                for (final marker in p.markers) {
                  final rect = p.project(marker, constraints.biggest,
                      readingBounds: readingBounds);
                  if (rect != null) interactiveMarkers.add((marker, rect));
                }
              }
            }

            if (rendererReady &&
                snapshot.connectionState == ConnectionState.done &&
                snapshot.hasData &&
                surah != null &&
                verse != null &&
                constraints.hasBoundedWidth &&
                constraints.hasBoundedHeight) {
              final p = snapshot.data!.pages[page];
              final marker = p?.find(surah!, verse!);

              if (p != null && marker != null) {
                outline = p.project(
                  marker,
                  constraints.biggest,
                  readingBounds: readingBounds,
                );
              }
            }

            // Keep the renderer in the same widget position
            // while selection and geometry change.
            return Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.hardEdge,
              children: [
                child,
                for (final (marker, rect) in interactiveMarkers)
                  Positioned.fromRect(
                    rect: rect,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) {
                        final p = snapshot.data!.pages[page]!;
                        final hit = p.hitTest(
                          rect.topLeft + details.localPosition,
                          constraints.biggest,
                          readingBounds: readingBounds,
                        );
                        if (identical(hit, marker)) onMarkerTap!(marker);
                      },
                    ),
                  ),
                if (outline != null)
                  Positioned.fromRect(
                    rect: outline,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        key: outlineKey,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: const Color(0xFFB98A2E),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}
