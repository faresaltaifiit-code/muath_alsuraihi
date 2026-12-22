import 'package:flutter/material.dart';
import '../../../widgets/app_layout.dart';

import '../data/mushaf_download_controller.dart';
import '../data/mushaf_remote_store.dart';

class MushafDownloadCard extends StatefulWidget {
  const MushafDownloadCard({
    super.key,
    this.management = false,
    this.controller,
  });

  final bool management;
  final MushafDownloadController? controller;

  @override
  State<MushafDownloadCard> createState() => _MushafDownloadCardState();
}

class _MushafDownloadCardState extends State<MushafDownloadCard> {
  static const _showReadingDiagnostics =
      bool.fromEnvironment('MUSHAF_READING_DIAGNOSTICS');

  late final MushafDownloadController model =
      widget.controller ?? MushafDownloadController.instance;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) model.refresh();
    });
  }

  String _mb(int bytes) => '\u2066${(bytes / 1000000).toStringAsFixed(1)} MB\u2069';

  Future<void> _confirmDelete() async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(icon: Icons.delete_outline_rounded,
        title: 'حذف المصحف المحمّل؟',
        content: const Text(
          'سيُحذف التحميل الدائم للمصحف. '
          'يمكنك القراءة عبر الإنترنت، ولن تُحذف العلامات '
          'أو آخر موضع للقراءة أو الختمة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (approved == true) await model.removeDownload();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: model,
        builder: (context, child) {
          final theme = Theme.of(context);

          final includesAppearances = model.includesAppearances;

          final remaining = (model.totalBytes - model.verifiedBytes)
              .clamp(0, model.totalBytes)
              .toInt();

          final hasProgress = model.verifiedBytes > 0;

          final description = model.complete
              ? includesAppearances
                  ? 'تم التحقق من حفظ المصحف كاملًا بجميع مظاهره الثلاثة على جهازك.'
                  : 'تم التحقق من حفظ الصفحات الأصلية الـ604 على جهازك.'
              : includesAppearances
                  ? 'حمّل المصحف بمظاهره للقراءة دون إنترنت.'
                  : 'حمّل صفحات المصحف الأصلية للقراءة دون اتصال بالإنترنت.';

          final buttonLabel = model.downloading
              ? 'إيقاف التحميل مؤقتًا'
              : hasProgress
                  ? 'استكمال التحميل'
                  : includesAppearances
                      ? 'تحميل المصحف كاملًا'
                      : 'تحميل المصحف';

          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        model.complete
                            ? Icons.check_circle_outline
                            : Icons.download_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              model.complete
                                  ? 'صفحات المصحف محمّلة'
                                  : 'القرآن معك أينما كنت',
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(description),
                            const SizedBox(height: 8),
                            Text(
                              includesAppearances
                                  ? '604 صفحات · 3 مظاهر · ${_mb(model.totalBytes)}'
                                  : '604 صفحات · ${_mb(model.totalBytes)}',
                              style: theme.textTheme.bodySmall,
                            ),
                            if (model.ready && !model.complete && (widget.management || hasProgress))
                              Text(
                                'الحجم المتبقي: ${_mb(remaining)}',
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (!model.ready && model.busy && !model.downloading) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(),
                    const Text('جار التحقق من الملفات المحمّلة…'),
                  ],
                  if (model.downloading ||
                      (model.ready && hasProgress && !model.complete)) ...[
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: model.progress.clamp(0.0, 1.0).toDouble(),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      includesAppearances
                          ? 'اكتمل ${(model.progress * 100).floor()}٪ من الحجم الإجمالي'
                          : '${model.completed} / 604 صفحات · ${(model.progress * 100).floor()}٪',
                    ),
                    if (includesAppearances && widget.management) ...[
                      Text(
                        'الصفحات الأصلية: ${model.originalCompleted} / 604',
                        style: theme.textTheme.bodySmall,
                      ),
                      Text(
                        'ملفات المظاهر: ${model.appearanceCompleted} / ${model.appearanceTotal}',
                        style: theme.textTheme.bodySmall,
                      ),
                      Text(
                        'الصفحات المكتملة بجميع المظاهر: ${model.completed} / 604',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    if (model.stopping)
                      const Text(
                        'جار إيقاف التحميل بعد اكتمال الملف الحالي…',
                      ),
                  ],
                  if (model.error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        model.error!,
                        style: TextStyle(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                  if (widget.management && _showReadingDiagnostics) ...[
                    const Divider(),
                    const Text('Internal reading diagnostics'),
                    ValueListenableBuilder<List<String>>(
                      valueListenable:
                          MushafRemoteStore.instance.readingDiagnostics,
                      builder: (context, events, child) => Text(
                        events.isEmpty
                            ? 'No reading events'
                            : events.join('\n'),
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                  if (widget.management) ...[
                    const Divider(),
                    Text(
                      'مساحة التحميل الكامل: ${model.ready ? _mb(model.permanentBytes) : "جار الحساب"}',
                    ),
                    Text(
                      'مساحة القراءة المؤقتة: ${model.ready ? _mb(model.temporaryBytes) : "جار الحساب"}',
                    ),
                  ],
                  if (!model.complete) ...[
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: model.downloading
                          ? (model.stopping ? null : model.pause)
                          : model.busy
                              ? null
                              : model.downloadAll,
                      child: Text(buttonLabel),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'أبقِ التطبيق مفتوحًا أثناء التحميل. يمكنك استكماله لاحقًا.',
                    ),
                  ] else if (!widget.management)
                    const Text('لإدارة التحميل، انتقل إلى المزيد.'),
                  if (widget.management && model.permanentBytes > 0)
                    TextButton.icon(
                      onPressed: model.busy ? null : _confirmDelete,
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('حذف المصحف المحمّل'),
                    ),
                  if (widget.management)
                    TextButton(
                      onPressed: model.busy ? null : model.refresh,
                      child: const Text('تحديث المساحة'),
                    ),
                ],
              ),
            ),
          );
        },
      );
}
