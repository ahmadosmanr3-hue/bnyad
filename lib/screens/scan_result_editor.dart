import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'dart:typed_data';
import 'package:nutrify/l10n/localized_numbers.dart';
import 'package:flutter/material.dart';
import 'package:nutrify/l10n/scan_result_strings.dart';
import 'package:nutrify/models/food_item.dart';
import 'package:nutrify/models/scan_meal_draft.dart';
import 'package:nutrify/widgets/portion_editor.dart';

/// A separate route keeps the scanner's bottom navigation out of the review
/// controls. All food choices come from the active catalog, never model macros.
class ScanResultEditor extends StatefulWidget {
  const ScanResultEditor({
    super.key,
    required this.draft,
    required this.foods,
    required this.disabled,
    required this.lang,
    required this.onSave,
    this.photo,
    this.simulated = false,
  });
  final ScanMealDraft draft;
  final Map<String, FoodItem> foods;
  final Set<String> disabled;
  final String lang;
  final Future<bool> Function(ScanMealDraft) onSave;
  final Uint8List? photo;
  final bool simulated;
  @override
  State<ScanResultEditor> createState() => _ScanResultEditorState();
}

class _ScanResultEditorState extends State<ScanResultEditor> {
  ScanMealDraft get draft => widget.draft;
  ScanResultStrings get s => ScanResultStrings(widget.lang);
  late final title = TextEditingController(text: draft.title);
  bool saving = false;
  String? error;
  @override
  void didUpdateWidget(covariant ScanResultEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.foods, widget.foods)) return;
    draft.confirmed = false;
    for (final portion in [...draft.items]) {
      final current = widget.foods[portion.food.id];
      if (current == null ||
          !validScanFood(current) ||
          widget.disabled.contains(current.id) ||
          widget.disabled.contains(current.canonicalKey) ||
          current.nutritionUnit != portion.food.nutritionUnit) {
        draft.pending.add(portion.food.getLocalizedName(widget.lang));
        draft.items.remove(portion);
      } else {
        if (portion.food != current) portion.estimate = null;
        portion.food = current;
      }
    }
  }

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  void change(VoidCallback action) => setState(() {
    error = null;
    action();
    draft.confirmed = false;
  });
  String number(double n) => n.toStringAsFixed(n == n.roundToDouble() ? 0 : 1);
  Widget numeric(String value, {TextStyle? style}) =>
      Text(value, textDirection: TextDirection.ltr, style: style);

  Future<void> choose({
    int? index,
    int? pendingIndex,
    Map<String, dynamic>? candidate,
    ScanObservation? observation,
  }) async {
    FocusScope.of(context).unfocus();
    final others = [
      for (final (i, p) in draft.items.indexed)
        if (i != index) p.food,
    ];
    bool fits(FoodItem f) =>
        others.isEmpty || !scanFoodsOverlap([...others, f]);
    final preferred = observation?.catalogId ?? candidate?['catalogId'];
    // The scan already matched this food by name, so only its amount is asked.
    final known = observation != null || candidate?['supported'] == true
        ? widget.foods[preferred]
        : null;
    if (known != null && usable(known) && fits(known)) {
      return useFood(known, observation: observation);
    }
    final initial = [
      if (candidate != null)
        for (final lang in ['en', 'ar', 'ku'])
          if (candidate[lang] is String) candidate[lang] as String,
      ?observation?.name,
    ];
    var query = '';
    final chosen = await showModalBottomSheet<FoodItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, update) {
          final results = scanCatalogMatches(
            widget.foods.values,
            widget.disabled,
            query.isEmpty ? initial : [query],
          );
          final suggested = widget.foods[preferred];
          if (query.isEmpty && suggested != null && usable(suggested)) {
            results.removeWhere(
              (f) => f.canonicalKey == suggested.canonicalKey,
            );
            results.insert(0, suggested);
          }
          final allowed = results.where(fits).toList();
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(sheet).bottom,
            ),
            child: SizedBox(
              height: MediaQuery.sizeOf(sheet).height * .78,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.choose,
                            style: Theme.of(sheet).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          tooltip: s.cancel,
                          onPressed: () => Navigator.pop(sheet),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      key: const ValueKey('scan-search'),
                      onChanged: (q) => update(() => query = q),
                      decoration: InputDecoration(
                        labelText: s.search,
                        prefixIcon: const Icon(Icons.search),
                        helperText: initial.isEmpty ? null : initial.first,
                        helperMaxLines: 2,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  Expanded(
                    child: allowed.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(s.noMatches),
                            ),
                          )
                        : ListView.builder(
                            itemCount: allowed.length,
                            itemBuilder: (context, i) {
                              final f = allowed[i];
                              return ListTile(
                                key: ValueKey('scan-food-${f.id}'),
                                title: Text(scanFoodName(f, widget.lang)),
                                subtitle: Text(
                                  '${number(f.calories)} kcal / ${number(f.nutritionReferenceG)} ${f.nutritionUnit}',
                                  textDirection: TextDirection.ltr,
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.pop(sheet, f),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (chosen == null || !mounted) return;
    await useFood(
      chosen,
      index: index,
      pendingIndex: pendingIndex,
      observation: observation,
    );
  }

  bool usable(FoodItem f) =>
      validScanFood(f) &&
      !widget.disabled.contains(f.id) &&
      !widget.disabled.contains(f.canonicalKey);

  /// Adds or replaces one food, then asks for its amount.
  Future<void> useFood(
    FoodItem chosen, {
    int? index,
    int? pendingIndex,
    ScanObservation? observation,
  }) async {
    final duplicate = draft.items.indexWhere(
      (p) => p.food.canonicalKey == chosen.canonicalKey,
    );
    if (duplicate >= 0 && duplicate != index) {
      setState(() => error = s.duplicate);
      return;
    }
    final alone =
        draft.items.isEmpty || (index != null && draft.items.length == 1);
    change(() {
      // A new food identity does not inherit an unrelated g or mL quantity.
      final amount =
          index != null &&
              draft.items[index].food.nutritionUnit == chosen.nutritionUnit
          ? draft.items[index].amount
          : alone && draft.visualKind != 'separate' && !chosen.isLiquid
          ? draft.weighedGrams
          : null;
      final portion = ScanFoodPortion(chosen, amount);
      if (index != null) {
        draft.forget(draft.items[index].food);
        draft.items[index] = portion;
      } else {
        draft.items.add(portion);
      }
      // The only food on the plate also names the meal.
      if (alone && (index != null || draft.visualKind != 'separate')) {
        draft.title = scanFoodName(chosen, widget.lang);
        title.text = draft.title;
      }
      if (pendingIndex != null) draft.pending.removeAt(pendingIndex);
      if (observation != null) draft.observations.remove(observation);
      settle();
    });
    await editPortion(draft.items.indexWhere((p) => p.food.id == chosen.id));
  }

  void settle() {
    draft.mode = 'components';
    draft.settleMode();
    if (draft.uncounted(widget.foods).isEmpty) draft.partial = false;
  }

  void removeFood(int i) => change(() {
    draft.forget(draft.items.removeAt(i).food);
    settle();
  });

  Future<void> editPortion(int i) async {
    final item = draft.items[i];
    double? amount = item.amount;
    // Empty initial quantities must be explicitly supplied, rather than
    // presenting an invented 100 g as an AI portion estimate.
    final result = await showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, update) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheet).bottom,
          ),
          child: SizedBox(
            height: MediaQuery.sizeOf(sheet).height * .86,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          scanFoodName(item.food, widget.lang),
                          style: Theme.of(sheet).textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: s.cancel,
                        onPressed: () => Navigator.pop(sheet),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        PortionEditor(
                          food: item.food,
                          lang: widget.lang,
                          amount: amount ?? 0,
                          onChanged: (v) => update(() => amount = v),
                        ),
                        const SizedBox(height: 12),
                        if (amount != null && amount! > 0)
                          macros(ScanFoodPortion(item.food, amount).totals),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        key: const ValueKey('scan-apply-portion'),
                        onPressed:
                            amount != null &&
                                amount!.isFinite &&
                                amount! > 0 &&
                                amount! <= 10000
                            ? () {
                                FocusScope.of(sheet).unfocus();
                                Navigator.pop(sheet, amount);
                              }
                            : null,
                        child: Text(s.apply),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (result != null && mounted) change(() => item.amount = result);
  }

  Widget macros(Map<String, double> totals, {bool summary = false}) =>
      LayoutBuilder(
        builder: (context, constraints) => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in [
              ('calories', s.calories, 'kcal'),
              ('protein', s.protein, 'g'),
              ('carbs', s.carbs, 'g'),
              ('fat', s.fat, 'g'),
            ])
              SizedBox(
                width: (constraints.maxWidth - 8) / 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.$2,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    numeric(
                      '${number(totals[entry.$1]!)} ${entry.$3}',
                      style: summary
                          ? Theme.of(context).textTheme.titleMedium
                          : Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
          ],
        ),
      );

  Color get accent => Theme.of(context).brightness == Brightness.light
      ? const Color(0xff006456)
      : const Color(0xff79e8c3);

  Future<void> setPlateWeight(double grams) async {
    double? next = grams;
    final target = await showDialog<double>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: Text(s.tr('Your portion', 'حصتك', 'پشکەکەت')),
          content: TextFormField(
            key: const ValueKey('scan-plate-weight'),
            initialValue: number(grams),
            autofocus: true,
            textDirection: TextDirection.ltr,
            textInputAction: TextInputAction.done,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              suffixText: 'g',
              helperText: '0.1 – 2500 g',
              errorText: next == null ? s.invalid : null,
              errorMaxLines: 4,
            ),
            onChanged: (value) => update(() {
              final n = parseLocalizedDouble(value);
              next = n != null && n >= .1 && n <= 2500 ? n : null;
            }),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: next == null
                  ? null
                  : () => Navigator.pop(dialog, next),
              child: Text(s.apply),
            ),
          ],
        ),
      ),
    );
    if (mounted && target != null) resize(target);
  }

  void resize(double target) => change(() {
    if (!draft.scalePlate(target)) error = s.invalid;
  });

  String unitOf(ScanFoodPortion item) => item.food.isLiquid ? 'mL' : 'g';
  bool approximate(ScanFoodPortion item) =>
      item.estimate != null &&
      !item.estimate!.weighed &&
      item.estimate!.amount == item.amount;
  bool get counted =>
      draft.items.isNotEmpty && draft.items.every((p) => p.amount != null);

  Widget mealMenu() {
    final theme = Theme.of(context);
    final meals = {
      'breakfast': s.tr('Breakfast', 'فطور', 'نانی بەیانی'),
      'lunch': s.tr('Lunch', 'غداء', 'نانی نیوەڕۆ'),
      'dinner': s.tr('Dinner', 'عشاء', 'نانی ئێوارە'),
      'snacks': s.tr('Snacks', 'وجبات خفيفة', 'سووکە ژەم'),
    };
    final choose = s.tr('Choose meal', 'اختر وجبة', 'ژەم هەڵبژێرە');
    return PopupMenuButton<String>(
      key: const ValueKey('scan-meal'),
      tooltip: choose,
      initialValue: draft.mealType,
      onSelected: (value) => change(() => draft.mealType = value),
      itemBuilder: (_) => [
        for (final entry in meals.entries)
          PopupMenuItem(value: entry.key, child: Text(entry.value)),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              meals[draft.mealType] ?? choose,
              style: theme.textTheme.labelLarge?.copyWith(color: accent),
            ),
            Icon(Icons.expand_more, color: accent, size: 20),
          ],
        ),
      ),
    );
  }

  /// Minus, the amount itself (tap to type), plus. Always left to right.
  Widget stepper(int i, {bool large = false}) {
    final item = draft.items[i];
    final amount = item.amount;
    final unit = unitOf(item);
    final step = item.food.isLiquid ? 25.0 : 10.0;
    final limit = item.food.isLiquid ? 5000 : 2500;
    final theme = Theme.of(context);
    if (amount == null) {
      return TextButton.icon(
        key: ValueKey('scan-portion-$i'),
        style: TextButton.styleFrom(foregroundColor: accent),
        onPressed: () => editPortion(i),
        icon: const Icon(Icons.edit_outlined, size: 18),
        label: Text(s.addAmount),
      );
    }
    final value = TextButton(
      key: ValueKey('scan-portion-$i'),
      onPressed: () => editPortion(i),
      child: numeric(
        '${approximate(item) ? '≈ ' : ''}${number(amount)} $unit',
        style:
            (large ? theme.textTheme.titleLarge : theme.textTheme.titleMedium)
                ?.copyWith(fontWeight: FontWeight.w700, color: accent),
      ),
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: ValueKey('scan-minus-$i'),
            tooltip: '− ${number(step)} $unit',
            color: accent,
            onPressed: amount <= step
                ? null
                : () => change(() => item.amount = amount - step),
            icon: const Icon(Icons.remove_circle_outline),
          ),
          Flexible(
            child: large
                ? KeyedSubtree(
                    key: const ValueKey('scan-quick-edit'),
                    child: value,
                  )
                : value,
          ),
          IconButton(
            key: ValueKey('scan-plus-$i'),
            tooltip: '+ ${number(step)} $unit',
            color: accent,
            onPressed: amount + step > limit
                ? null
                : () => change(() => item.amount = amount + step),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }

  Widget changeButton(int i, {bool short = false}) => TextButton(
    key: ValueKey('scan-change-$i'),
    style: TextButton.styleFrom(foregroundColor: accent),
    onPressed: () => choose(index: i),
    child: Text(short ? s.changeShort : s.change),
  );
  Widget removeButton(int i) => IconButton(
    key: ValueKey('scan-remove-$i'),
    tooltip: s.remove,
    onPressed: () => removeFood(i),
    icon: const Icon(Icons.delete_outline, size: 20),
  );

  Widget scanSummary() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final grams = draft.plateGrams;
    final totals = draft.totals;
    final single = draft.items.length == 1 ? draft.items.single : null;
    return Container(
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(22),
      ),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              numeric(
                '${counted ? totals['calories']!.round() : '—'} kcal',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (draft.visualKind != null) mealMenu(),
            ],
          ),
          if (draft.partial) Text(s.partial, style: theme.textTheme.bodySmall),
          if (counted) ...[
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (key, label) in [
                  ('protein', s.protein),
                  ('carbs', s.carbs),
                  ('fat', s.fat),
                ])
                  Expanded(
                    child: MergeSemantics(
                      child: Column(
                        children: [
                          numeric(
                            '${number(totals[key]!)} g',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            label,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const Divider(height: 22),
          ],
          if (single != null) ...[
            Center(child: stepper(0, large: true)),
            if (approximate(single))
              Center(
                child: numeric(
                  '${single.estimate!.low.round()}–${single.estimate!.high.round()} ${unitOf(single)}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
          if (grams != null)
            Center(
              child: TextButton.icon(
                key: const ValueKey('scan-edit-total'),
                style: TextButton.styleFrom(foregroundColor: accent),
                onPressed: () => setPlateWeight(grams),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: numeric(
                  '${draft.items.any(approximate) ? '≈ ' : ''}${number(grams)} g',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          if (draft.canShare) ...[
            const SizedBox(height: 6),
            Text(
              s.eaten,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelLarge,
            ),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [
                  for (final (ratio, label) in [
                    (.5, '½'),
                    (.75, '¾'),
                    (1.0, '1×'),
                    (2.0, '2×'),
                  ])
                    ChoiceChip(
                      key: ValueKey('plate-$label'),
                      showCheckmark: false,
                      label: Text(label),
                      selected: draft.isShare(ratio),
                      onSelected: (_) => change(() {
                        if (!draft.share(ratio)) error = s.invalid;
                      }),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget nutrients() {
    final labels = {
      'iron': s.tr('Iron', 'حديد', 'ئاسن'),
      'zinc': s.tr('Zinc', 'زنك', 'زینک'),
      'calcium': s.tr('Calcium', 'كالسيوم', 'کالسیۆم'),
      'potassium': s.tr('Potassium', 'بوتاسيوم', 'پۆتاسیۆم'),
      'vitC': s.tr('Vitamin C', 'فيتامين ج', 'ڤیتامینی سی'),
    };
    // Only nutrients known for every food are added up.
    double sum(String key) => draft.items.fold(
      0,
      (n, p) =>
          n + p.food.micros[key]! * p.amount! / p.food.nutritionReferenceG,
    );
    return Column(
      children: [
        for (final entry in labels.entries)
          if (draft.items.every((p) => p.food.micros.containsKey(entry.key)))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(entry.value),
              trailing: numeric('${sum(entry.key).toStringAsFixed(2)} mg'),
            ),
      ],
    );
  }

  Widget heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 6),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
    ),
  );

  /// One outlined list, so several foods still read as one meal.
  Widget group(List<Widget> rows) {
    final line = Theme.of(context).colorScheme.outlineVariant;
    return Material(
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: line),
        borderRadius: BorderRadius.circular(18),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, row) in rows.indexed) ...[
            if (i > 0) Divider(height: 1, color: line),
            row,
          ],
        ],
      ),
    );
  }

  Widget foodRow(int i) {
    final item = draft.items[i];
    final theme = Theme.of(context);
    return Padding(
      key: ValueKey('scan-item-$i'),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 6, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  scanFoodName(item.food, widget.lang),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (item.amount != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: numeric(
                    '${item.totals['calories']!.round()} kcal',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              stepper(i),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [changeButton(i, short: true), removeButton(i)],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget choiceRow({
    required Key key,
    required String name,
    required VoidCallback? onTap,
    VoidCallback? onRemove,
    IconData icon = Icons.add_circle_outline,
  }) => ListTile(
    key: key,
    contentPadding: const EdgeInsetsDirectional.only(start: 14, end: 6),
    title: Text(name),
    onTap: onTap,
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: accent),
        if (onRemove != null)
          IconButton(
            tooltip: s.remove,
            onPressed: onRemove,
            icon: const Icon(Icons.close, size: 20),
          )
        else
          const SizedBox(width: 10),
      ],
    ),
  );

  String candidateName(Map<String, dynamic> candidate) =>
      (candidate[widget.lang == 'ckb' ? 'ku' : widget.lang] ??
              candidate['en'] ??
              '')
          .toString();

  Widget details() {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final seen = {
      for (final o in draft.observations) o.name,
    }.join(['ku', 'ckb', 'ar'].contains(widget.lang) ? '، ' : ', ');
    return ExpansionTile(
      key: const ValueKey('scan-evidence'),
      tilePadding: EdgeInsets.zero,
      shape: const Border(),
      collapsedShape: const Border(),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      title: Text(s.details, style: theme.textTheme.titleSmall),
      children: [
        if (draft.visualSummary.isNotEmpty) Text(draft.visualSummary),
        if (seen.isNotEmpty) Text('${s.seen}: $seen', style: small),
        for (final item in draft.items)
          if (item.estimate != null)
            Text(
              [
                scanFoodName(item.food, widget.lang),
                ltrFragment(
                  item.estimate!.weighed
                      ? '${number(item.estimate!.amount)} ${unitOf(item)}'
                      : '${item.estimate!.low.round()}–${item.estimate!.high.round()} ${unitOf(item)}',
                ),
                if (item.estimate!.basis.isNotEmpty) item.estimate!.basis,
              ].join(' · '),
              style: small,
            ),
        const SizedBox(height: 6),
        Text(s.hidden, style: small),
        if (counted && !draft.partial) nutrients(),
      ],
    );
  }

  Future<void> save() async {
    // Pressing "Confirm and Log" is the user's confirmation of this list.
    if (saving || !draft.valid) return;
    FocusScope.of(context).unfocus();
    setState(() {
      saving = true;
      error = null;
      draft.confirmed = true;
    });
    bool saved = false;
    try {
      saved = await widget.onSave(draft);
    } catch (_) {
      /* Keep edits for review. */
    }
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      saving = false;
      draft.confirmed = false;
      error = s.failed;
    });
  }

  Widget photo() => Semantics(
    button: true,
    label: s.tr('View meal photo', 'عرض صورة الوجبة', 'پیشاندانی وێنەی ژەم'),
    child: InkWell(
      onTap: () => showDialog<void>(
        context: context,
        builder: (dialog) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: InteractiveViewer(
                  child: Image.memory(widget.photo!, fit: BoxFit.contain),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: Text(MaterialLocalizations.of(dialog).closeButtonLabel),
              ),
            ],
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.memory(
          widget.photo!,
          width: 76,
          height: 76,
          cacheWidth: 260,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
    ),
  );

  Widget header() => Row(
    children: [
      if (widget.photo != null) ...[photo(), const SizedBox(width: 12)],
      Expanded(
        child: TextField(
          key: const ValueKey('scan-title'),
          controller: title,
          textInputAction: TextInputAction.done,
          onTapOutside: (_) => FocusScope.of(context).unfocus(),
          maxLength: 200,
          minLines: 1,
          maxLines: 3,
          onChanged: (v) => change(() => draft.title = v),
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          decoration: InputDecoration(
            hintText: s.mealName,
            filled: false,
            suffixIcon: const Icon(Icons.edit_outlined, size: 18),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            counterText: '',
          ),
        ),
      ),
    ],
  );

  List<Widget> content() {
    final colors = Theme.of(context).colorScheme;
    final missing = draft.uncounted(widget.foods);
    final names = <String>{};
    final candidates = [
      if (draft.items.isEmpty)
        for (final (i, c) in draft.candidates.indexed)
          if (candidateName(c).isNotEmpty &&
              names.add(candidateName(c).trim().toLowerCase()))
            (i, c),
    ];
    return [
      if (widget.simulated)
        Container(
          key: const ValueKey('scan-simulated'),
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.errorContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            s.simulated,
            style: TextStyle(
              color: colors.onErrorContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      header(),
      const SizedBox(height: 10),
      if (draft.items.isNotEmpty)
        Semantics(
          container: true,
          key: const ValueKey('scan-estimates'),
          child: scanSummary(),
        ),
      if (draft.items.length == 1)
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(child: changeButton(0)),
            removeButton(0),
          ],
        ),
      if (candidates.isNotEmpty) ...[
        heading(s.possible),
        group([
          for (final (i, candidate) in candidates)
            choiceRow(
              key: ValueKey('scan-candidate-$i'),
              name: candidateName(candidate),
              icon: Icons.chevron_right,
              onTap: () => choose(candidate: candidate),
            ),
        ]),
      ],
      if (missing.isNotEmpty) ...[
        heading(draft.items.isEmpty ? s.addAmounts : s.notCounted),
        group([
          for (final (i, seen) in missing.indexed)
            choiceRow(
              key: ValueKey('scan-observation-$i'),
              name: seen.name,
              onTap: draft.items.length >= 15
                  ? null
                  : () => choose(observation: seen),
              onRemove: () => change(() {
                draft.observations.removeWhere((o) => o.name == seen.name);
                if (draft.uncounted(widget.foods).isEmpty) {
                  draft.partial = false;
                }
              }),
            ),
        ]),
      ],
      if (draft.items.length > 1) ...[
        heading(s.foods),
        group([for (var i = 0; i < draft.items.length; i++) foodRow(i)]),
      ],
      if (draft.pending.isNotEmpty) ...[
        heading(s.pending),
        group([
          for (var i = 0; i < draft.pending.length; i++)
            choiceRow(
              key: ValueKey('scan-pending-$i'),
              name: draft.pending[i].isEmpty ? s.choose : draft.pending[i],
              icon: Icons.chevron_right,
              onTap: () => choose(pendingIndex: i),
              onRemove: () => change(() => draft.pending.removeAt(i)),
            ),
        ]),
      ],
      const SizedBox(height: 14),
      OutlinedButton.icon(
        key: ValueKey(
          draft.items.isNotEmpty && draft.mode == 'dish'
              ? 'scan-add-side'
              : 'scan-add',
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: accent,
          minimumSize: const Size.fromHeight(48),
        ),
        onPressed: draft.items.length >= 15 ? null : choose,
        icon: const Icon(Icons.add),
        label: Text(draft.items.isEmpty ? s.search : s.add),
      ),
      if (draft.visualKind != null || draft.items.isNotEmpty) details(),
      const SizedBox(height: 8),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final theme = Theme.of(context);
    final hint = draft.items.isEmpty
        ? s.empty
        : !counted
        ? s.amountNeeded
        : !draft.valid
        ? s.invalid
        : s.estimate;
    return PopScope(
      canPop: !saving,
      child: Directionality(
        textDirection: ['ku', 'ckb', 'ar'].contains(widget.lang)
            ? TextDirection.rtl
            : TextDirection.ltr,
        child: Scaffold(
          appBar: AppBar(title: Text(s.title)),
          body: Column(
            children: [
              Expanded(
                child: AbsorbPointer(
                  absorbing: saving,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 840),
                      child: ListView(
                        scrollCacheExtent: const ScrollCacheExtent.pixels(720),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        children: content(),
                      ),
                    ),
                  ),
                ),
              ),
              if (!keyboard)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 840),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            error ?? hint,
                            key: error == null
                                ? null
                                : const ValueKey('scan-save-error'),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: error != null || (counted && !draft.valid)
                                  ? theme.colorScheme.error
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 6),
                          FilledButton.icon(
                            key: const ValueKey('scan-save'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(50),
                            ),
                            onPressed: !saving && draft.valid ? save : null,
                            icon: saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.check),
                            label: Text(
                              saving
                                  ? s.tr('Saving…', 'جارٍ الحفظ…', 'تۆمارکردن…')
                                  : s.log,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
