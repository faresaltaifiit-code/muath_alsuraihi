import 'package:flutter/material.dart';

import '../../../widgets/app_design_widgets.dart';
import '../data/khatma_store.dart';

/// The page to read next. Who stopped without confirming is asked where to go
/// on from; null where they change their mind.
Future<int?> khatmaPageToRead(BuildContext context, KhatmaStore store) async {
  final session = store.readingSession;
  if (session == null) return store.nextPage;
  final resume = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AppDialog(icon: Icons.auto_stories_outlined, stacked: true,
      title: 'متابعة القراءة',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'توقفت في جلسة القراءة السابقة عند صفحة '
            '${session.currentPage}، ولم تؤكد تقدمك بعد.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(
            'أول صفحة غير مؤكدة: ${store.nextPage}',
            textAlign: TextAlign.center,
          ),
        ],
      ),
      actions: [
        FilledButton(
          key: const ValueKey('khatma_resume_session'),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text('متابعة من صفحة ${session.currentPage}'),
        ),
        TextButton(
          key: const ValueKey('khatma_restart_unconfirmed'),
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text('العودة إلى صفحة ${store.nextPage}'),
        ),
        TextButton(
          key: const ValueKey('khatma_cancel_resume'),
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('إلغاء'),
        ),
      ],
    ),
  );
  if (resume == null) return null;
  if (resume) return session.currentPage;
  await store.saveReadingSession(null);
  return store.nextPage;
}
