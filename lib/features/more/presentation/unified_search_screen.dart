import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/models/surah_model.dart';
import '../../../providers/player_provider.dart';
import '../../../providers/recitations_provider.dart';
import '../../../widgets/app_design_widgets.dart';
import '../../player/presentation/player_screen.dart';

class UnifiedSearchScreen extends StatefulWidget {
  const UnifiedSearchScreen({super.key});

  @override
  State<UnifiedSearchScreen> createState() => _UnifiedSearchScreenState();
}

class _UnifiedSearchScreenState extends State<UnifiedSearchScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final recitations = context.watch<RecitationsProvider>();
    final surahs = _matching(recitations.surahs);
    return Scaffold(
      appBar: AppBar(title: const Text('البحث')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          TextField(
            autofocus: true,
            onChanged: (value) => setState(() => _query = value),
            decoration: const InputDecoration(
              hintText: 'ابحث باسم السورة أو رقمها',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: surahs.isEmpty
                ? const Center(child: Text('لا توجد نتائج مطابقة'))
                : ListView.builder(
                    itemCount: surahs.length,
                    itemBuilder: (_, index) =>
                        _ResultRow(item: surahs[index], items: surahs),
                  ),
          ),
        ]),
      ),
    );
  }

  List<SurahModel> _matching(List<SurahModel> items) {
    final query = _normalize(_query);
    if (query.isEmpty) return items;
    return items
        .where((item) =>
            _normalize(item.name).contains(query) ||
            '${item.number}'.contains(query))
        .toList();
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.item, required this.items});
  final SurahModel item;
  final List<SurahModel> items;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: TintedIconTile(
          icon: Icons.menu_book_outlined,
          color: Theme.of(context).colorScheme.primary,
        ),
        title: Text('سورة ${item.displayName}',
            maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('السورة ${item.number} · ${item.durationText}'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () async {
          await context.read<PlayerProvider>().playPlaylist(
                items,
                initialSurah: item,
              );
          if (!context.mounted) return;
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => PlayerScreen(surah: item),
          ));
        },
      );
}

String _normalize(String value) => value
    .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
    .replaceAll(RegExp(r'[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ؤ', 'و')
    .replaceAll('ئ', 'ي')
    .trim();
