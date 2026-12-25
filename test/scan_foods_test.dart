import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nutrify/models/food_item.dart';
import 'package:nutrify/models/scan_meal_draft.dart';
import 'package:nutrify/screens/scan_result_editor.dart';
import 'package:nutrify/services/api_service.dart';
import 'package:nutrify/theme/app_theme.dart';
import 'package:nutrify/utils/ai_strings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'scan_result_editor_test.dart' show scanTestCatalog;

// Scripted answers only. They check matching, totals and saving, and are not
// evidence that Gemini recognizes any photograph.
Map<String, String> say(String en) => {'en': en, 'ar': 'طعام', 'ku': 'خواردن'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, FoodItem> foods;
  setUpAll(() async => foods = await scanTestCatalog());

  Map<String, dynamic> scan(
    String title,
    Map<String, double> rows, {
    bool dish = false,
    List<String> visible = const [],
  }) {
    final portions = [
      for (final e in rows.entries) ScanFoodPortion(foods[e.key]!, e.value),
    ];
    final named = [
      for (final p in portions)
        {
          'names': say(p.food.name),
          'catalogId': p.food.id,
          'confidence': 'supported',
          'evidence': say('visible'),
        },
    ];
    return {
      'names': say(title),
      'descriptions': say('Meal'),
      'visual_review': {
        'kind': dish ? 'prepared' : 'separate',
        'candidates': dish ? named : [],
        'observations': [
          if (!dish) ...named,
          for (final v in visible)
            {
              'names': say(v),
              'evidence': say('visible'),
              'confidence': 'supported',
            },
        ],
        'preview': {
          'mode': dish ? 'dish' : 'components',
          'partial': false,
          'items': [
            for (final p in portions)
              {
                ...p.toRequest(),
                'low': p.amount! * .75,
                'high': p.amount! * 1.25,
                'scale': 'approximate',
                'basis': say('size'),
                'nutrition': p.totals,
              },
          ],
        },
      },
    };
  }

  ScanMealDraft parse(Map<String, dynamic> raw) =>
      ScanMealDraft.fromScan(raw, foods, {}, 'en');

  for (final (title, id, grams) in [
    ('Cheeseburger', 'i2', 250.0),
    ('Chicken burger', 'ff_zinger_burger', 200.0),
    ('Kurdish biryani', 'k2_chicken', 350.0),
    ('Dolma', 'k1', 300.0),
    ('Shawarma wrap', 'ff_shawarma_wrap', 250.0),
    ('Pizza', 'recipe_pizza_margherita', 370.0),
    ('Chicken fingers', 'kuu_sf_kentaki_breast_fried_100g', 135.0),
    ('Fried chicken', 'p11_fried', 100.0),
  ]) {
    test('$title keeps its name and becomes one editable whole dish', () {
      final d = parse(
        scan(title, {id: grams}, dish: true, visible: ['Part', 'Other']),
      );
      expect(d.title, title);
      expect(d.mode, 'dish');
      expect(d.items.single.food.id, id);
      expect(d.valid, isTrue);
      expect(
        d.totals['calories'],
        closeTo(foods[id]!.calories * grams / 100, .001),
      );
      expect(d.title.toLowerCase(), isNot(contains('rice and')));
    });
  }

  test('rice with chicken, and a burger meal, add up without overlap', () {
    final plate = parse(scan('Rice with chicken', {'g2': 300, 'p1': 150}));
    expect(plate.valid, isTrue);
    expect(plate.items, hasLength(2));
    final meal = parse(
      scan('Burger meal', {'i2': 250, 'i3': 120, 'usda_sr_174852': 330}),
    );
    expect(meal.valid, isTrue);
    expect(meal.mode, 'components');
    expect(meal.partial, isFalse);
    // Removing the sides leaves one whole dish that can still be saved.
    meal.items.removeRange(1, 3);
    meal.settleMode();
    expect(meal.mode, 'dish');
    expect(meal.valid, isTrue);
  });

  test('a dish is never counted together with its own ingredients', () {
    expect(parse(scan('Burger', {'i2': 250, 'v9': 20})).items, isEmpty);
    final doner = parse(scan('Doner plate', {'i17': 220, 'g2': 160, 'i3': 90}));
    expect(doner.items.map((i) => i.amount), [220, 160, 90]);
    expect(doner.valid, true);
    expect(parse(scan('Biryani', {'k2_chicken': 300, 'g2': 100})).items, []);
    final one = parse(scan('Burger', {'i2': 250}, visible: ['Dip']));
    expect((one.mode, one.partial, one.valid), ('dish', true, true));
  });

  test('burger and pizza names find catalog foods in three languages', () {
    for (final q in ['Beef burger', 'برجر', 'بەرگەر', 'pizza', 'پیتزا']) {
      final found = scanCatalogMatches(foods.values, {}, [q]);
      expect(found, isNotEmpty, reason: q);
    }
    expect(
      scanCatalogMatches(foods.values, {}, ['بەرگەر']).map((f) => f.id),
      contains('i2'),
    );
  });

  test(
    'normal builds refuse scripted answers instead of showing them',
    () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({
        'api_token': 'fixture-token',
        'api_user_id': '7',
      });
      for (final allowed in [false, true]) {
        final api = ApiService(
          baseUrl: 'https://example.test/api',
          allowSimulatedAi: allowed,
          client: MockClient(
            (r) async => http.Response(
              jsonEncode(
                r.method == 'GET'
                    ? {
                        'enabled': true,
                        'available': true,
                        'version': ApiService.aiConsentVersion,
                      }
                    : {
                        'simulated': true,
                        'data': {'names': say('Rice and grilled chicken')},
                      },
              ),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            ),
          ),
        );
        addTearDown(api.dispose);
        await api.loadToken();
        final result = await api.generateAi('food', {});
        if (allowed) {
          expect(result?['simulated'], isTrue);
        } else {
          expect(result, isNull);
          expect(api.aiErrorCode, 'simulatedBlocked');
        }
      }
      for (final lang in ['en', 'ar', 'ku']) {
        expect(AiStrings.get(lang, 'simulatedBlocked'), contains('BNYAD'));
      }
    },
  );

  for (final lang in ['en', 'ar', 'ku']) {
    testWidgets('a drink can be added beside a burger in $lang', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final d = ScanMealDraft.fromScan(
        scan('Cheeseburger', {'i2': 250}, dish: true, visible: ['Bun']),
        foods,
        {},
        lang,
      );
      await t.pumpWidget(
        MaterialApp(
          theme: lang == 'ar' ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: ScanResultEditor(
            draft: d,
            foods: foods,
            disabled: const {},
            lang: lang,
            onSave: (_) async => true,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('scan-simulated')), findsNothing);
      final side = find.byKey(const ValueKey('scan-add-side'));
      await t.scrollUntilVisible(
        side,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(side);
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('scan-search')), 'lettuce');
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('scan-food-v9')), findsNothing);
      await t.enterText(
        find.byKey(const ValueKey('scan-search')),
        'Cola, generic',
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('scan-food-usda_sr_174852')));
      await t.pumpAndSettle();
      await t.tapAt(const Offset(195, 10));
      await t.pumpAndSettle();
      expect(d.items, hasLength(2));
      expect(d.mode, 'components');
      d.items.last.amount = 330;
      expect(d.valid, isTrue);
      expect(t.takeException(), isNull);
    });
  }
}
