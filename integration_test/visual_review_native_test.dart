import 'dart:convert';
import 'dart:io';
import 'package:nutrify/models/scan_meal_draft.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nutrify/demo/demo_backend.dart';
import 'package:nutrify/demo/demo_storage.dart';
import 'package:nutrify/main.dart' show BnyadApp;
import 'package:nutrify/main_iphone_preview.dart'
    show OfflinePreviewHttpOverrides;
import 'package:nutrify/providers/app_state.dart';
import 'package:nutrify/screens/scan_result_editor.dart';
import 'package:nutrify/screens/scanner_screen.dart';
import 'package:nutrify/services/api_service.dart';
import 'package:nutrify/services/auth_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fixtures/dolma_image.dart';
import 'native_photo_review_test.dart' as photos;
import 'scanner_result_native_test.dart' show frames, tap;

Map<String, String> labels(String en, String ar, String ku) => {
  'en': en,
  'ar': ar,
  'ku': ku,
};

void main() => runVisual(false);
void runVisual(bool automatic) {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'visual scanner distinguishes evidence, measures and saves through authenticated API',
    (tester) async {
      HttpOverrides.global = OfflinePreviewHttpOverrides();
      SharedPreferences.resetStatic();
      SharedPreferences.setPrefix('bnyad_visual_review_qa.');
      final prefs = await SharedPreferences.getInstance();
      final backend = DemoBackend(prefs);
      await backend.reset();
      late final AppState state;
      final cases = automatic
          ? [
              ('dolma', 'prepared', 'k1', 'v3', true),
              ('biryani', 'prepared', 'k2_chicken', 'g2', false),
              ('shawarma', 'prepared', 'a3', 'p1', true),
              ('mixed-plate', 'separate', '', 'g2', false),
              ('fried-chicken', 'prepared', 'i4', 'p1', false),
              ('chicken-fingers', 'prepared', 'usda_sr_173321', 'p1', true),
              ('soup', 'prepared', 'i8', 'v3', false),
              ('milk', 'separate', '', 'usda_sr_171265', false),
              ('cheeseburger', 'prepared', 'i2', 'v9', true),
              ('pizza', 'prepared', 'recipe_pizza_margherita', '', false),
              ('burger-meal', 'separate', '', 'i2', false),
            ]
          : [
              ('rice-chicken-vegetables', 'separate', '', 'g2', true),
              ('biryani', 'prepared', 'k2_chicken', 'g2', false),
              ('dolma', 'prepared', 'k1', 'v3', true),
              ('shawarma', 'prepared', 'a3', 'p1', false),
              ('soup', 'prepared', 'i8', 'v3', true),
              ('mixed-plate', 'separate', '', 'p1', false),
              ('drink', 'separate', '', 'b2', true),
              ('unknown', 'unclear', '', '', false),
            ];
      var scans = 0;
      var saves = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/ai/generate') {
          final payload = jsonDecode(request.body)['input'] as Map;
          expect(payload['visualBreakdown'], true);
          expect(payload.containsKey('secondImage'), cases[scans].$5);
          final (name, kind, dish, ingredient, _) = cases[scans++];
          final evidence = labels(
            'Simulated visual fixture.',
            'مثال مرئي محاكى.',
            'نموونەی وێنەیی دەستکرد.',
          );
          final portions = <ScanFoodPortion>[];
          if (automatic) {
            expect(payload['estimatePortions'], true);
            if (name == 'mixed-plate') {
              portions.addAll([
                ScanFoodPortion(state.catalog.foods['g2']!, 450),
                ScanFoodPortion(state.catalog.foods['p1']!, 150),
              ]);
            } else if (name == 'burger-meal') {
              portions.addAll([
                ScanFoodPortion(state.catalog.foods['i2']!, 250),
                ScanFoodPortion(state.catalog.foods['i3']!, 120),
                ScanFoodPortion(state.catalog.foods['usda_sr_174852']!, 330),
              ]);
            } else {
              portions.add(
                ScanFoodPortion(
                  state.catalog.foods[dish.isEmpty ? ingredient : dish]!,
                  [
                    310.0,
                    320.0,
                    190.0,
                    600.0,
                    175.0,
                    90.0,
                    250.0,
                    220.0,
                    250.0,
                    370.0,
                  ][scans - 1],
                ),
              );
            }
          }
          final title = !automatic
              ? labels(name, 'وجبة للمراجعة', 'ژەمی پشکنین')
              : name == 'mixed-plate'
              ? labels(
                  // The photo in this harness is always the same, so a title
                  // must never look like a reading of it.
                  '[TEST] Rice and grilled chicken',
                  '[TEST] أرز ودجاج مشوي',
                  '[TEST] برنج و مریشکی برژاو',
                )
              : {
                  for (final l in ['en', 'ar', 'ku'])
                    l: '[TEST] ${portions.first.food.getLocalizedName(l)}',
                };
          return http.Response(
            jsonEncode({
              'simulated': true,
              'data': {
                'names': title,
                'descriptions': evidence,
                'components': [],
                'visual_review': {
                  'kind': kind,
                  if (automatic)
                    'preview': {
                      'mode': dish.isEmpty ? 'components' : 'dish',
                      'partial': false,
                      'items': [
                        for (final p in portions)
                          {
                            ...p.toRequest(),
                            'nutrition': p.totals,
                            'low': p.amount! * .7,
                            'high': p.amount! * 1.3,
                            'scale': 'approximate',
                            'basis': evidence,
                          },
                      ],
                    },
                  'candidates': [
                    if (dish.isNotEmpty)
                      {
                        'names': title,
                        'catalogId': dish,
                        'confidence': 'supported',
                      },
                  ],
                  'observations': [
                    if (ingredient.isNotEmpty)
                      {
                        'names': title,
                        'evidence': evidence,
                        'confidence': 'supported',
                        'catalogId': ingredient,
                      },
                    if (automatic && name == 'burger-meal')
                      for (final p in portions.skip(1))
                        {
                          'names': {
                            for (final l in ['en', 'ar', 'ku'])
                              l: p.food.getLocalizedName(l),
                          },
                          'catalogId': p.food.id,
                          'evidence': evidence,
                          'confidence': 'supported',
                        },
                    if (automatic && name == 'mixed-plate')
                      {
                        'names': labels('Chicken', 'دجاج', 'مریشک'),
                        'catalogId': 'p1',
                        'evidence': evidence,
                        'confidence': 'supported',
                      },
                    if (!automatic && kind == 'separate')
                      {
                        'names': labels(
                          'Unidentified sauce',
                          'صلصة مجهولة',
                          'سۆسی نەناسراو',
                        ),
                        'evidence': evidence,
                        'confidence': 'uncertain',
                      },
                  ],
                },
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/api/logs/scan') {
          expect(
            request.headers['Authorization'],
            'Bearer ${DemoBackend.token}',
          );
          if (automatic && scans == 4) {
            expect(jsonDecode(request.body)['meal_type'], 'lunch');
          }
          saves++;
        }
        return backend.handle(request);
      });
      final api = ApiService(
        allowSimulatedAi: true,
        baseUrl: DemoBackend.baseUrl,
        storage: DemoStorage(prefs),
        client: client,
      );
      state = AppState(
        authService: AuthService(api: api),
        apiService: api,
        initializeOnCreate: false,
        optionalDeviceServicesEnabled: false,
      );
      await state.initializeSession();
      await state.loginWithPassword('+9647700000010', 'demo-only');
      await state.catalog.load();
      await tester.pumpWidget(
        ChangeNotifierProvider.value(value: state, child: const BnyadApp()),
      );
      await frames(tester, 40);
      tester.testTextInput.register();
      if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
      final navigator = Navigator.of(
        tester.element(find.byType(Scaffold).first),
      );
      for (final (i, entry) in cases.indexed) {
        final lang = ['en', 'ar', 'ku'][i % 3];
        await state.setLang(lang);
        await state.setTheme(i.isOdd ? 'dark' : 'light');
        await frames(tester);
        navigator.push(
          MaterialPageRoute(
            builder: (_) => Scaffold(
              body: ScannerScreen(
                picker: photos.LocalFixturePicker(licensedDolmaPhoto),
              ),
            ),
          ),
        );
        await frames(tester);
        await tap(
          tester,
          find.widgetWithIcon(OutlinedButton, Icons.upload).first,
        );
        if (entry.$5) {
          await tap(
            tester,
            find.text(
              {
                'en': 'Optional side photo',
                'ar': 'صورة جانبية اختيارية',
                'ku': 'وێنەی تەنیشت بە ئارەزوو',
              }[lang]!,
            ),
          );
        }
        await tap(
          tester,
          find.text(
            {
              'en': 'Analyze meal',
              'ar': 'تحليل الوجبة',
              'ku': 'شیکردنەوەی ژەم',
            }[lang]!,
          ),
        );
        final editor = find.byType(ScanResultEditor);
        for (var j = 0; j < 30 && editor.evaluate().isEmpty; j++) {
          await frames(tester, 2);
        }
        expect(editor, findsOneWidget);
        final draft = tester.widget<ScanResultEditor>(editor).draft;
        if (automatic) {
          expect(draft.valid, isTrue, reason: entry.$1);
          expect(draft.items.first.estimate, isNotNull);
          await frames(tester);
          await binding.takeScreenshot(
            '${Platform.operatingSystem}-auto-${entry.$1}-$lang',
          );
          final initial = draft.totals['calories']!;
          if (entry.$1 == 'mixed-plate') {
            await tap(tester, find.byKey(const ValueKey('plate-½')));
            expect(draft.plateGrams, 300);
            expect(draft.totals['calories'], closeTo(initial / 2, .001));
            await tap(tester, find.byKey(const ValueKey('scan-meal')));
            await tap(tester, find.text('Lunch').last);
            expect(draft.mealType, 'lunch');
          }
          final prior = draft.items.first.amount!;
          final plus = find.byKey(const ValueKey('scan-plus-0'));
          for (var drag = 0; drag < 6 && plus.evaluate().isEmpty; drag++) {
            await tester.drag(
              find
                  .descendant(of: editor, matching: find.byType(ListView))
                  .first,
              const Offset(0, -180),
            );
            await frames(tester, 4);
          }
          await tap(tester, plus);
          expect(
            draft.items.first.amount,
            prior + (draft.items.first.food.isLiquid ? 25 : 10),
          );
          await tap(tester, find.byKey(const ValueKey('scan-minus-0')));
          await binding.takeScreenshot(
            '${Platform.operatingSystem}-portions-${entry.$1}-$lang',
          );
          await tap(tester, find.byKey(const ValueKey('scan-confirm')));
          await tap(tester, find.byKey(const ValueKey('scan-save')));
          await frames(tester, 16);
          expect(editor, findsNothing);
          navigator.pop();
          await frames(tester);
          expect(tester.takeException(), isNull);
          continue;
        }
        expect(draft.items, isEmpty);
        expect(draft.valid, false);
        await binding.takeScreenshot(
          '${Platform.operatingSystem}-visual-${entry.$1}-$lang',
        );
        if (entry.$4.isNotEmpty) {
          if (entry.$3.isNotEmpty) {
            await tap(tester, find.byKey(const ValueKey('scan-candidate-0')));
          } else {
            final observation = find.byKey(
              const ValueKey('scan-observation-0'),
            );
            await tap(
              tester,
              find.descendant(
                of: observation,
                matching: find.byType(IconButton),
              ),
            );
          }
          final id = entry.$3.isNotEmpty ? entry.$3 : entry.$4;
          await tap(tester, find.byKey(ValueKey('scan-food-$id')));
          final weight = find.byKey(const ValueKey('portion-weight'));
          await tester.ensureVisible(weight);
          await tester.enterText(weight, '١٢٥٫٥');
          await frames(tester);
          await tap(tester, find.byKey(const ValueKey('scan-apply-portion')));
          expect(draft.items.single.amount, 125.5);
          final food = state.catalog.foods[id]!;
          expect(
            draft.totals['calories'],
            closeTo(125.5 * food.calories / food.nutritionReferenceG, 1e-8),
          );
          await tap(tester, find.byKey(const ValueKey('scan-confirm')));
          await tap(tester, find.byKey(const ValueKey('scan-save')));
          await frames(tester, 16);
          expect(editor, findsNothing);
        } else {
          navigator.pop();
          await frames(tester);
        }
        navigator.pop();
        await frames(tester);
        expect(tester.takeException(), isNull);
      }
      expect(scans, cases.length);
      expect(saves, automatic ? cases.length : 7);
      tester.testTextInput.unregister();
    },
  );
}
