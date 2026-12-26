import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/ramadan_night.dart';
import '../../ramadan/data/ramadan_count.dart';
import '../../ramadan/presentation/mishkat_screen.dart';

/// The way to the Ramadan section, under a lantern that sways, and how long it
/// is to Ramadan.
class MishkatCard extends StatelessWidget {
  const MishkatCard({super.key, this.count, this.height = 82});

  /// The least height of the card.
  final double height;

  /// The days to Ramadan, at the other end of the card.
  final RamadanCount? count;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 350;
    final small = height < 74;
    return Card(
      key: const ValueKey('mishkat-card'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: RamadanNight(
        lantern: small || narrow ? 50 : 60,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const MishkatScreen())),
          child: Container(
            constraints: BoxConstraints(minHeight: height, minWidth: double.infinity),
            alignment: AlignmentDirectional.centerStart,
            padding: EdgeInsetsDirectional.only(
                start: small || narrow ? 72 : 86, end: small || narrow ? 10 : 16, top: 4, bottom: 4),
            child: Row(children: [
              Expanded(child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('مِشكاة رمضان', softWrap: false,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontSize: small ? 21 : 24, height: small ? 1.35 : null, color: const Color(0xFFFFF0C9))),
                    ShiningWord('قريبًا', size: small ? 16 : 18),
                  ],
                ),
              )),
              if (count case final count?) ...[
                Container(
                  width: 1,
                  height: small ? 38 : 52,
                  margin: EdgeInsets.symmetric(horizontal: small ? 8 : 14),
                  color: AppColors.softGold.withValues(alpha: .3),
                ),
                Flexible(child: _Count(count, small: small)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.count, {required this.small});
  final RamadanCount count;
  final bool small;

  @override
  Widget build(BuildContext context) => Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(count.over, softWrap: false, style: const TextStyle(
                fontSize: AppText.small, height: 1.35, color: AppColors.softGold)),
            Text.rich(
              TextSpan(children: [
                if (count.number.isNotEmpty)
                  TextSpan(text: '${count.number} ', style: TextStyle(fontSize: small ? 25 : 34)),
                TextSpan(text: count.noun, style: TextStyle(fontSize: small ? 15 : 18)),
              ]),
              softWrap: false,
              style: const TextStyle(height: 1.25, fontWeight: FontWeight.w700,
                  color: Color(0xFFFFF0C9)),
            ),
          ]),
        ),
      );
}
