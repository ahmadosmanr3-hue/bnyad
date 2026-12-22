// Offline fixture for a tablet-sized window. No camera or network access.
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nutrify/models/scan_meal_draft.dart';
import 'package:nutrify/screens/scan_result_editor.dart';
import 'package:nutrify/theme/app_theme.dart';
import '../test/scan_result_editor_test.dart' show scanTestCatalog;
import 'fixtures/dolma_image.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('tablet serving, disclosure and all three writing directions', (
    tester,
  ) async {
    final catalog = await scanTestCatalog();
    final dish = catalog['k1']!;
    for (final (i, lang) in ['en', 'ar', 'ku'].indexed) {
      final d = ScanMealDraft(title: dish.getLocalizedName(lang), mode: 'dish')
        ..visualKind = 'prepared';
      d.items.add(
        ScanFoodPortion(
          dish,
          310,
          estimate: (
            amount: 310,
            low: 240,
            high: 380,
            basis: '',
            weighed: false,
          ),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: i == 0 ? AppTheme.lightTheme : AppTheme.darkTheme,
          home: ScanResultEditor(
            key: ValueKey(lang),
            draft: d,
            lang: lang,
            photo: licensedDolmaPhoto,
            simulated: true,
            foods: catalog,
            disabled: {},
            onSave: (_) async => false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (i == 0 && Platform.isAndroid) {
        await binding.convertFlutterSurfaceToImage();
      }
      await tester.pumpAndSettle();
      expect(
        MediaQuery.sizeOf(tester.element(find.byType(Scaffold))).shortestSide,
        greaterThanOrEqualTo(600),
      );
      await binding.takeScreenshot('${Platform.operatingSystem}-tablet-$lang');
      final plus = find.byKey(const ValueKey('scan-plus-0'));
      await tester.ensureVisible(plus);
      await tester.pumpAndSettle();
      await tester.tap(plus);
      await tester.pumpAndSettle();
      expect(d.items.single.amount, 320);
      expect(
        d.totals['calories'],
        closeTo(320 * dish.calories / dish.nutritionReferenceG, .0001),
      );
      final evidence = find.byKey(const ValueKey('scan-evidence'));
      await tester.ensureVisible(evidence);
      await tester.pumpAndSettle();
      await tester.tap(evidence);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
