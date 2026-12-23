import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_layout.dart';
import '../data/mushaf_appearance.dart';
import '../data/mushaf_tajweed.dart';

Future<MushafAppearance?> showMushafAppearancePicker(
        BuildContext context, MushafAppearance selected,
        {bool tajweed = false, ValueChanged<bool>? onTajweed}) =>
    showModalBottomSheet<MushafAppearance>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('مظهر المصحف', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            AppListCard(children: [
              for (final item in mushafAvailableAppearances)
                AppChoiceRow(
                  title: switch (item) {
                    MushafAppearance.system => 'تلقائي — اتباع مظهر التطبيق',
                    MushafAppearance.daytime => 'المصحف الأصلي',
                    MushafAppearance.emerald => 'الليلي',
                    MushafAppearance.black => 'الأسود',
                    MushafAppearance.white => 'الأبيض النهاري',
                    MushafAppearance.ivory => 'النهاري',
                  },
                  leading: Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: mushafNightPalettes[item]?.background ??
                          const Color(0xfff2ede1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Text('آ',
                        style: TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: AppText.card,
                            height: 1.2,
                            color: mushafNightPalettes[item]?.ink ??
                                const Color(0xff102a20))),
                  ),
                  selected: item == normalizeMushafAppearance(selected),
                  onTap: () => Navigator.pop(context, item),
                ),
            ]),
            if (onTajweed != null) ...[
              const SizedBox(height: 12),
              AppListCard(children: [
                _TajweedChoice(value: tajweed, onChanged: onTajweed),
              ]),
            ],
          ]),
        ),
      ),
    );

/// The switch, then the meaning of each colour while it is on.
class _TajweedChoice extends StatefulWidget {
  const _TajweedChoice({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  State<_TajweedChoice> createState() => _TajweedChoiceState();
}

class _TajweedChoiceState extends State<_TajweedChoice> {
  late bool _on = widget.value;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(children: [
      SwitchListTile(
        key: const ValueKey('mushaf-tajweed-switch'),
        title: const Text('تلوين التجويد'),
        subtitle: const Text('الحروف نفسها، واللون يدلّك على الحكم'),
        value: _on,
        onChanged: (value) {
          setState(() => _on = value);
          widget.onChanged(value);
        },
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.topCenter,
        child: !_on
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: LayoutBuilder(
                  builder: (context, box) => Wrap(
                    key: const ValueKey('mushaf-tajweed-legend'),
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      for (final rule in MushafTajweedRule.values)
                        SizedBox(
                          width: (box.maxWidth - 12) / 2,
                          child: Row(children: [
                            Container(
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: dark ? rule.onDark : rule.onLight,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                                child: Text(rule.label,
                                    style: const TextStyle(
                                        fontSize: AppText.body, height: 1.4))),
                          ]),
                        ),
                    ],
                  ),
                ),
              ),
      ),
    ]);
  }
}
