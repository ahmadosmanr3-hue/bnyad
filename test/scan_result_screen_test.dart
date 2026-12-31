import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrify/models/food_item.dart';
import 'package:nutrify/models/scan_meal_draft.dart';
import 'package:nutrify/screens/scan_result_editor.dart';
import 'package:nutrify/theme/app_theme.dart';

import 'scan_result_editor_test.dart' show scanTestCatalog;

// Scripted answers only, not evidence that Gemini recognizes a photograph.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, FoodItem> foods;
  setUpAll(() async => foods = await scanTestCatalog());

  Map<String, String> named(String id) => {
    'en': scanFoodName(foods[id]!, 'en'),
    'ar': scanFoodName(foods[id]!, 'ar'),
    'ku': scanFoodName(foods[id]!, 'ku'),
  };
  const basis = {
    'en': 'Usual size on a plate',
    'ar': 'الحجم المعتاد في الطبق',
    'ku': 'قەبارەی ئاسایی لەسەر قاپ',
  };
  Map<String, dynamic> scan(
    Map<String, double> counted, {
    bool dish = false,
    List<String> beside = const [],
    Map<String, String>? title,
  }) {
    final rows = [
      for (final e in counted.entries) ScanFoodPortion(foods[e.key]!, e.value),
    ];
    Map<String, dynamic> row(String id) => {
      'names': named(id),
      'catalogId': id,
      'confidence': 'supported',
      'evidence': basis,
    };
    return {
      'names': title ?? named(counted.keys.firstOrNull ?? beside.first),
      'visual_review': {
        'kind': dish ? 'prepared' : 'separate',
        'candidates': [if (dish) row(counted.keys.first)],
        'observations': [
          for (final id in [...counted.keys, ...beside]) row(id),
        ],
        if (rows.isNotEmpty)
          'preview': {
            'mode': dish ? 'dish' : 'components',
            'partial': beside.isNotEmpty,
            'items': [
              for (final p in rows)
                {
                  ...p.toRequest(),
                  'low': p.amount! * .75,
                  'high': p.amount! * 1.25,
                  'scale': 'approximate',
                  'basis': basis,
                  'nutrition': p.totals,
                },
            ],
          },
      },
    };
  }

  Future<ScanMealDraft> open(
    WidgetTester t,
    Map<String, dynamic> raw, {
    String lang = 'en',
    bool dark = false,
    Size size = const Size(390, 844),
    Uint8List? photo,
    Future<bool> Function(ScanMealDraft)? onSave,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final draft = ScanMealDraft.fromScan(raw, foods, {}, lang);
    await t.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: ScanResultEditor(
            draft: draft,
            foods: foods,
            disabled: const {},
            lang: lang,
            photo: photo,
            onSave: onSave ?? (_) async => false,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return draft;
  }

  Finder key(String k) => find.byKey(ValueKey(k));
  Future<void> tap(WidgetTester t, String k) async {
    await t.ensureVisible(key(k));
    await t.pumpAndSettle();
    await t.tap(key(k));
    await t.pumpAndSettle();
  }

  testWidgets('a cookie shows its name once, its calories and one button', (
    t,
  ) async {
    ScanMealDraft? saved;
    await open(
      t,
      scan({'usda_sr_172716': 30}, dish: true),
      onSave: (d) async {
        expect(d.confirmed, isTrue);
        d.toRequest(1, 'en');
        saved = d;
        return false;
      },
    );
    final name = named('usda_sr_172716')['en']!;
    expect(find.text(name), findsOneWidget);
    expect(find.text('148 kcal'), findsOneWidget);
    expect(find.byType(Checkbox), findsNothing);
    expect(key('scan-evidence'), findsOneWidget);
    await tap(t, 'scan-save');
    expect(saved, isNotNull);
    expect(saved!.confirmed, isFalse); // A failed save must be pressed again.
  });

  testWidgets('half and double count from the first estimate', (t) async {
    final d = await open(t, scan({'kuu_rice_red_100g': 250}, dish: true));
    await tap(t, 'plate-½');
    expect(d.items.single.amount, 125);
    await tap(t, 'plate-2×');
    expect(d.items.single.amount, 500);
    await tap(t, 'plate-1×');
    expect(d.items.single.amount, 250);
    // The server refuses more than 2500 g, so doubling is refused here too.
    d.items.single.estimate = (
      amount: 2000,
      low: 1500,
      high: 2400,
      basis: '',
      weighed: false,
    );
    expect(d.share(2), isFalse);
    expect(d.items.single.amount, 250);
  });

  testWidgets('rice, stew and chicken are counted together', (t) async {
    final d = await open(
      t,
      scan({
        'kuu_rice_red_100g': 200,
        'shl_okra_100g': 200,
        'p11_grilled': 120,
      }),
    );
    expect((d.items.length, d.partial, d.valid), (3, false, true));
    await tap(t, 'scan-remove-1');
    expect(d.items, hasLength(2));
    expect(key('scan-observation-0'), findsNothing); // Not offered again.
  });

  testWidgets('a skipped food is one tap away and only asks its amount', (
    t,
  ) async {
    final d = await open(t, scan({'g2': 180}, beside: ['p1']));
    expect(d.partial, isTrue);
    await tap(t, 'scan-observation-0');
    expect(key('scan-search'), findsNothing);
    await t.enterText(key('portion-weight'), '120');
    await t.pumpAndSettle();
    await t.tap(key('scan-apply-portion'));
    await t.pumpAndSettle();
    expect(d.items.map((p) => p.food.id), ['g2', 'p1']);
    expect((d.partial, d.valid), (false, true));
    expect(key('scan-observation-0'), findsNothing);
  });

  test('a dish hides its own parts but still offers its sides', () {
    final d = ScanMealDraft.fromScan(
      scan({'i2': 250}, dish: true, beside: ['v9', 'i3']),
      foods,
      {},
      'en',
    );
    expect(d.uncounted(foods).map((o) => o.catalogId), ['i3']);
  });

  test('catalog reference amounts are not shown as part of a name', () {
    for (final lang in ['en', 'ar', 'ku']) {
      for (final f in foods.values) {
        final name = scanFoodName(f, lang);
        expect(name.trim(), isNotEmpty);
        expect(RegExp(r'\(100 ?(g|ml|گرام|مل)\)$').hasMatch(name), isFalse);
      }
    }
  });

  // Every state fits a small phone in each language, light and dark.
  final shots = Platform.environment['SCAN_SHOTS'];
  final states = {
    'one': () => scan({'kuu_rice_red_100g': 250}, dish: true),
    'plate': () => scan(
      {'kuu_rice_red_100g': 150, 'p1': 90, 'v9': 30},
      beside: ['usda_sr_169094'],
      title: {
        'en': 'Red rice with chicken',
        'ar': 'أرز أحمر مع دجاج',
        'ku': 'برنجی سوور لەگەڵ مریشک',
      },
    ),
    'unpriced': () => scan({}, beside: ['k2_chicken', 'v9']),
  };
  for (final state in states.entries) {
    for (final (lang, dark, size) in [
      ('en', false, const Size(320, 640)),
      ('ar', true, const Size(375, 812)),
      ('ku', false, const Size(390, 844)),
      ('ku', true, const Size(1024, 768)),
    ]) {
      testWidgets('${state.key} fits in $lang at ${size.width}', (t) async {
        Uint8List? photo;
        if (shots != null) {
          for (final family in [
            'NotoSans',
            'NotoSansArabic',
            'NotoSansSymbols',
          ]) {
            await (FontLoader(
              family,
            )..addFont(rootBundle.load('fonts/$family-Regular.ttf'))).load();
          }
          final icons = File(Platform.environment['ICON_FONT']!);
          await (FontLoader('MaterialIcons')..addFont(
                Future.value(ByteData.sublistView(icons.readAsBytesSync())),
              ))
              .load();
          photo = File(Platform.environment['SCAN_PHOTO']!).readAsBytesSync();
        }
        await open(
          t,
          state.value(),
          lang: lang,
          dark: dark,
          size: size,
          photo: photo,
        );
        expect(t.takeException(), isNull);
        final save = t.getRect(key('scan-save'));
        expect(save.bottom, lessThanOrEqualTo(size.height));
        if (shots != null) {
          await t.runAsync(() async {
            await precacheImage(
              MemoryImage(photo!),
              t.element(find.byType(ScanResultEditor)),
            );
            await Future<void>.delayed(const Duration(milliseconds: 300));
          });
          await t.pumpAndSettle();
          await t.runAsync(() async {
            final image = await t
                .renderObject<RenderRepaintBoundary>(key('shot'))
                .toImage(pixelRatio: 2);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File(
              '$shots/${state.key}_${lang}_${size.width.round()}.png',
            ).writeAsBytesSync(png!.buffer.asUint8List());
          });
        }
        await t.drag(find.byType(ListView).first, const Offset(0, -900));
        await t.pumpAndSettle();
        await t.tap(key('scan-evidence'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      });
    }
  }
}
