import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/utils/arabic_count.dart';
import '../../../core/utils/ready_preferences.dart';
import '../../../widgets/app_design_widgets.dart';
import '../data/khatma_store.dart';

typedef _Wird = ({int start, int end, int read, int target});

/// Shown at once when the reader returns to a screen, until it is read again.
_Wird? _lastWird;

/// The portion for the first frame, before anything is read again.
_Wird? _firstWird() {
  final prefs = readyPreferences;
  return prefs == null ? _lastWird : _wirdOf(KhatmaStore.read(prefs));
}

Future<_Wird?> _readWird() async => _wirdOf(await KhatmaStore.load());

_Wird? _wirdOf(KhatmaStore store) {
  try {
    if (!store.isActive) return _lastWird = null;
    return _lastWird = (start: store.todayStart, end: store.todayEnd,
      read: store.todayRead, target: store.todayTarget);
  } finally { store.dispose(); }
}

/// Today's portion of the Khatma. While none is running, it is an invitation to
/// start one, or nothing at all when [invite] is false.
class WirdTile extends StatelessWidget {
  const WirdTile({super.key, required this.onTap, this.invite = false,
    this.margin = EdgeInsets.zero, this.half = false});
  final VoidCallback? onTap;
  final bool invite;
  final EdgeInsets margin;

  /// One of the two squares of a row on Home.
  final bool half;

  @override
  Widget build(BuildContext context) => FutureBuilder<_Wird?>(
        initialData: _firstWird(),
        future: _readWird(),
        builder: (context, snapshot) {
          final wird = snapshot.data;
          if (wird == null && !invite) return const SizedBox.shrink();
          final done = wird != null && wird.target > 0 && wird.read >= wird.target;
          if (half) {
            return SquareTile(
              low: true,
              icon: done ? Icons.check_circle_outline : Icons.bookmark_outline,
              color: AppColors.goldAccent,
              title: wird == null ? 'ختمتي' : 'ورد اليوم',
              subtitle: wird == null ? 'خطط لختم القرآن'
                  : done ? 'أتممت وردك اليوم'
                  : '${wird.read} من ${pagesCount(wird.target)}',
              progress: wird == null ? null
                  : wird.target <= 0 ? 0
                  : (wird.read / wird.target).clamp(0.0, 1.0).toDouble(),
              onTap: onTap,
            );
          }
          return Padding(
            padding: margin,
            child: wird == null
                ? _card(context, title: 'ختمتي',
                    subtitle: 'خطط لختم القرآن وتابع وردك اليومي')
                : _card(
                    context,
                    title: 'ورد اليوم',
                    subtitle: done
                        ? 'أتممت ورد اليوم، تقبّل الله منك'
                        : 'من صفحة ${wird.start} إلى ${wird.end}',
                    count: '${wird.read} من ${pagesCount(wird.target)}',
                    icon: done ? Icons.check_circle_outline : Icons.bookmark_outline,
                    progress: wird.target <= 0
                        ? 0.0
                        : (wird.read / wird.target).clamp(0.0, 1.0).toDouble(),
                  ),
          );
        },
      );

  Widget _card(BuildContext context, {
    required String title,
    required String subtitle,
    String? count,
    IconData icon = Icons.bookmark_outline,
    double? progress,
  }) {
    final small =
        Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: AppText.small);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            const PositionedDirectional(
                end: -30, bottom: -34,
                child: StarOrnament(color: AppColors.goldAccent)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Row(
                children: [
                  TintedIconTile(
                      icon: icon, color: AppColors.goldAccent, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            children: [
                              TileTitle(title),
                              if (count != null) Text(count, style: small),
                            ],
                          ),
                        ),
                        Text(subtitle, style: small),
                        if (progress != null) ...[
                          const SizedBox(height: 10),
                          TileProgressBar(
                              value: progress, color: AppColors.goldAccent),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
