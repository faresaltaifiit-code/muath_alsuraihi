import 'package:flutter_test/flutter_test.dart';
import 'package:muath_alsuraihi/features/mushaf/presentation/professional_mushaf_screen.dart';

/// Brings the tools back over the page, as a reader does with a tap. They go
/// away when a page is turned.
Future<void> showMushafTools(WidgetTester tester) async {
  if (find.byTooltip('فواصل المصحف').evaluate().isNotEmpty) return;
  await tester.tapAt(tester.getCenter(find.byType(ProfessionalMushafScreen)));
  await tester.pumpAndSettle();
}
