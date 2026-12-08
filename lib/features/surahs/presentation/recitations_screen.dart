import 'package:flutter/material.dart';
import '../../library/presentation/juz_screen.dart';
import 'surahs_screen.dart';

class RecitationsScreen extends StatefulWidget {
  const RecitationsScreen({super.key, this.focusSearch = false});
  final bool focusSearch;
  @override
  State<RecitationsScreen> createState() => _RecitationsScreenState();
}
class _RecitationsScreenState extends State<RecitationsScreen> {
  int _tab = 0;
  @override
  void didUpdateWidget(covariant RecitationsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusSearch && !oldWidget.focusSearch) _tab = 0;
  }
  @override
  Widget build(BuildContext context) => Scaffold(body: SafeArea(child: Column(children: [
    Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 0), child: SizedBox(width: double.infinity,
      child: SegmentedButton<int>(segments: const [
        ButtonSegment(value: 0, label: Text('السور'), icon: Icon(Icons.menu_book_outlined)),
        ButtonSegment(value: 1, label: Text('الأجزاء'), icon: Icon(Icons.layers_outlined)),
      ], selected: {_tab}, onSelectionChanged: (values) {
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() => _tab = values.first);
      }))),
    Expanded(child: IndexedStack(index: _tab, children: [
      SurahsScreen(focusSearch: _tab == 0 && widget.focusSearch),
      const JuzScreen(embedded: true),
    ])),
  ])));
}
