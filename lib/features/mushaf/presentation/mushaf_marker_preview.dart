import 'package:flutter/material.dart';

import '../data/mushaf_marker_geometry.dart';

/// Opt-in experimental outline of an end-of-verse marker.
/// Does not highlight or modify Quran text.
/// Never intercepts reading gestures.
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
  });

  final int page;
  final Future<MushafMarkerGeometry> geometry;
  final int? surah;
  final int? verse;
  final Rect? readingBounds;
  final Widget child;
  /// True only after the native renderer confirms the current page is drawn.
  final bool rendererReady;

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
