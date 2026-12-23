import 'package:nutrify/screens/meal_camera.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nutrify/l10n/localized_numbers.dart';

typedef MealPhotoReview = (Uint8List, Uint8List?, Map<String, double>);
Future<MealPhotoReview?> showMealPhotoReview(
  BuildContext context, {
  required Uint8List initial,
  required ImageSource source,
  required ImagePicker picker,
  required String lang,
}) => showModalBottomSheet<MealPhotoReview>(
  context: context,
  isScrollControlled: true,
  builder: (context) {
    final theme = Theme.of(context);
    // The brand mint has too little contrast against the light sheet and
    // white button text. Limit the darker action color to the photo review.
    final colors = theme.brightness == Brightness.light
        ? theme.colorScheme.copyWith(
            primary: const Color(0xFF00664F),
            onPrimary: Colors.white,
          )
        : theme.colorScheme;
    return Theme(
      data: theme.copyWith(colorScheme: colors),
      child: _MealPhotoReview(
        initial: initial,
        source: source,
        picker: picker,
        lang: lang,
      ),
    );
  },
);

class _MealPhotoReview extends StatefulWidget {
  const _MealPhotoReview({
    required this.initial,
    required this.source,
    required this.picker,
    required this.lang,
  });
  final Uint8List initial;
  final ImageSource source;
  final ImagePicker picker;
  final String lang;
  @override
  State<_MealPhotoReview> createState() => _MealPhotoReviewState();
}

class _MealPhotoReviewState extends State<_MealPhotoReview> {
  late Uint8List top = widget.initial;
  Uint8List? side;
  bool picking = false, photoError = false;
  String? measureError;
  final measurements = {
    for (final key in ['capacityMl', 'depthCm', 'foodGrams'])
      key: TextEditingController(),
  };
  String tr(String en, String ar, String ku) => widget.lang == 'ar'
      ? ar
      : ['ku', 'ckb'].contains(widget.lang)
      ? ku
      : en;
  @override
  void dispose() {
    for (final controller in measurements.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext sheetContext) {
    Future<void> pick(bool second) async {
      setState(() {
        picking = true;
        photoError = false;
      });
      try {
        final photo = await pickMealPhoto(
          context,
          widget.picker,
          widget.source,
          widget.lang,
          side: second,
        );
        if (photo != null) {
          final bytes = await photo.readAsBytes();
          if (sheetContext.mounted) {
            setState(() {
              if (second) {
                side = bytes;
              } else {
                top = bytes;
                side =
                    null; // A new main capture invalidates the previous pairing.
                for (final c in measurements.values) {
                  c.clear();
                }
                measureError = null;
              }
            });
          }
        }
      } catch (_) {
        if (sheetContext.mounted) setState(() => photoError = true);
      } finally {
        if (sheetContext.mounted) setState(() => picking = false);
      }
    }

    final tooLarge = top.length + (side?.length ?? 0) > 1048576;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(sheetContext).height * .85,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            20 + MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr(
                  'Review the same meal',
                  'مراجعة الوجبة نفسها',
                  'پێداچوونەوەی هەمان ژەم',
                ),
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Text(
                tr(
                  'Show the rim and depth of the same portion in a side view.',
                  'أظهر حافة الوعاء وعمقه لنفس الحصة في الصورة الجانبية.',
                  'لە وێنەی تەنیشتدا لێوار و قووڵایی دەفری هەمان پشک پیشان بدە.',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final second in [false, true]) ...[
                    if (second) const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!second || side != null) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: ColoredBox(
                                color: Theme.of(
                                  context,
                                ).colorScheme.surfaceContainerHighest,
                                child: Image.memory(
                                  second ? side! : top,
                                  height: 145,
                                  fit: BoxFit.contain,
                                  semanticLabel: second
                                      ? tr('Side', 'جانب', 'تەنیشت')
                                      : tr('Top', 'أعلى', 'سەرەوە'),
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: picking ? null : () => pick(second),
                              child: Text(
                                second
                                    ? tr(
                                        'Retake side photo',
                                        'إعادة الصورة الجانبية',
                                        'وێنەی تەنیشت دووبارە بگرە',
                                      )
                                    : tr(
                                        'Retake top photo',
                                        'إعادة صورة الأعلى',
                                        'وێنەی سەرەوە دووبارە بگرە',
                                      ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                            if (second)
                              TextButton.icon(
                                onPressed: picking
                                    ? null
                                    : () => setState(() => side = null),
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                ),
                                label: Text(tr('Remove', 'إزالة', 'لابردن')),
                              ),
                          ] else
                            OutlinedButton(
                              onPressed: picking ? null : () => pick(true),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 145),
                                padding: const EdgeInsets.all(10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.add_a_photo_outlined,
                                    size: 30,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    tr(
                                      'Optional side photo',
                                      'صورة جانبية اختيارية',
                                      'وێنەی تەنیشت بە ئارەزوو',
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              Text(
                tr(
                  'Selected photos and optional measurements go to Google Gemini through BNYAD. Check the estimated amounts before saving.',
                  'تُرسل الصور والقياسات الاختيارية عبر بنياد إلى Google Gemini. راجع الكميات التقديرية قبل الحفظ.',
                  'وێنە و پێوانە ئارەزوومەندانەکان لە ڕێگەی BNYAD بۆ Google Gemini دەنێردرێن. پێش پاشەکەوتکردن بڕە خەمڵێنراوەکان بپشکنە.',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              ExpansionTile(
                key: const ValueKey('photo-measures'),
                tilePadding: EdgeInsets.zero,
                title: Text(
                  tr(
                    'Add a measurement (optional)',
                    'إضافة قياس (اختياري)',
                    'زیادکردنی پێوانە (بە ئارەزوو)',
                  ),
                ),
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final ml in [250, 330, 500])
                        ActionChip(
                          label: Text(
                            '$ml mL',
                            textDirection: TextDirection.ltr,
                          ),
                          onPressed: () => setState(
                            () => measurements['capacityMl']!.text = ml
                                .toString(),
                          ),
                        ),
                    ],
                  ),
                  ...measurements.entries.map(
                    (entry) => TextField(
                      controller: entry.value,
                      textInputAction: TextInputAction.done,
                      onTapOutside: (_) =>
                          FocusScope.of(sheetContext).unfocus(),
                      onSubmitted: (_) => FocusScope.of(sheetContext).unfocus(),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: switch (entry.key) {
                          'capacityMl' => tr(
                            'Container capacity (mL), not food volume',
                            'سعة الوعاء (مل)، وليست حجم الطعام',
                            'گنجایشی دەفر (مل)، نە قەبارەی خواردن',
                          ),
                          'depthCm' => tr(
                            'Container depth (cm)',
                            'عمق الوعاء (سم)',
                            'قووڵایی دەفر (سم)',
                          ),
                          _ => tr(
                            'Weighed food mass (g)',
                            'وزن الطعام المقاس (غ)',
                            'کێشی پێوانەکراوی خواردن (گ)',
                          ),
                        },
                      ),
                    ),
                  ),
                ],
              ),
              if (measureError != null) Text(measureError!),
              if (photoError)
                Text(
                  tr(
                    'Could not load the photo. Please try again.',
                    'تعذر تحميل الصورة. حاول مجددًا.',
                    'وێنەکە بار نەکرا. تکایە دووبارە هەوڵ بدەوە.',
                  ),
                ),
              if (picking) const LinearProgressIndicator(),
              if (tooLarge)
                Text(
                  tr(
                    'Photos together must be smaller than 1 MB. Retake smaller photos.',
                    'يجب أن يقل مجموع الصورتين عن 1 ميغابايت. أعد التقاط صور أصغر.',
                    'کۆی وێنەکان دەبێت لە ١ مێگابایت کەمتر بێت. وێنەی بچووکتر بگرە.',
                  ),
                ),
              FilledButton(
                onPressed: picking || tooLarge
                    ? null
                    : () {
                        final values = <String, double>{};
                        for (final entry in measurements.entries) {
                          if (entry.value.text.trim().isEmpty) continue;
                          final value = parseLocalizedDouble(entry.value.text);
                          final max = entry.key == 'capacityMl'
                              ? 20000
                              : entry.key == 'depthCm'
                              ? 100
                              : 10000;
                          if (value == null ||
                              !value.isFinite ||
                              value < .1 ||
                              value > max) {
                            setState(
                              () => measureError = tr(
                                'Check the measured values.',
                                'تحقق من القياسات.',
                                'پێوانەکان بپشکنە.',
                              ),
                            );
                            return;
                          }
                          values[entry.key] = value;
                        }
                        FocusScope.of(sheetContext).unfocus();
                        Navigator.pop(sheetContext, (top, side, values));
                      },
                child: Text(
                  tr('Analyze meal', 'تحليل الوجبة', 'شیکردنەوەی ژەم'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
