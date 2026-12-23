import 'package:nutrify/theme/app_theme.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:nutrify/models/food_item.dart';
import 'package:nutrify/models/scan_meal_draft.dart';
import 'package:nutrify/screens/meal_camera.dart';
import 'package:nutrify/screens/scan_result_editor.dart';
import 'scan_result_editor_test.dart' show scanTestCatalog;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, FoodItem> foods;
  setUpAll(() async {
    foods = await scanTestCatalog();
  });
  const labels = {
    'en': 'Rice and chicken',
    'ar': 'أرز ودجاج',
    'ku': 'برنج و مریشک',
  };
  Map<String, dynamic> fixture({String other = 'p1', bool partial = false}) {
    final rows = [
      ScanFoodPortion(foods['g2']!, 450),
      ScanFoodPortion(foods[other]!, 150),
    ];
    return {
      'names': labels,
      'visual_review': {
        'kind': 'separate',
        'observations': [
          for (final row in rows)
            {
              'catalogId': row.food.id,
              'confidence': 'supported',
              'names': labels,
              'evidence': labels,
            },
        ],
        'preview': {
          'mode': 'components',
          'partial': partial,
          'items': [
            for (final row in rows)
              {
                ...row.toRequest(),
                'low': row.amount! * .75,
                'high': row.amount! * 1.25,
                'scale': 'approximate',
                'basis': labels,
                'nutrition': row.totals,
              },
          ],
        },
      },
    };
  }

  ScanMealDraft parse(
    Map<String, dynamic> m, {
    Set<String> disabled = const {},
  }) => ScanMealDraft.fromScan(m, foods, disabled, 'ku');
  for (final (lang, width, height) in [
    ('en', 320.0, 640.0),
    ('ar', 375.0, 812.0),
    ('ku', 390.0, 844.0),
  ]) {
    testWidgets(
      'initial estimate, uncertainty and all totals visible in $lang',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width, height);
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final food = foods['k2_chicken']!;
        final draft =
            ScanMealDraft(title: food.getLocalizedName(lang), mode: 'dish')
              ..visualKind = 'prepared'
              ..items.add(
                ScanFoodPortion(
                  food,
                  450,
                  estimate: (
                    amount: 450,
                    low: 350,
                    high: 550,
                    basis: '',
                    weighed: false,
                  ),
                ),
              );
        await t.pumpWidget(
          MaterialApp(
            theme: lang == 'ar' ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: ScanResultEditor(
              draft: draft,
              foods: foods,
              disabled: {},
              lang: lang,
              onSave: (_) async => false,
            ),
          ),
        );
        await t.pumpAndSettle();
        final summary = find.byKey(const ValueKey('scan-estimates'));
        final footer = t.getRect(find.byType(ListView).first).bottom;
        for (final text in [
          '≈ 450 g',
          '350–550 g',
          '891 kcal',
          '58.5 g',
          '126 g',
          '24.8 g',
        ]) {
          final field = find.descendant(
            of: summary,
            matching: find.textContaining(text),
          );
          expect(field, findsOneWidget, reason: text);
          expect(t.getRect(field).top, greaterThan(0));
          expect(t.getRect(field).bottom, lessThan(footer), reason: text);
        }
        await t.tap(find.byKey(const ValueKey('scan-quick-edit')));
        await t.pumpAndSettle();
        expect(find.byKey(const ValueKey('portion-weight')), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }

  test('camera bakes orientation and strips EXIF from bounded JPEGs', () {
    final source = img.Image(width: 1400, height: 640);
    source.exif.imageIfd.orientation = 6;
    final bytes = prepareMealPhoto(img.encodeJpg(source));
    final clean = img.decodeJpg(bytes)!;
    expect(clean.height, 1280);
    expect(clean.width, lessThan(clean.height));
    expect(clean.exif.imageIfd.orientation, isNull);
    expect(bytes.length, lessThanOrEqualTo(500 * 1024));
    expect(() => prepareMealPhoto(Uint8List(9)), throwsFormatException);
  });
  test(
    'two matched portions scale without price rounding or duplicate ingredients',
    () {
      final d = parse(fixture())..confirmed = true;
      final before = d.totals;
      expect(d.plateGrams, 600);
      expect(d.scalePlate(300), isTrue);
      expect(d.items.map((p) => p.amount), [225, 75]);
      expect(d.confirmed, isFalse);
      for (final entry in before.entries) {
        expect(d.totals[entry.key], closeTo(entry.value / 2, .00001));
      }
      for (final n in [0.0, -1.0, double.nan, double.infinity, 2501.0]) {
        expect(d.scalePlate(n), isFalse);
      }
      expect(d.plateGrams, 300);
      d.mealType = 'lunch';
      d.confirmed = true;
      expect(d.toRequest(1, 'ku')['meal_type'], 'lunch');
      expect(
        (d.toRequest(1, 'ku')['items'] as List).first.keys,
        unorderedEquals(['id', 'amount', 'unit']),
      );
    },
  );
  test(
    'partial totals and mixtures with drinks are never scaled as one plate',
    () {
      for (final d in [
        parse(fixture(other: 'usda_sr_171265')),
        parse(fixture(partial: true)),
      ]) {
        expect(d.valid, isTrue);
        expect(d.plateGrams, isNull);
        expect(d.scalePlate(100), isFalse);
      }
    },
  );
  test(
    'stale prices, disabled identities, malformed ranges, untrusted ids and units require correction',
    () {
      expect(parse(fixture(), disabled: {'g2'}).items, isEmpty);
      for (final patch in <Map<String, dynamic>>[
        {'id': 'k1'},
        {'unit': 'ml'},
        {'id': 'p1'},
        {'low': 450},
        {'high': double.nan},
        {'amount': 0},
        {'scale': 'unknown'},
        {
          'nutrition': {'calories': 99999},
        },
      ]) {
        final m = fixture();
        (m['visual_review']['preview']['items'][0] as Map).addAll(patch);
        expect(parse(m).items, isEmpty);
      }
      final m = fixture();
      m['visual_review']['observations'][0]['confidence'] = 'uncertain';
      expect(parse(m).valid, isFalse);
    },
  );
  testWidgets(
    'edit shared serving in Arabic digits, clear confirmation and save once',
    (t) async {
      final draft = parse(fixture());
      var saves = 0;
      await t.pumpWidget(
        MaterialApp(
          home: ScanResultEditor(
            draft: draft,
            foods: foods,
            disabled: {},
            lang: 'ar',
            onSave: (_) async {
              saves++;
              return false;
            },
          ),
        ),
      );
      Future<void> tap(String key) async {
        final f = find.byKey(ValueKey(key));
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap('scan-confirm');
      await tap('plate-edit');
      await t.enterText(find.byKey(const ValueKey('scan-plate-weight')), '٣٠٠');
      await t.pumpAndSettle();
      await t.tap(find.text('تطبيق الحصة'));
      await t.pumpAndSettle();
      expect(draft.plateGrams, 300);
      expect(draft.confirmed, isFalse);
      await tap('scan-confirm');
      await tap('scan-save');
      expect(saves, 1);
    },
  );
}
