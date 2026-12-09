import 'package:flutter/material.dart';
import '../data/mushaf_appearance.dart';

Future<MushafAppearance?> showMushafAppearancePicker(
        BuildContext context, MushafAppearance selected) =>
    showModalBottomSheet<MushafAppearance>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('مظهر المصحف', style: Theme.of(context).textTheme.titleLarge),
            for (final item in mushafAvailableAppearances)
              ListTile(
                title: Text(switch (item) {
                  MushafAppearance.system => 'تلقائي — اتباع مظهر التطبيق',
                  MushafAppearance.daytime => 'المصحف الأصلي',
                  MushafAppearance.emerald => 'الليلي',
                  MushafAppearance.black => 'الأسود',
                  MushafAppearance.white => 'الأبيض النهاري',
                  MushafAppearance.ivory => 'النهاري',
                }),
                leading: CircleAvatar(
                  backgroundColor: mushafNightPalettes[item]?.background ??
                      const Color(0xfff2ede1),
                  child: Text('آ',
                      style: TextStyle(
                          color: mushafNightPalettes[item]?.ink ??
                              const Color(0xff102a20))),
                ),
                trailing: item == normalizeMushafAppearance(selected)
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.pop(context, item),
              ),
          ]),
        ),
      ),
    );
