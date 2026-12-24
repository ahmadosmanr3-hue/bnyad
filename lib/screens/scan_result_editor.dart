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

  Future<bool> replaceList() async =>
      draft.items.isEmpty ||
      await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(s.reset),
              content: Text(s.modeHint),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(s.cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(s.change),
                ),
              ],
            ),
          ) ==
          true;

  Future<void> choose({
    int? index,
    int? pendingIndex,
    Map<String, dynamic>? candidate,
    bool whole = false,
    bool companion = false,
    String? observationQuery,
    String? catalogId,
  }) async {
    FocusScope.of(context).unfocus();
    final initial = [
      if (candidate != null)
        for (final lang in ['en', 'ar', 'ku'])
          if (candidate[lang] is String) candidate[lang] as String,
      ?observationQuery,
    ];
    final preferred = catalogId ?? candidate?['catalogId'];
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
          if (query.isEmpty &&
              suggested != null &&
              validScanFood(suggested) &&
              !widget.disabled.contains(suggested.id) &&
              !widget.disabled.contains(suggested.canonicalKey)) {
            results.removeWhere(
              (f) => f.canonicalKey == suggested.canonicalKey,
            );
            results.insert(0, suggested);
          }
          final others = [
            for (final (i, p) in draft.items.indexed)
              if (i != index) p.food,
          ];
          final allowed = !companion && (whole || draft.mode == 'dish')
              ? results
              : results
                    .where((f) => !scanFoodsOverlap([...others, f]))
                    .toList();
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
                                title: Text(f.getLocalizedName(widget.lang)),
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
    final isWhole = !companion && (whole || draft.mode == 'dish');
    if (isWhole && index == null && !await replaceList()) return;
    if (!mounted) return;
    final duplicate = draft.items.indexWhere(
      (p) => p.food.canonicalKey == chosen.canonicalKey,
    );
    if (!isWhole && duplicate >= 0 && duplicate != index) {
      setState(() => error = s.invalid);
      return;
    }
    change(() {
      // A new food identity does not inherit an unrelated g or mL quantity.
      final amount =
          index != null &&
              draft.items[index].food.nutritionUnit == chosen.nutritionUnit
          ? draft.items[index].amount
          : isWhole && !chosen.isLiquid
          ? draft.weighedGrams
          : null;
      final portion = ScanFoodPortion(chosen, amount);
      if (isWhole) {
        draft.mode = 'dish';
        draft.items.clear();
        draft.pending.clear();
        draft.items.add(portion);
        draft.title = chosen.getLocalizedName(widget.lang);
        title.text = draft.title;
      } else if (index != null) {
        draft.items[index] = portion;
        draft.settleMode();
      } else {
        draft.mode = 'components';
        draft.items.add(portion);
      }
      if (!isWhole && pendingIndex != null) {
        draft.pending.removeAt(pendingIndex);
      }
    });
    await editPortion(draft.items.indexWhere((p) => p.food.id == chosen.id));
  }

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
                          item.food.getLocalizedName(widget.lang),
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

  Widget visualReview(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        if (draft.visualSummary.isNotEmpty) Text(draft.visualSummary),
        Text(
          s.tr(
            'Hidden ingredients, cooking oils and allergens cannot be verified from photos.',
            'لا يمكن التحقق من المكونات المخفية أو زيوت الطهي أو مسببات الحساسية من الصور.',
            'پێکهاتە شاراوەکان، ڕۆنی لێنان و هۆکارەکانی هەستیاری بە وێنە پشتڕاست ناکرێنەوە.',
          ),
          style: theme.textTheme.bodySmall,
        ),
        if (draft.visualKind == 'prepared' &&
            draft.items.isEmpty &&
            draft.mode == 'dish')
          Text(
            s.tr(
              'Choose a whole dish and enter its serving, or switch to ingredients you can confirm.',
              'اختر طبقاً كاملاً وأدخل حصته، أو انتقل إلى المكونات التي يمكنك تأكيدها.',
              'خواردنێکی تەواو هەڵبژێرە و پشکەکەی بنووسە، یان بچۆ بۆ ئەو پێکهاتانەی دەتوانیت پشتڕاستیان بکەیتەوە.',
            ),
          ),
        for (final (i, observation) in draft.observations.indexed)
          ListTile(
            key: ValueKey('scan-observation-$i'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              observation.supported
                  ? Icons.visibility_outlined
                  : Icons.help_outline,
            ),
            title: Text(observation.name),
            subtitle: Text(
              [
                observation.supported
                    ? s.tr(
                        'Visible in photo',
                        'ظاهر في الصورة',
                        'لە وێنەدا دیارە',
                      )
                    : s.tr(
                        'Uncertain identity',
                        'النوع غير مؤكد',
                        'جۆرەکە دڵنیا نییە',
                      ),
                if (observation.evidence.isNotEmpty) observation.evidence,
              ].join(' · '),
            ),
            trailing:
                draft.mode == 'components' &&
                    !draft.items.any((p) => p.food.id == observation.catalogId)
                ? IconButton(
                    tooltip: s.add,
                    onPressed: draft.items.length >= 15
                        ? null
                        : () => choose(
                            observationQuery: observation.name,
                            catalogId: observation.catalogId,
                          ),
                    icon: const Icon(Icons.add_circle_outline),
                  )
                : null,
          ),
      ],
    );
  }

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

  Widget scanSummary() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final grams = draft.plateGrams;
    final totals = draft.totals;
    final meals = {
      'breakfast': s.tr('Breakfast', 'فطور', 'نانی بەیانی'),
      'lunch': s.tr('Lunch', 'غداء', 'نانی نیوەڕۆ'),
      'dinner': s.tr('Dinner', 'عشاء', 'نانی ئێوارە'),
      'snacks': s.tr('Snacks', 'وجبات خفيفة', 'سووکە ژەم'),
    };
    return Container(
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(22),
      ),
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 4,
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                draft.partial
                    ? s.tr('Partial estimate', 'تقدير جزئي', 'خەمڵاندنی بەشەکی')
                    : s.tr(
                        'Estimated nutrition',
                        'قيمة غذائية تقديرية',
                        'بەهای خۆراکی خەمڵێنراو',
                      ),
                style: theme.textTheme.labelLarge,
              ),
              if (draft.visualKind != null)
                PopupMenuButton<String>(
                  key: const ValueKey('scan-meal'),
                  tooltip: s.tr('Choose meal', 'اختر وجبة', 'ژەم هەڵبژێرە'),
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
                          meals[draft.mealType] ??
                              s.tr('Choose meal', 'اختر وجبة', 'ژەم هەڵبژێرە'),
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: accent,
                          ),
                        ),
                        Icon(Icons.expand_more, color: accent, size: 20),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              numeric(
                '${number(totals['calories']!)} kcal',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),

              if (grams != null)
                TextButton.icon(
                  key: const ValueKey('scan-edit-total'),
                  onPressed: () => setPlateWeight(grams),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: numeric(
                    '${draft.items.any((p) => p.estimate != null && !p.estimate!.weighed && p.estimate!.amount == p.amount) ? "≈ " : ""}${number(grams)} g',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              if (draft.items.length == 1)
                Builder(
                  builder: (_) {
                    final item = draft.items.single;
                    final estimate = item.estimate;
                    final approx =
                        estimate != null &&
                        item.amount == estimate.amount &&
                        !estimate.weighed;
                    return TextButton.icon(
                      key: const ValueKey('scan-quick-edit'),
                      onPressed: () => editPortion(0),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: numeric(
                        '${approx ? "≈ " : ""}${number(item.amount!)} ${item.food.isLiquid ? "mL" : "g"}',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
          if (draft.items.length == 1)
            Builder(
              builder: (_) {
                final item = draft.items.single;
                final estimate = item.estimate;
                if (estimate == null) return const SizedBox.shrink();
                if (item.amount != estimate.amount) {
                  return Text(
                    s.tr('Edited portion', 'حصة معدّلة', 'پشکی دەستکاریکراو'),
                    style: theme.textTheme.bodySmall,
                  );
                }
                if (estimate.weighed) {
                  return Text(
                    s.tr('Weighed', 'مقاس', 'پێوانەکراو'),
                    style: theme.textTheme.bodySmall,
                  );
                }
                return Text(
                  '${s.tr("Estimated range", "النطاق التقديري", "مەودای خەمڵاندن")} · ${ltrFragment("${number(estimate.low)}–${number(estimate.high)} ${item.food.isLiquid ? 'mL' : 'g'}")}',
                  style: theme.textTheme.bodySmall,
                );
              },
            ),
          if (draft.items.length > 1 && grams == null)
            Wrap(
              spacing: 10,
              runSpacing: 6,
              children: [
                for (final (i, item) in draft.items.indexed)
                  TextButton.icon(
                    onPressed: () => editPortion(i),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: Text(
                      '${item.food.getLocalizedName(widget.lang)} · ${ltrFragment("${number(item.amount!)} ${item.food.isLiquid ? 'mL' : 'g'}")}',
                    ),
                  ),
              ],
            ),
          const Divider(height: 14),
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
          if (grams != null) ...[
            const Divider(height: 22),
            Text(
              s.tr(
                'Your portion · scales all components',
                'حصتك · تعدّل جميع المكونات بالتناسب',
                'پشکەکەت · بڕی هەموو پێکهاتەکان بە ڕێژە دەگۆڕێت',
              ),
              style: theme.textTheme.bodySmall,
            ),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  IconButton(
                    key: const ValueKey('plate-minus'),
                    tooltip: '− 10 g',
                    onPressed: grams > 10 ? () => resize(grams - 10) : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Expanded(
                    child: TextButton(
                      key: const ValueKey('plate-edit'),
                      onPressed: () => setPlateWeight(grams),
                      child: numeric(
                        '${number(grams)} g',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('plate-plus'),
                    tooltip: '+ 10 g',
                    onPressed: grams <= 2490 ? () => resize(grams + 10) : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ),
            if (draft.items.every((p) => p.estimate != null))
              Wrap(
                alignment: WrapAlignment.spaceEvenly,
                children: [
                  for (final (ratio, label) in [
                    (.5, '½'),
                    (.75, '¾'),
                    (1.0, '1×'),
                  ])
                    TextButton(
                      key: ValueKey('plate-$label'),
                      style: TextButton.styleFrom(foregroundColor: accent),
                      onPressed: () => resize(
                        draft.items.fold<double>(
                              0,
                              (n, p) => n + p.estimate!.amount,
                            ) *
                            ratio,
                      ),
                      child: Text(label),
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget nutrients() {
    final data = <String, double>{};
    final labels = {
      'iron': s.tr('Iron', 'حديد', 'ئاسن'),
      'zinc': s.tr('Zinc', 'زنك', 'زینک'),
      'calcium': s.tr('Calcium', 'كالسيوم', 'کالسیۆم'),
      'potassium': s.tr('Potassium', 'بوتاسيوم', 'پۆتاسیۆم'),
      'vitC': s.tr('Vitamin C', 'فيتامين ج', 'ڤیتامینی سی'),
    };
    for (final key in labels.keys) {
      if (draft.items.every((p) => p.food.micros.containsKey(key))) {
        data[key] = draft.items.fold<double>(
          0,
          (n, p) =>
              n + p.food.micros[key]! * p.amount! / p.food.nutritionReferenceG,
        );
      }
    }
    if (data.isEmpty) return const SizedBox.shrink();
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(
        s.tr('More nutrients', 'عناصر غذائية إضافية', 'بەها خۆراکییەکانی تر'),
      ),
      children: [
        for (final entry in data.entries)
          ListTile(
            dense: true,
            title: Text(labels[entry.key]!),
            trailing: numeric('${entry.value.toStringAsFixed(2)} mg'),
          ),
      ],
    );
  }

  Widget portionCard(int i) {
    final item = draft.items[i];
    final amount = item.amount;
    final estimate = item.estimate;
    final unit = item.food.isLiquid ? 'mL' : 'g';
    final step = item.food.isLiquid ? 25.0 : 10.0;
    final limit = item.food.isLiquid ? 5000 : 2500;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final original = estimate != null && amount == estimate.amount;
    return Card(
      key: ValueKey('scan-item-$i'),
      margin: const EdgeInsets.only(bottom: 12),
      color: colors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.food.getLocalizedName(widget.lang),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  key: ValueKey('scan-remove-$i'),
                  tooltip: s.remove,
                  onPressed: () => change(() {
                    draft.items.removeAt(i);
                    draft.settleMode();
                  }),
                  icon: const Icon(Icons.close, size: 20),
                ),
              ],
            ),
            if (amount == null)
              Text(s.portion, style: TextStyle(color: colors.error)),
            if (original)
              Text(
                estimate.weighed
                    ? s.tr('Weighed portion', 'وزن مقاس', 'کێشی پێوانەکراو')
                    : s.tr(
                        'Estimated portion',
                        'الكمية التقديرية',
                        'بڕی خەمڵێنراو',
                      ),
                style: theme.textTheme.labelMedium,
              ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 4,
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (amount != null)
                        IconButton(
                          key: ValueKey('scan-minus-$i'),
                          tooltip: '− ${number(step)} $unit',
                          onPressed: amount <= step
                              ? null
                              : () => change(() => item.amount = amount - step),
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                      TextButton(
                        key: ValueKey('scan-portion-$i'),
                        onPressed: () => editPortion(i),
                        child: numeric(
                          amount == null
                              ? '— $unit'
                              : '${original && !estimate.weighed ? '≈ ' : ''}${number(amount)} $unit',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: accent,
                          ),
                        ),
                      ),
                      if (amount != null)
                        IconButton(
                          key: ValueKey('scan-plus-$i'),
                          tooltip: '+ ${number(step)} $unit',
                          onPressed: amount + step > limit
                              ? null
                              : () => change(() => item.amount = amount + step),
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                    ],
                  ),
                ),
                if (amount != null)
                  numeric(
                    '${number(item.totals['calories']!)} kcal',
                    style: theme.textTheme.titleMedium,
                  ),
              ],
            ),
            if (original && !estimate.weighed) ...[
              Wrap(
                spacing: 8,
                children: [
                  numeric(
                    '${number(estimate.low)}–${number(estimate.high)} $unit',
                    style: theme.textTheme.labelMedium,
                  ),
                  if (estimate.basis.isNotEmpty)
                    Text(estimate.basis, style: theme.textTheme.bodySmall),
                ],
              ),
            ],
            if (amount != null &&
                (draft.items.length > 1 || draft.visualKind == null)) ...[
              const SizedBox(height: 10),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: .07),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 6,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceAround,
                    runSpacing: 8,
                    spacing: 6,
                    children: [
                      for (final entry in [
                        ('protein', s.protein),
                        ('carbs', s.carbs),
                        ('fat', s.fat),
                      ])
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(entry.$2, style: theme.textTheme.labelMedium),
                            numeric(
                              '${number(item.totals[entry.$1]!)} g',
                              style: theme.textTheme.titleSmall,
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: accent),
                  onPressed: () => editPortion(i),
                  icon: const Icon(Icons.straighten, size: 17),
                  label: Text(s.portion),
                ),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: accent),
                  key: ValueKey('scan-change-$i'),
                  onPressed: () => choose(index: i),
                  child: Text(s.change),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> save() async {
    if (saving || !draft.valid || !draft.confirmed) return;
    FocusScope.of(context).unfocus();
    setState(() {
      saving = true;
      error = null;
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

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final colors = Theme.of(context).colorScheme;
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
                          horizontal: 12,
                          vertical: 8,
                        ),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        children: [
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
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              if (widget.photo != null) ...[
                                Semantics(
                                  button: true,
                                  label: s.tr(
                                    'View meal photo',
                                    'عرض صورة الوجبة',
                                    'پیشاندانی وێنەی ژەم',
                                  ),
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
                                                child: Image.memory(
                                                  widget.photo!,
                                                  fit: BoxFit.contain,
                                                ),
                                              ),
                                            ),
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(dialog),
                                              child: Text(
                                                MaterialLocalizations.of(
                                                  dialog,
                                                ).closeButtonLabel,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(14),
                                      child: Image.memory(
                                        widget.photo!,
                                        width: 64,
                                        height: 64,
                                        cacheWidth: 220,
                                        fit: BoxFit.cover,
                                        excludeFromSemantics: true,
                                        errorBuilder: (_, _, _) =>
                                            const SizedBox.shrink(),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                              ],
                              Expanded(
                                child: TextField(
                                  key: const ValueKey('scan-title'),
                                  controller: title,
                                  textInputAction: TextInputAction.done,
                                  onTapOutside: (_) =>
                                      FocusScope.of(context).unfocus(),
                                  maxLength: 200,
                                  minLines: 1,
                                  maxLines: 3,
                                  onChanged: (v) =>
                                      change(() => draft.title = v),
                                  decoration: InputDecoration(
                                    labelText: s.mealName,
                                    suffixIcon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                    ),
                                    border: const OutlineInputBorder(),
                                    counterText: '',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (draft.valid)
                            Semantics(
                              container: true,
                              key: const ValueKey("scan-estimates"),
                              child: scanSummary(),
                            ),
                          ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: Text(
                              s.review,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            leading: const Icon(Icons.info_outline, size: 20),
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(
                                  '${s.estimate}\n${s.modeHint}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final mode in ['dish', 'components'])
                                ChoiceChip(
                                  key: ValueKey('scan-mode-$mode'),
                                  label: Text(
                                    mode == 'dish' ? s.dish : s.components,
                                  ),
                                  selected: draft.mode == mode,
                                  onSelected: (_) async {
                                    if (draft.mode == mode ||
                                        !await replaceList() ||
                                        !mounted) {
                                      return;
                                    }
                                    change(() {
                                      draft.mode = mode;
                                      draft.items.clear();
                                      draft.partial = false;
                                    });
                                  },
                                ),
                            ],
                          ),
                          if (draft.visualKind != null && draft.items.isEmpty)
                            visualReview(context),
                          if (draft.items.isNotEmpty)
                            const SizedBox(height: 10),
                          if (draft.partial && draft.items.isNotEmpty)
                            Text(
                              s.tr(
                                'Partial estimate. Review foods excluded from the total below.',
                                'التقدير جزئي. راجع أدناه الأطعمة غير المشمولة في المجموع.',
                                'خەمڵاندنەکە بەشەکییە. لە خوارەوە ئەو خواردنانە بپشکنە کە لە کۆی گشتیدا نین.',
                              ),
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                          if (draft.items.isEmpty &&
                              draft.candidates.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Text(
                              s.possible,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            for (var i = 0; i < draft.candidates.length; i++)
                              Card(
                                child: ListTile(
                                  key: ValueKey('scan-candidate-$i'),
                                  dense: true,
                                  title: Text(
                                    (draft.candidates[i][widget.lang == 'ckb'
                                                ? 'ku'
                                                : widget.lang] ??
                                            draft.candidates[i]['en'] ??
                                            '')
                                        .toString(),
                                  ),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () => choose(
                                    candidate: draft.candidates[i],
                                    whole: true,
                                  ),
                                ),
                              ),
                          ],
                          if (draft.items.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Text(s.empty),
                            ),
                          for (var i = 0; i < draft.pending.length; i++)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(s.pending),
                                    Text(
                                      draft.pending[i].isEmpty
                                          ? s.choose
                                          : draft.pending[i],
                                    ),
                                    Wrap(
                                      spacing: 8,
                                      children: [
                                        TextButton(
                                          onPressed: () =>
                                              choose(pendingIndex: i),
                                          child: Text(s.change),
                                        ),
                                        TextButton(
                                          onPressed: () => change(
                                            () => draft.pending.removeAt(i),
                                          ),
                                          child: Text(s.remove),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          for (var i = 0; i < draft.items.length; i++)
                            portionCard(i),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: accent,
                            ),
                            key: const ValueKey('scan-add'),
                            onPressed: draft.items.length >= 15
                                ? null
                                : () => choose(whole: draft.mode == 'dish'),
                            icon: const Icon(Icons.add),
                            label: Text(
                              draft.mode == 'dish' ? s.choose : s.add,
                            ),
                          ),
                          if (draft.mode == 'dish' && draft.items.isNotEmpty)
                            TextButton.icon(
                              key: const ValueKey('scan-add-side'),
                              style: TextButton.styleFrom(
                                foregroundColor: accent,
                              ),
                              onPressed: () => choose(companion: true),
                              icon: const Icon(Icons.local_drink_outlined),
                              label: Text(s.addSide),
                            ),
                          if (draft.items.isNotEmpty &&
                              draft.visualKind != null)
                            ExpansionTile(
                              key: const ValueKey('scan-evidence'),
                              initiallyExpanded: draft.partial,
                              tilePadding: EdgeInsets.zero,
                              leading: const Icon(Icons.visibility_outlined),
                              title: Text(
                                s.tr(
                                  'Visible foods & uncertainties',
                                  'الأطعمة الظاهرة وما يصعب تحديده',
                                  'خواردنە دیارەکان و گومانەکان',
                                ),
                              ),
                              children: [visualReview(context)],
                            ),
                          if (draft.valid && !draft.partial) nutrients(),
                          if (!draft.valid && draft.items.isNotEmpty)
                            Text(
                              s.invalid,
                              style: TextStyle(color: colors.error),
                            ),
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight:
                      (MediaQuery.sizeOf(context).height -
                              MediaQuery.viewInsetsOf(context).bottom)
                          .clamp(0.0, double.infinity) *
                      .44,
                ),
                child: SingleChildScrollView(
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Center(
                        heightFactor: 1,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 840),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!keyboard &&
                                  draft.items.isNotEmpty &&
                                  draft.items.every(
                                    (p) => p.amount != null,
                                  )) ...[
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        draft.partial
                                            ? s.tr(
                                                'Included items',
                                                'الأطعمة المحسوبة',
                                                'خواردنە ژمێردراوەکان',
                                              )
                                            : s.total,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleSmall,
                                      ),
                                    ),
                                    numeric(
                                      '${number(draft.totals['calories']!)} kcal',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleMedium,
                                    ),
                                  ],
                                ),
                              ],
                              if (error != null)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    error!,
                                    key: const ValueKey('scan-save-error'),
                                    style: TextStyle(color: colors.error),
                                  ),
                                ),
                              if (!keyboard)
                                CheckboxListTile(
                                  key: const ValueKey('scan-confirm'),
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(s.confirm),
                                  value: draft.confirmed,
                                  onChanged: saving || !draft.valid
                                      ? null
                                      : (v) => setState(
                                          () => draft.confirmed = v == true,
                                        ),
                                ),
                              FilledButton.icon(
                                key: const ValueKey('scan-save'),
                                onPressed:
                                    !saving && draft.valid && draft.confirmed
                                    ? save
                                    : null,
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
                                      ? s.tr(
                                          'Saving…',
                                          'جارٍ الحفظ…',
                                          'تۆمارکردن…',
                                        )
                                      : s.log,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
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
