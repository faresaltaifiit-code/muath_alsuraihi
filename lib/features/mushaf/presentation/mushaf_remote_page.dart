import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:mushaf_vector_view/mushaf_vector_view.dart';
import '../data/mushaf_remote_store.dart';
import '../data/mushaf_remote_appearance_store.dart';

/// Opt-in pilot. Keeps the existing native renderer, reading bounds and appearance.
class MushafRemotePage extends StatefulWidget {
  const MushafRemotePage(
      {super.key,
      required this.page,
      required this.appearance,
      this.transformation,
      this.readingBounds,
      this.lineCuts,
      this.frameSides,
      this.tajweed = false,
      this.onFirstDraw});
  final int page;
  final String appearance;
  final TransformationController? transformation;
  final Rect? readingBounds;
  final List<List<double>>? lineCuts;
  final List<double>? frameSides;
  final bool tajweed;
  final VoidCallback? onFirstDraw;
  @override
  State<MushafRemotePage> createState() => _MushafRemotePageState();
}

class _MushafRemotePageState extends State<MushafRemotePage> {
  static const _remoteAppearances =
      bool.fromEnvironment('MUSHAF_REMOTE_APPEARANCES');

  late Future<(File, File?)> _file;

  /// Set when the files need no waiting, so no empty frame is shown.
  (File, File?)? _ready;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final page = widget.page;
    final appearance = widget.appearance;

    final ready = _ready = _readyFiles(page, appearance);
    _file = ready != null
        ? Future.value(ready)
        : _loadFiles(page, appearance);
  }

  (File, File?)? _readyFiles(int page, String appearance) {
    final original = MushafRemoteStore.instance.readyFile(page);
    if (original == null) return null;
    if (!_remoteAppearances || appearance == 'daytime') return (original, null);
    final colors =
        MushafRemoteAppearanceStore.instance.readyFile(page, appearance);
    return colors == null ? null : (original, colors);
  }

  Future<(File, File?)> _loadFiles(
    int page,
    String appearance,
  ) async {
    final original = MushafRemoteStore.instance.pageFile(page);

    if (!_remoteAppearances || appearance == 'daytime') {
      return (await original, null);
    }

    final files = await Future.wait<File>([
      original,
      MushafRemoteAppearanceStore.instance.pageFile(
        page,
        appearance,
      ),
    ]);

    return (files[0], files[1]);
  }

  @override
  void didUpdateWidget(covariant MushafRemotePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page ||
        (_remoteAppearances && oldWidget.appearance != widget.appearance)) {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<(File, File?)>(
      future: _file,
      builder: (context, snapshot) {
        final waiting = snapshot.connectionState != ConnectionState.done;
        if (waiting && _ready == null) return const MushafPageWaiting();
        if (!waiting && (snapshot.hasError || !snapshot.hasData)) {
          return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('تعذّر تحميل الصفحة. تحقق من الاتصال وحاول مجددًا.'),
            TextButton(
                onPressed: () => setState(_load),
                child: const Text('إعادة المحاولة')),
          ]));
        }
        final files = waiting ? _ready! : snapshot.data!;

        return MushafVectorView(
            key: ValueKey(_remoteAppearances
                ? '${files.$1.path}:${widget.appearance}'
                : files.$1.path),
            asset:
                'assets/mushaf-vector/${MushafRemoteStore.fileName(widget.page)}',
            localOriginalPath: files.$1.path,
            localAppearancePath: files.$2?.path,
            strictRemoteFiles: _remoteAppearances,
            onFirstDraw: widget.onFirstDraw,
            appearance: widget.appearance,
            transformation: widget.transformation,
            readingBounds: widget.readingBounds,
            lineCuts: widget.lineCuts,
            frameSides: widget.frameSides,
            tajweed: widget.tajweed);
      });
}

/// Plain paper while a page opens. The indicator is only for a slow download.
class MushafPageWaiting extends StatefulWidget {
  const MushafPageWaiting({super.key});
  @override
  State<MushafPageWaiting> createState() => _MushafPageWaitingState();
}

class _MushafPageWaitingState extends State<MushafPageWaiting> {
  bool _slow = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _slow
      ? const Center(child: CircularProgressIndicator())
      : const SizedBox.expand();
}
