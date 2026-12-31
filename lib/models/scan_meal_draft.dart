import 'dart:math';
import 'package:nutrify/models/food_item.dart';
import 'package:nutrify/utils/ai_trilingual_strings.dart';
import 'package:nutrify/utils/food_search_match.dart';

// Same policy as backend lib/scan-review.ts. There are no verified ingredient
// recipes for these prepared catalog dishes; never invent a decomposition.
const preparedScanCategories = {
  'regional-meals',
  'regional-rice',
  'regional-soups',
  'regional-sweets',
  'pizza',
  'shawarma-wraps',
  'prepared-meals',
  'burgers',
  'sandwiches',
  'hot-dogs',
  'salads',
  'breakfast',
  'pasta',
  'fried-chicken',
};

// Prepared foods that are single pieces, not a plate containing other foods.
const _standalonePieceIds = {
  'k3',
  'k14',
  'k16',
  'a2',
  'a9',
  'a13',
  'a21',
  'a24',
  'kuu_kebab_100g',
  'kuu_shish_gosht_100g',
  'kuu_shish_sing_100g',
  'kuu_chicken_kebab_100g',
  'kuu_turkish_kebab_100g',
  'i17',
  // Plain rice and fried eggplant are served beside meat and stew.
  'kuu_rice_red_100g',
  'kuu_rice_yellow_100g',
  'kuu_rice_mung_100g',
  'kuu_rice_brown_100g',
  'kuu_rice_kurdish_oil_100g',
  'kuu_rice_kurdish_no_oil_100g',
  'kuu_rice_white_oil_100g',
  'kuu_rice_white_no_oil_100g',
  'kuu_fried_eggplant_100g',
};
const _filled = {
  'bread-bakery',
  'vegetables',
  'dairy',
  'meat-poultry',
  'fish-seafood',
  'eggs',
  'sauces-oils',
  'dips',
};
// Ingredient categories a prepared dish may already include. Same policy as
// backend lib/scan-review.ts: fries beside a burger, never its own bun twice.
const _dishContents = {
  'burgers': _filled,
  'sandwiches': _filled,
  'hot-dogs': _filled,
  'shawarma-wraps': _filled,
  'pizza': _filled,
  'regional-rice': {
    'rice-grains',
    'meat-poultry',
    'fish-seafood',
    'vegetables',
    'legumes',
    'nuts-seeds',
    'dried-fruit',
  },
  // Meat, fish and vegetables beside a stew are separate foods on the table.
  'regional-soups': {'legumes'},
  'regional-meals': {
    'rice-grains',
    'meat-poultry',
    'fish-seafood',
    'vegetables',
    'legumes',
    'sauces-oils',
  },
  'salads': {'vegetables', 'dairy', 'legumes', 'sauces-oils'},
  'pasta': {
    'dairy',
    'meat-poultry',
    'fish-seafood',
    'vegetables',
    'sauces-oils',
  },
  'breakfast': {'eggs', 'dairy', 'vegetables', 'meat-poultry', 'bread-bakery'},
  'fried-chicken': {'meat-poultry'},
  'prepared-meals': {
    ..._filled,
    'rice-grains',
    'legumes',
    'sides',
    'salads',
    'fried-chicken',
  },
};

/// True when separate rows would count the same food twice. One prepared dish
/// on its own belongs in whole-dish mode.
bool scanFoodsOverlap(List<FoodItem> foods) {
  if (foods.length == 1) {
    return preparedScanCategories.contains(foods.single.categoryId);
  }
  return foods.any(
    (dish) =>
        preparedScanCategories.contains(dish.categoryId) &&
        !_standalonePieceIds.contains(dish.id) &&
        foods.any(
          (other) =>
              !identical(other, dish) &&
              (_dishContents[dish.categoryId]?.contains(other.categoryId) ??
                  false),
        ),
  );
}

final _referenceSuffix = RegExp(
  r'\s*\(\s*(?:100|١٠٠)\s*(?:g|ml|غرام|غم|غ|مل|گرام|گ)\s*\)\s*$',
);

/// "Red Rice (100g)" names a catalog reference, not the amount on the plate.
String scanFoodName(FoodItem f, String lang) =>
    f.getLocalizedName(lang).replaceFirst(_referenceSuffix, '');

bool validScanFood(FoodItem f) =>
    f.isTrilingual &&
    ['g', 'ml'].contains(f.nutritionUnit) &&
    f.nutritionReferenceG.isFinite &&
    f.nutritionReferenceG > 0 &&
    [f.calories, f.protein, f.carbs, f.fat].every((n) => n.isFinite && n >= 0);

class ScanFoodPortion {
  ScanFoodPortion(this.food, this.amount, {this.estimate});
  ({double amount, double low, double high, String basis, bool weighed})?
  estimate;
  FoodItem food;
  double? amount;
  Map<String, double> get totals {
    final ratio = (amount ?? 0) / food.nutritionReferenceG;
    return {
      'calories': food.calories * ratio,
      'protein': food.protein * ratio,
      'carbs': food.carbs * ratio,
      'fat': food.fat * ratio,
    };
  }

  Map<String, dynamic> toRequest() => {
    'id': food.id,
    'amount': amount,
    'unit': food.nutritionUnit,
  };
}

class ScanObservation {
  const ScanObservation(
    this.name,
    this.evidence,
    this.supported,
    this.catalogId,
  );
  final String name;
  final String evidence;
  final bool supported;
  final String? catalogId;
}

class ScanMealDraft {
  ScanMealDraft({required this.title, this.mode = 'components'})
    : requestId = List.generate(
        24,
        (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join(),
      createdAt = DateTime.now();
  final String requestId;
  final DateTime createdAt;
  String title, mode;
  bool confirmed = false;
  double? weighedGrams;
  final items = <ScanFoodPortion>[];
  final pending = <String>[];
  final candidates = <Map<String, dynamic>>[];
  final observations = <ScanObservation>[];
  String? visualKind;
  String visualSummary = '';
  bool partial = false;
  String? mealType;

  // Only scale a complete, solid plate. Never add mL to grams, and never
  // distribute a measured total across unidentified food.
  double? get plateGrams =>
      valid &&
          !partial &&
          items.length > 1 &&
          items.every((item) => !item.food.isLiquid)
      ? items.fold<double>(0, (sum, item) => sum + item.amount!)
      : null;
  bool scalePlate(double target) {
    final current = plateGrams;
    if (current == null || !target.isFinite || target <= 0 || target > 2500) {
      return false;
    }
    final next = <double>[];
    var sum = 0.0;
    for (final item in items) {
      final amount = item == items.last
          ? target - sum
          : target * item.amount! / current;
      if (amount < .1 || !amount.isFinite) return false;
      next.add(amount);
      sum += amount;
    }
    for (final (i, item) in items.indexed) {
      item.amount = next[i];
    }
    confirmed = false;
    return true;
  }

  /// Foods seen in the photo that the total does not include. The parts of a
  /// whole dish are left out, because its calories already cover them.
  List<ScanObservation> uncounted(Map<String, FoodItem> foods) {
    final counted = {for (final p in items) p.food.canonicalKey};
    final names = <String>{};
    return [
      for (final seen in observations)
        if (_isUncounted(seen, foods[seen.catalogId], counted) &&
            names.add(seen.name.trim().toLowerCase()))
          seen,
    ];
  }

  bool _isUncounted(ScanObservation seen, FoodItem? food, Set<String> counted) {
    if (visualKind == 'prepared' && (items.isEmpty || seen.catalogId == null)) {
      return false;
    }
    if (food == null) return true;
    return !counted.contains(food.canonicalKey) &&
        (items.isEmpty ||
            !scanFoodsOverlap([for (final p in items) p.food, food]));
  }

  /// The user removed or replaced this food, so it is not offered again.
  void forget(FoodItem food) =>
      observations.removeWhere((seen) => seen.catalogId == food.id);

  bool get canShare =>
      items.isNotEmpty &&
      items.every((p) => p.estimate != null && p.amount != null);

  /// Half a plate, or two servings, measured from the original estimate.
  bool share(double ratio) {
    if (!canShare) return false;
    final before = [for (final p in items) p.amount];
    for (final p in items) {
      p.amount = p.estimate!.amount * ratio;
    }
    if (valid) {
      confirmed = false;
      return true;
    }
    for (final (i, p) in items.indexed) {
      p.amount = before[i];
    }
    return false;
  }

  bool isShare(double ratio) =>
      canShare &&
      items.every((p) => (p.amount! - p.estimate!.amount * ratio).abs() < .01);

  /// One prepared food left on its own is a whole dish again.
  void settleMode() {
    if (mode == 'components' &&
        items.length == 1 &&
        preparedScanCategories.contains(items.single.food.categoryId)) {
      mode = 'dish';
    }
  }

  // Never price a model guess directly. Only accept supported server previews
  // that independently agree with the active local catalog and reference unit.
  void _applyPreview(
    Map visual,
    Map<String, FoodItem> foods,
    Set<String> disabled,
    String lang,
  ) {
    final preview = visual['preview'];
    if (preview is! Map || preview['mode'] != mode || visualKind == 'unclear') {
      return;
    }
    final rows = preview['items'];
    if (rows is! List ||
        rows.isEmpty ||
        rows.length > 8 ||
        (mode == 'dish' && rows.length != 1)) {
      return;
    }
    final choices = visual[mode == 'dish' ? 'candidates' : 'observations'];
    if (choices is! List) return;
    final permitted = choices
        .take(mode == 'dish' ? 1 : 8)
        .whereType<Map>()
        .where((m) => m['confidence'] == 'supported')
        .map((m) => m['catalogId'])
        .toSet();
    final seen = <String>{};
    final proposed = <ScanFoodPortion>[];
    for (final row in rows) {
      if (row is! Map || !permitted.contains(row['id'])) return;
      final f = foods[row['id']];
      if (f == null ||
          !validScanFood(f) ||
          disabled.contains(f.id) ||
          disabled.contains(f.canonicalKey) ||
          !seen.add(f.canonicalKey) ||
          f.nutritionUnit != row['unit']) {
        return;
      }
      final max = f.isLiquid ? 5000 : 2500;
      if (!['amount', 'low', 'high'].every((key) {
        final n = row[key];
        return n is num && n.isFinite && n > 0 && n <= max;
      })) {
        return;
      }
      final low = (row['low'] as num).toDouble(),
          amount = (row['amount'] as num).toDouble(),
          high = (row['high'] as num).toDouble();
      final weighed = row['scale'] == 'weighed';
      if (weighed
          ? (low != amount || high != amount || f.isLiquid)
          : (!['reference', 'approximate'].contains(row['scale']) ||
                low >= amount ||
                amount >= high)) {
        return;
      }
      final item = ScanFoodPortion(
        f,
        amount,
        estimate: (
          amount: amount,
          low: low,
          high: high,
          weighed: weighed,
          basis: trilingualString(
            Map<String, dynamic>.from(row),
            mapKey: 'basis',
            legacyKey: 'reason',
            lang: lang,
          ),
        ),
      );
      final nutrition = row['nutrition'];
      if (nutrition is! Map ||
          !item.totals.entries.every((e) {
            final n = nutrition[e.key];
            return n is num && n.isFinite && (n - e.value).abs() <= .05;
          })) {
        return;
      }
      proposed.add(item);
    }
    items.addAll(proposed);
    final original = mode;
    settleMode();
    if (!valid) {
      items.clear();
      mode = original;
      return;
    }
    partial =
        preview['partial'] == true ||
        (visualKind == 'separate' && uncounted(foods).isNotEmpty);
  }

  factory ScanMealDraft.fromScan(
    Map<String, dynamic> scan,
    Map<String, FoodItem> foods,
    Set<String> disabled,
    String lang,
  ) {
    final draft = ScanMealDraft(
      title: trilingualString(
        scan,
        mapKey: 'names',
        legacyKey: 'name',
        lang: lang,
      ),
    );
    final visual = scan['visual_review'];
    if (visual is Map &&
        ['separate', 'prepared', 'unclear'].contains(visual['kind'])) {
      draft.visualKind = visual['kind'] as String;
      draft.visualSummary = trilingualString(
        scan,
        mapKey: 'descriptions',
        legacyKey: 'description',
        lang: lang,
      );
      if (draft.visualKind == 'prepared') draft.mode = 'dish';
      final candidates = visual['candidates'];
      if (candidates is List) {
        for (final row in candidates.whereType<Map>().take(3)) {
          final labels = row['names'];
          if (labels is Map) {
            draft.candidates.add({
              for (final key in ['en', 'ar', 'ku'])
                if (labels[key] is String) key: labels[key],
              if (row['catalogId'] is String) 'catalogId': row['catalogId'],
              'supported': row['confidence'] == 'supported',
            });
          }
        }
      }
      final observations = visual['observations'];
      if (observations is List) {
        for (final row in observations.whereType<Map>().take(8)) {
          final name = trilingualString(
            Map<String, dynamic>.from(row),
            mapKey: 'names',
            legacyKey: 'name',
            lang: lang,
          );
          if (name.isEmpty) continue;
          draft.observations.add(
            ScanObservation(
              name,
              trilingualString(
                Map<String, dynamic>.from(row),
                mapKey: 'evidence',
                legacyKey: 'description',
                lang: lang,
              ),
              row['confidence'] == 'supported',
              row['confidence'] == 'supported' && row['catalogId'] is String
                  ? row['catalogId'] as String
                  : null,
            ),
          );
        }
      }
      draft._applyPreview(visual, foods, disabled, lang);
      return draft;
    }
    final identification = scan['identification'];
    if (identification is Map && identification['candidates'] is List) {
      draft.candidates.addAll(
        (identification['candidates'] as List)
            .whereType<Map>()
            .take(3)
            .map((m) => Map<String, dynamic>.from(m)),
      );
    }
    // Provider macros are never used as a replacement for catalog nutrition.
    for (final row in parseAiFoodComponents(scan)) {
      final f = foods[row['foodId'] ?? row['id']];
      final raw = row['grams'] ?? row['amount'];
      final amount = raw is num ? raw.toDouble() : null;
      if (f == null ||
          !validScanFood(f) ||
          disabled.contains(f.id) ||
          disabled.contains(f.canonicalKey) ||
          amount == null ||
          !amount.isFinite ||
          amount <= 0 ||
          amount > 10000 ||
          (row['unit'] ?? 'g') != f.nutritionUnit ||
          draft.items.any((p) => p.food.canonicalKey == f.canonicalKey)) {
        draft.pending.add(
          trilingualString(row, mapKey: 'names', legacyKey: 'name', lang: lang),
        );
        continue;
      }
      draft.items.add(ScanFoodPortion(f, amount));
    }
    if (draft.items.any(
      (p) => preparedScanCategories.contains(p.food.categoryId),
    )) {
      if (draft.items.length == 1) {
        draft.mode = 'dish';
      } else {
        // A whole dish cannot silently coexist with ingredient totals.
        draft.pending.addAll(
          draft.items.map((p) => p.food.getLocalizedName(lang)),
        );
        draft.items.clear();
      }
    }
    return draft;
  }
  Map<String, double> get totals => {
    for (final key in ['calories', 'protein', 'carbs', 'fat'])
      key: items.fold<double>(0, (sum, p) => sum + p.totals[key]!),
  };
  bool get valid =>
      title.trim().isNotEmpty &&
      title.length <= 200 &&
      items.isNotEmpty &&
      items.length <= 15 &&
      pending.isEmpty &&
      (mode != 'dish' || items.length == 1) &&
      (mode != 'components' ||
          !scanFoodsOverlap([for (final p in items) p.food])) &&
      items.map((p) => p.food.canonicalKey).toSet().length == items.length &&
      items.every(
        (p) =>
            validScanFood(p.food) &&
            p.amount != null &&
            p.amount!.isFinite &&
            p.amount! > 0 &&
            p.amount! <= 10000,
      ) &&
      items
              .where((p) => !p.food.isLiquid)
              .fold<double>(0, (n, p) => n + (p.amount ?? 0)) <=
          2500 &&
      items
              .where((p) => p.food.isLiquid)
              .fold<double>(0, (n, p) => n + (p.amount ?? 0)) <=
          5000;

  Map<String, dynamic> toRequest(int revision, String lang) {
    if (!valid || !confirmed) throw const FormatException('Review required');
    return {
      if (mealType != null) 'meal_type': mealType,
      'requestId': requestId,
      'revision': revision,
      'mode': mode,
      'confirmed': true,
      'title': title.trim(),
      'lang': lang == 'ckb' ? 'ku' : lang,
      'items': items.map((p) => p.toRequest()).toList(),
      'totals': totals,
      'logged_at':
          '${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}-${createdAt.day.toString().padLeft(2, '0')}',
      'consumed_at': createdAt.toUtc().toIso8601String(),
    };
  }
}

// Aliases expand *search*, never silently replace an uncertain prepared meal
// with rice/meat. A user must select the exact catalog preparation.
const _regionalSearchGroups = [
  [
    'burger',
    'hamburger',
    'cheeseburger',
    'برجر',
    'برغر',
    'همبرغر',
    'بەرگەر',
    'هامبەرگەر',
    'چیزبەرگەر',
  ],
  ['pizza', 'بيتزا', 'پیتزا'],
  [
    'fries',
    'french fries',
    'chips',
    'بطاطس مقلية',
    'بەتاتەی سوورکراو',
    'فینگەر',
  ],
  ['nugget', 'nuggets', 'ناغتس', 'ناگێت'],
  ['fried chicken', 'دجاج مقلي', 'مریشکی سوورکراو', 'مریشکی سورکراو'],
  ['falafel', 'فلافل', 'فەلافل'],
  ['biryani', 'biriani', 'بریانی', 'برياني'],
  ['dolma', 'yaprax', 'yaprak', 'دۆڵمە', 'یاپراخ', 'دولمة', 'دولما'],
  ['shawarma', 'شاورما', 'شەوەرمە', 'شاورمە'],
  ['kebab', 'کەباب', 'كباب'],
  ['tikka', 'تکە', 'تكة', 'تیکە'],
  [
    'chicken fingers',
    'chicken strips',
    'chicken tenders',
    'أصابع دجاج',
    'ستربس دجاج',
    'پەنجە مریشک',
    'ستریپسی مریشک',
  ],
  ['kentucky', 'kfc', 'kentaki', 'كنتاكي', 'کەنتاکی', 'کێنتاکی'],
  ['stew', 'shla', 'شڵە', 'مرق', 'يخنة'],
  ['soup', 'شۆربا', 'شوربة'],
];
List<FoodItem> scanCatalogMatches(
  Iterable<FoodItem> foods,
  Set<String> disabled,
  Iterable<String> queries,
) {
  final terms = queries
      .map(normalizeForFoodSearch)
      .where((q) => q.isNotEmpty)
      .toSet();
  for (final group in _regionalSearchGroups) {
    if (terms.any(
      (q) => group.any((s) => q.contains(normalizeForFoodSearch(s))),
    )) {
      terms.addAll(group.map(normalizeForFoodSearch));
    }
  }
  final seen = <String>{};
  final result = foods
      .where(
        (f) =>
            validScanFood(f) &&
            !disabled.contains(f.id) &&
            !disabled.contains(f.canonicalKey) &&
            (terms.isEmpty || terms.any(f.matchesSearchQuery)) &&
            seen.add(f.canonicalKey),
      )
      .toList();
  int score(FoodItem f) =>
      [
        f.name,
        f.nameAr ?? '',
        f.nameKu ?? '',
        ...f.synonyms,
      ].map(normalizeForFoodSearch).any(terms.contains)
      ? 0
      : 1;
  result.sort((a, b) {
    final s = score(a).compareTo(score(b));
    return s == 0 ? a.name.compareTo(b.name) : s;
  });
  return result;
}
