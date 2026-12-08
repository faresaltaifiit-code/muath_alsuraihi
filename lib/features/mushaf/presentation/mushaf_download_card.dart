import 'package:flutter/material.dart';
import '../data/mushaf_download_controller.dart';
import '../data/mushaf_remote_store.dart';

class MushafDownloadCard extends StatefulWidget {
  const MushafDownloadCard({super.key, this.management = false, this.controller});
  final bool management;
  final MushafDownloadController? controller;
  @override
  State<MushafDownloadCard> createState() => _MushafDownloadCardState();
}
class _MushafDownloadCardState extends State<MushafDownloadCard> {
  late final MushafDownloadController model = widget.controller ?? MushafDownloadController.instance;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) model.refresh();
    });
  }
  String _mb(int bytes) => '${(bytes / 1000000).toStringAsFixed(1)} MB';
  Future<void> _confirmDelete() async {
    final approved = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('حذف المصحف المحمّل؟'),
      content: const Text('سيُحذف التحميل الكامل فقط. يمكنك القراءة عبر الإنترنت، ولن تُحذف العلامات أو الختمة.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف'))],
    ));
    if (approved == true) await model.removeDownload();
  }
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: model, builder: (context, child) {
    final theme = Theme.of(context);
    return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Icon(model.complete ? Icons.check_circle_outline : Icons.download_outlined,
          color: theme.colorScheme.primary), const SizedBox(width: 12), Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(model.complete ? 'المصحف محمّل بالكامل' : 'تحميل المصحف كاملًا', style: theme.textTheme.titleMedium),
              Text(model.complete ? 'يمكنك الآن قراءة المصحف دون اتصال بالإنترنت.' :
                'حمّل المصحف لتتمكن من القراءة دون اتصال بالإنترنت في أي وقت.'),
              Text('604 صفحات · ${_mb(MushafRemoteStore.totalBytes)}', style: theme.textTheme.bodySmall),
            ]))]),
        if (!model.ready && model.busy && !model.downloading) ...[
          const SizedBox(height: 12), const LinearProgressIndicator(), const Text('جار التحقق من الملفات المحمّلة…'),
        ],
        if (model.downloading || (model.completed > 0 && !model.complete)) ...[
          const SizedBox(height: 12), LinearProgressIndicator(value: model.progress),
          Text('${model.completed} / 604 صفحات · ${(model.progress * 100).floor()}٪'),
          if (model.stopping) const Text('جار إيقاف التحميل بعد اكتمال الصفحة الحالية…'),
        ],
        if (model.error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(model.error!, style: TextStyle(color: theme.colorScheme.error))),
        if (widget.management) ...[
          const Divider(),
          const Text('Build 225 - Reading diagnostics'),
          ValueListenableBuilder<List<String>>(
            valueListenable: MushafRemoteStore.instance.readingDiagnostics,
            builder: (context, events, child) => Text(
              events.isEmpty ? 'No reading events' : events.join('\\n'),
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 12),
            ),
          ),

          const Divider(), Text('مساحة التحميل الكامل: ${model.ready ? _mb(model.permanentBytes) : "جار الحساب"}'),
          Text('مساحة القراءة المؤقتة: ${model.ready ? _mb(model.temporaryBytes) : "جار الحساب"}'),
        ],
        if (!model.complete) ...[
          const SizedBox(height: 12), FilledButton(
            onPressed: model.downloading ? (model.stopping ? null : model.pause) : model.busy ? null : model.downloadAll,
            child: Text(model.downloading ? 'إيقاف التحميل مؤقتًا' : model.completed > 0 ? 'استكمال التحميل' : 'تحميل المصحف')),
          const Text('أبقِ التطبيق مفتوحًا أثناء التحميل. يمكنك استكماله لاحقًا.'),
        ] else if (!widget.management) const Text('لإدارة التحميل، انتقل إلى المزيد.'),
        if (widget.management && model.permanentBytes > 0) TextButton.icon(
          onPressed: model.busy ? null : _confirmDelete, icon: const Icon(Icons.delete_outline), label: const Text('حذف المصحف المحمّل')),
        if (widget.management) TextButton(onPressed: model.busy ? null : model.refresh, child: const Text('تحديث المساحة')),
      ],
    )));
  });
}
