import 'package:flutter/material.dart';

import '../../../widgets/ramadan_night.dart';
import '../../ramadan/presentation/mishkat_screen.dart';

/// The way to the Ramadan section, under a lantern that sways.
class MishkatCard extends StatelessWidget {
  const MishkatCard({super.key});

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    // A short phone keeps its room for the card of the day.
    final small = screen.width < 350 || screen.height < 700;
    return Card(
      key: const ValueKey('mishkat-card'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: RamadanNight(
        lantern: small ? 50 : 72,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const MishkatScreen())),
          child: Container(
            constraints: BoxConstraints(minHeight: small ? 64 : 84, minWidth: double.infinity),
            alignment: AlignmentDirectional.centerStart,
            padding: EdgeInsetsDirectional.only(
                start: small ? 72 : 104, end: 8, top: 4, bottom: 4),
            child: FittedBox(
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
            ),
          ),
        ),
      ),
    );
  }
}
