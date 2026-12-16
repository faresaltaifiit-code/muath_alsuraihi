import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/saudi_cities.dart';
import '../../../providers/prayer_times_provider.dart';

/// The manual alternative to sharing a location.
class PrayerCityTile extends StatelessWidget {
  const PrayerCityTile({super.key, required this.prayers});
  final PrayerTimesProvider prayers;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: const Icon(Icons.location_city_rounded),
        title: const Text('اختيار المدينة'),
        subtitle: Text(prayers.usesManualCity
            ? 'المدينة المختارة: ${prayers.locationLabel}'
            : 'اختر مدينتك دون مشاركة موقعك.'),
        trailing: const Icon(Icons.chevron_right_rounded),
        enabled: !prayers.isRefreshing,
        onTap: prayers.isRefreshing
            ? null
            : () async {
                final city = await showModalBottomSheet<PrayerCity>(
                  context: context,
                  showDragHandle: true,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (_) => _PrayerCitySheet(
                    selected: prayers.usesManualCity ? prayers.locationLabel : null,
                  ),
                );
                if (city != null) unawaited(prayers.useCity(city));
              },
      );
}

class _PrayerCitySheet extends StatefulWidget {
  const _PrayerCitySheet({required this.selected});
  final String? selected;

  @override
  State<_PrayerCitySheet> createState() => _PrayerCitySheetState();
}

class _PrayerCitySheetState extends State<_PrayerCitySheet> {
  String _query = '';

  static String _normalize(String value) => value
      .trim()
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي');

  @override
  Widget build(BuildContext context) {
    final query = _normalize(_query);
    final cities = saudiCities
        .where((city) => _normalize(city.name).contains(query))
        .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: .8,
        child: Column(children: [
          Text('اختيار المدينة', style: Theme.of(context).textTheme.titleLarge),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              decoration: const InputDecoration(
                hintText: 'ابحث عن مدينتك',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          Expanded(
            child: cities.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'مدينتك ليست في القائمة. اختر أقرب مدينة إليك أو استخدم موقعك الحالي.',
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.builder(
                    itemCount: cities.length,
                    itemBuilder: (context, index) {
                      final city = cities[index];
                      return ListTile(
                        title: Text(city.name),
                        trailing: city.name == widget.selected
                            ? const Icon(Icons.check_rounded, color: AppColors.goldAccent)
                            : null,
                        onTap: () => Navigator.of(context).pop(city),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}
