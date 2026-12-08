import 'dart:io';
import 'package:flutter/material.dart';
import 'package:mushaf_vector_view/mushaf_vector_view.dart';
import '../data/mushaf_remote_store.dart';

/// Opt-in pilot. Keeps the existing native renderer, reading bounds and appearance.
class MushafRemotePage extends StatefulWidget {
  const MushafRemotePage({super.key, required this.page, required this.appearance,
    this.transformation, this.readingBounds});
  final int page;
  final String appearance;
  final TransformationController? transformation;
  final Rect? readingBounds;
  @override
  State<MushafRemotePage> createState() => _MushafRemotePageState();
}
class _MushafRemotePageState extends State<MushafRemotePage> {
  late Future<File> _file;
  @override
  void initState() { super.initState(); _load(); }
  void _load() { _file = MushafRemoteStore.instance.pageFile(widget.page); }
  @override
  void didUpdateWidget(covariant MushafRemotePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page) _load();
  }
  @override
  Widget build(BuildContext context) => FutureBuilder<File>(future: _file,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError || !snapshot.hasData) {
        return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('تعذّر تحميل الصفحة. تحقق من الاتصال وحاول مجددًا.'),
          TextButton(onPressed: () => setState(_load), child: const Text('إعادة المحاولة')),
        ]));
      }
      return MushafVectorView(key: ValueKey(snapshot.data!.path),
        asset: 'assets/mushaf-vector/${MushafRemoteStore.fileName(widget.page)}',
        localOriginalPath: snapshot.data!.path, appearance: widget.appearance,
        transformation: widget.transformation, readingBounds: widget.readingBounds);
    });
}
