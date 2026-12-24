import 'dart:async';
import 'package:nutrify/screens/meal_camera.dart';
import 'package:nutrify/models/scan_meal_draft.dart';
import 'package:nutrify/screens/scan_result_editor.dart';
import 'package:nutrify/l10n/scan_result_strings.dart';
import 'package:nutrify/widgets/meal_photo_review.dart';
import 'dart:typed_data';
import 'package:nutrify/models/meal.dart';
import 'package:nutrify/widgets/ai_consent.dart';
import 'package:nutrify/utils/ai_strings.dart';
import 'package:flutter/material.dart';
import 'package:nutrify/l10n/localized_numbers.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:nutrify/providers/app_state.dart';
import 'package:nutrify/navigation/main_shell_tabs.dart';
import 'package:nutrify/models/log_entry.dart';
import 'package:nutrify/theme/app_theme.dart';
import 'package:nutrify/utils/ai_trilingual_strings.dart';
import 'package:nutrify/services/camera_access.dart';

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({
    super.key,
    this.picker,
    this.retryDelay = const Duration(minutes: 1),
  });
  final ImagePicker? picker;
  final Duration retryDelay;

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  late final ImagePicker _picker = widget.picker ?? ImagePicker();
  bool _isAnalyzing = false;
  bool _selecting = false;
  Map<String, dynamic>? _scannedFood;
  ScanMealDraft? _scanDraft;
  int? _scanOwner;
  Uint8List? _analyzingPhoto;
  // Keep failed captures in memory for an explicit retry within this account.
  (Uint8List, Uint8List?, Map<String, double>?)? _retryPhotos;
  double? _weighedGrams;
  String? _error;
  Uint8List? _scannedPhoto;
  // A failed attempt still counts toward the server's one-minute limit, so an
  // immediate retry could only be refused.
  Timer? _retryTimer;
  int _retrySeconds = 0;

  void _holdRetry() {
    _retryTimer?.cancel();
    _retrySeconds = widget.retryDelay.inSeconds;
    if (_retrySeconds <= 0) return;
    _retryTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || --_retrySeconds <= 0) timer.cancel();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }

  Future<void> _reviewScan({Uint8List? photo}) async {
    final state = context.read<AppState>();
    final owner = state.sessionAccountId;
    final scan = _scannedFood;
    if (scan == null || owner == null || owner != _scanOwner) return;
    await state.catalog.load();
    if (!mounted || owner != state.sessionAccountId) return;
    final draft = _scanDraft ??= ScanMealDraft.fromScan(
      scan,
      state.catalog.foods,
      state.catalog.disabled,
      state.lang,
    );
    draft.weighedGrams = _weighedGrams;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => Consumer<AppState>(
          builder: (_, current, _) => current.sessionAccountId != owner
              ? const Scaffold(body: Center(child: BackButton()))
              : ScanResultEditor(
                  photo: photo ?? _scannedPhoto,
                  draft: draft,
                  foods: current.catalog.foods,
                  disabled: current.catalog.disabled,
                  lang: state.lang,
                  simulated: scan['simulated'] == true,
                  onSave: (d) async {
                    if (state.sessionAccountId != owner ||
                        state.catalog.revision == null) {
                      return false;
                    }
                    return state.addReviewedScan(
                      d.toRequest(state.catalog.revision!, state.lang),
                    );
                  },
                ),
        ),
      ),
    );
    if (!mounted) return;
    if (saved == true) {
      setState(() {
        _scannedFood = null;
        _scanDraft = null;
      });
      state.setActiveTab(MainShellTab.foodLog);
    }
  }

  // Fridge scanner state
  bool _fridgeAnalyzing = false;
  Map<String, dynamic>? _fridgeResult;
  String? _fridgeError;
  String _selectedMealType = 'lunch';

  Future<void> _pickAndAnalyze(ImageSource source) async {
    if (_selecting || _isAnalyzing) return;
    _selecting = true;
    try {
      await _capture(source);
    } finally {
      _analyzingPhoto = null;
      _selecting = false;
    }
  }

  Future<void> _capture(ImageSource source) async {
    final state = context.read<AppState>();
    final owner = state.sessionAccountId;
    if (source == ImageSource.camera &&
        !await ensureCameraAccess(context, state.lang)) {
      return;
    }
    if (!mounted) return;
    if (!await ensureAiConsent(context, state) || !mounted) return;
    try {
      final XFile? image = await pickMealPhoto(
        context,
        _picker,
        source,
        state.lang,
      );
      if (image == null || !mounted) return;

      setState(() {
        _isAnalyzing = true;
        _scannedFood = null;
        _scanDraft = null;
        _retryPhotos = null;
        _error = null;
      });

      final bytes = await image.readAsBytes();
      if (!mounted) return;
      final photos = await showMealPhotoReview(
        context,
        initial: bytes,
        source: source,
        picker: _picker,
        lang: state.lang,
      );
      if (!mounted) return;
      if (photos == null) {
        setState(() => _isAnalyzing = false);
        return;
      }
      if (state.sessionAccountId != owner) {
        setState(() => _isAnalyzing = false);
        return;
      }
      setState(() {
        _scanOwner = owner;
        _analyzingPhoto = photos.$1;
      });
      await _analyzeImage(
        photos.$1,
        side: photos.$2,
        owner: owner,
        container: photos.$3,
      );
    } catch (e) {
      if (!mounted) return;
      final state = Provider.of<AppState>(context, listen: false);
      setState(() {
        _analyzingPhoto = null;
        _error = state.t.scanFailed;
        _isAnalyzing = false;
      });
    }
  }

  Future<void> _retryMeal() async {
    final state = context.read<AppState>();
    final owner = _scanOwner;
    final photos = _retryPhotos;
    if (_selecting ||
        _isAnalyzing ||
        photos == null ||
        owner == null ||
        owner != state.sessionAccountId) {
      return;
    }
    _selecting = true;
    try {
      if (!await ensureAiConsent(context, state) ||
          !mounted ||
          owner != state.sessionAccountId) {
        if (mounted) setState(() => _retryPhotos = null);
        return;
      }
      setState(() {
        _error = null;
        _isAnalyzing = true;
        _analyzingPhoto = photos.$1;
        _retryPhotos = null;
      });
      await _analyzeImage(
        photos.$1,
        side: photos.$2,
        owner: owner,
        container: photos.$3,
      );
    } finally {
      _analyzingPhoto = null;
      _selecting = false;
    }
  }

  Future<void> _analyzeImage(
    Uint8List bytes, {
    Uint8List? side,
    int? owner,
    Map<String, double>? container,
  }) async {
    final state = Provider.of<AppState>(context, listen: false);
    final isOnline = await state.checkConnectivity();
    if (!mounted) return;
    if (owner != state.sessionAccountId) {
      setState(() => _isAnalyzing = false);
      return;
    }
    if (!isOnline) {
      setState(() {
        _error = state.t.noInternet;
        _retryPhotos = (bytes, side, container);
        _isAnalyzing = false;
      });
      return;
    }
    try {
      final g = state.goals;
      final p = state.userProfile;
      final dc = g?.calories ?? p?.dailyCalories ?? 2200;
      final dp = g?.protein ?? 120;
      final dcr = g?.carbs ?? 250;
      final df = g?.fat ?? 70;
      final result = await state.ai.analyzeFood(
        imageBytes: bytes,
        sideImageBytes: side,
        container: container,
        dailyCalories: dc,
        dailyProtein: dp,
        dailyCarbs: dcr,
        dailyFat: df,
        lang: state.lang,
      );
      if (!mounted) return;
      if (owner != state.sessionAccountId) {
        setState(() => _isAnalyzing = false);
        return;
      }
      setState(() {
        if (result == null) {
          final s = ScanResultStrings(state.lang);
          _error = switch (state.aiErrorCode) {
            'unavailable' => s.tr(
              'Meal analysis is unavailable right now. Nothing was logged.',
              'تحليل الوجبة غير متاح حالياً. لم تُسجّل الوجبة.',
              'شیکردنەوەی ژەم لە ئێستادا بەردەست نییە. هیچ ژەمێک تۆمار نەکرا.',
            ),
            'invalidResult' => s.tr(
              'The photo could not be read reliably. Nothing was logged. Try again, or take a clearer photo from above.',
              'تعذرت قراءة الصورة بشكل موثوق. لم يُسجّل شيء. أعد المحاولة أو التقط صورة أوضح من الأعلى.',
              'وێنەکە بە باشی نەخوێندرایەوە. هیچ تۆمار نەکرا. دووبارە هەوڵ بدەرەوە یان لە سەرەوە وێنەیەکی ڕوونتر بگرە.',
            ),
            final code => AiStrings.get(state.lang, code),
          };
          _scannedFood = null;
          _scanDraft = null;
          if ([
            'unavailable',
            'providerQuota',
            'rateLimit',
            'quota',
            'invalidResult',
          ].contains(state.aiErrorCode)) {
            _holdRetry();
            _retryPhotos = (bytes, side, container);
          }
        } else {
          _retryPhotos = null;
          _scannedFood = result;
          _scannedPhoto = bytes;
          _scanOwner = owner;
          _weighedGrams = container?['foodGrams'];
          _scanDraft = null;
          _error = null;
        }
        _isAnalyzing = false;
      });
      if (result != null) await _reviewScan(photo: bytes);
    } catch (e) {
      if (!mounted) return;
      if (owner != state.sessionAccountId) {
        setState(() => _isAnalyzing = false);
        return;
      }
      final errStr = e.toString();
      final transient =
          errStr.contains('SocketException') ||
          errStr.contains('ClientException') ||
          errStr.contains('TimeoutException');
      setState(() {
        _retryPhotos = transient ? (bytes, side, container) : null;
        _error = transient ? state.t.errorNetwork : state.t.scanFailed;
        _isAnalyzing = false;
      });
    }
  }

  Future<void> _scanFridge(ImageSource source) async {
    final initialState = context.read<AppState>();
    if (source == ImageSource.camera &&
        !await ensureCameraAccess(context, initialState.lang)) {
      return;
    }
    if (!mounted) return;
    if (!await ensureAiConsent(context, initialState) || !mounted) return;
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        maxWidth: 1200,
        maxHeight: 1600,
        requestFullMetadata: false,
        imageQuality: 85,
      );
      if (image == null || !mounted) return;

      setState(() {
        _fridgeAnalyzing = true;
        _fridgeResult = null;
        _fridgeError = null;
      });

      final bytes = await image.readAsBytes();
      if (!mounted) return;
      final state = Provider.of<AppState>(context, listen: false);
      final isOnline = await state.checkConnectivity();
      if (!isOnline) {
        if (mounted) {
          setState(() {
            _fridgeError = state.t.noInternet;
            _fridgeAnalyzing = false;
          });
        }
        return;
      }
      final mealCalories = state.goals?.calories != null
          ? (state.goals!.calories ~/ 3)
          : 600;

      final alle = state.userProfile?.allergies ?? [];
      final g = state.goals;
      final p = state.userProfile;
      final dc = g?.calories ?? p?.dailyCalories ?? 2200;
      final dp = g?.protein ?? 120;
      final dcr = g?.carbs ?? 250;
      final df = g?.fat ?? 70;
      final result = await state.ai.analyzeFridge(
        imageBytes: bytes,
        mealPeriodLabel: _selectedMealType,
        targetCalories: mealCalories,
        goal: state.localizedNutritionGoalLabel,
        allergiesSummary: alle.isEmpty
            ? ''
            : state.formatAllergiesForPrompt(alle),
        dailyCalories: dc,
        dailyProtein: dp,
        dailyCarbs: dcr,
        dailyFat: df,
      );

      if (mounted) {
        setState(() {
          if (result != null) {
            _fridgeResult = result;
          } else {
            _fridgeError = AiStrings.get(state.lang, state.aiErrorCode);
          }
          _fridgeAnalyzing = false;
        });
      }
    } catch (e) {
      if (mounted) {
        final state = Provider.of<AppState>(context, listen: false);
        setState(() {
          _fridgeError = e.toString().contains('SocketException')
              ? state.t.errorNetwork
              : state.t.fridgeScanError;
          _fridgeAnalyzing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final t = state.t;
    final isDark = state.isDark;
    if (_scanOwner != state.sessionAccountId) {
      _retryPhotos = null;
      _analyzingPhoto = null;
      _scannedFood = null;
      _scannedPhoto = null;
      _scanDraft = null;
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.foodScanner,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: -1,
              color: isDark ? AppTheme.slate50 : AppTheme.slate900,
            ),
          ),
          const SizedBox(height: 20),

          // Error
          if (_error != null)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark
                    ? AppTheme.rose.withValues(alpha: 0.1)
                    : const Color(0xFFFFF1F2),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark
                      ? AppTheme.rose.withValues(alpha: 0.3)
                      : const Color(0xFFFECDD3),
                ),
              ),
              child: Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.error_outline,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _error!,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: t.cancel,
                          onPressed: () => setState(() {
                            _error = null;
                            _retryPhotos = null;
                          }),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    if (_retryPhotos != null) ...[
                      Text(
                        ScanResultStrings(state.lang).tr(
                          'Your photos are ready. Retry without retaking them.',
                          'صورك جاهزة. أعد المحاولة دون التقاطها مجددًا.',
                          'وێنەکانت ئامادەن. بەبێ وێنەگرتنەوە دووبارە هەوڵ بدەرەوە.',
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        key: const ValueKey('retry-meal-analysis'),
                        onPressed:
                            _selecting || _isAnalyzing || _retrySeconds > 0
                            ? null
                            : _retryMeal,
                        icon: const Icon(Icons.refresh),
                        label: Text(
                          _retrySeconds > 0
                              ? '${t.tryAgain} · ${ltrFragment('$_retrySeconds')}'
                              : t.tryAgain,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (_error != null) const SizedBox(height: 12),
          _mealCamera(context, state),
          const SizedBox(height: 16),

          if (_scannedFood != null)
            OutlinedButton.icon(
              key: const ValueKey('review-scan-result'),
              onPressed: _reviewScan,
              icon: const Icon(Icons.edit_note),
              label: Text(ScanResultStrings(state.lang).title),
            ),
          const SizedBox(height: 24),

          // ─── Fridge Scanner Section ────────────────────
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Column(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppTheme.emerald.withValues(alpha: 0.1)
                        : const Color(0xFFF0FDF4),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.kitchen, size: 32, color: AppTheme.emerald),
                ),
                const SizedBox(height: 12),
                Text(
                  t.scanFridge,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  t.scanFridgeDesc,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),

                // Meal type selector
                Text(
                  t.selectMealType,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _mealChip(t.breakfast, 'breakfast', isDark),
                    const SizedBox(width: 6),
                    _mealChip(t.lunch, 'lunch', isDark),
                    const SizedBox(width: 6),
                    _mealChip(t.dinner, 'dinner', isDark),
                    const SizedBox(width: 6),
                    _mealChip(t.snacks, 'snacks', isDark),
                  ],
                ),
                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _fridgeAnalyzing
                            ? null
                            : () => _scanFridge(ImageSource.camera),
                        icon: _fridgeAnalyzing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.camera_alt, size: 18),
                        label: Text(
                          t.startCamera,
                          style: const TextStyle(fontSize: 12),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.inkTeal,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _fridgeAnalyzing
                            ? null
                            : () => _scanFridge(ImageSource.gallery),
                        icon: const Icon(Icons.upload, size: 18),
                        label: Text(
                          t.uploadPhoto,
                          style: const TextStyle(fontSize: 12),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          side: BorderSide(
                            color: isDark
                                ? AppTheme.navy750
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          if (_fridgeError != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark
                    ? AppTheme.rose.withValues(alpha: 0.1)
                    : const Color(0xFFFFF1F2),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark
                      ? AppTheme.rose.withValues(alpha: 0.3)
                      : const Color(0xFFFECDD3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 16,
                    color: AppTheme.rose,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _fridgeError!,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.rose,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => setState(() => _fridgeError = null),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.rose.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        t.tryAgain,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.rose,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (_fridgeResult != null) ...[
            const SizedBox(height: 16),
            _buildFridgeResult(t, isDark, state),
          ],
        ],
      ),
    );
  }

  Widget _mealCamera(BuildContext context, AppState state) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final s = ScanResultStrings(state.lang);
    final t = state.t;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        Icons.center_focus_strong_rounded,
                        size: 30,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _isAnalyzing
                            ? s.tr(
                                'Estimating your meal…',
                                'نقدّر وجبتك…',
                                'ژەمەکەت دەخەمڵێنین…',
                              )
                            : t.readyToScan,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_isAnalyzing) ...[
                  if (_analyzingPhoto != null &&
                      state.sessionAccountId == _scanOwner)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.memory(
                        _analyzingPhoto!,
                        height: 155,
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  const LinearProgressIndicator(
                    minHeight: 5,
                    borderRadius: BorderRadius.all(Radius.circular(8)),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      s.tr(
                        'Checking visible foods and portions. You can edit the result before logging.',
                        'نتحقق من الأطعمة الظاهرة والكميات. يمكنك التعديل قبل التسجيل.',
                        'خواردنە دیارەکان و بڕەکان دەپشکنین. پێش تۆمارکردن دەتوانیت دەستکاری بکەیت.',
                      ),
                    ),
                  ),
                ] else ...[
                  Text(
                    s.tr(
                      'Take a clear photo from above. Include the whole plate and a spoon for scale if you can.',
                      'صوّر من الأعلى بوضوح. أظهر الطبق كاملاً وضع ملعقة بجانبه إن أمكن لتقدير الحجم.',
                      'لە سەرەوە وێنەیەکی ڕوونی تەواوی قاپەکە بگرە. ئەگەر دەکرێت کەوچکێک لە تەنیشتی دابنێ بۆ خەمڵاندنی قەبارە.',
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => _pickAndAnalyze(ImageSource.camera),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 54),
                    ),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: Text(t.startCamera),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => _pickAndAnalyze(ImageSource.gallery),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    icon: const Icon(Icons.upload),
                    label: Text(t.uploadPhoto),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    s.tr(
                      'One photo is enough. Add a side view next to show depth.',
                      'تكفي صورة واحدة. يمكنك إضافة صورة جانبية لإظهار العمق.',
                      'یەک وێنە بەسە. دەتوانیت وێنەی تەنیشت زیاد بکەیت بۆ پیشاندانی قووڵایی.',
                    ),
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _mealChip(String label, String value, bool isDark) {
    final active = _selectedMealType == value;
    return Expanded(
      child: Semantics(
        selected: active,
        child: TextButton(
          onPressed: () => setState(() => _selectedMealType = value),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
            minimumSize: const Size(0, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            backgroundColor: active
                ? AppTheme.inkTeal
                : Theme.of(context).colorScheme.surface,
            foregroundColor: active
                ? Colors.white
                : Theme.of(context).colorScheme.onSurface,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }

  Widget _buildFridgeResult(dynamic t, bool isDark, AppState state) {
    final lang = state.lang;
    final root = Map<String, dynamic>.from(_fridgeResult!);
    final recipe = Map<String, dynamic>.from(root['recipe'] as Map? ?? {});
    final detected = trilingualRootStringList(
      root,
      mapKey: 'detected_ingredients',
      legacyKey: 'detected_ingredients',
      lang: lang,
    );
    final recipeName = trilingualString(
      recipe,
      mapKey: 'names',
      legacyKey: 'name',
      lang: lang,
    );
    final recipeNameEn = trilingualString(
      recipe,
      mapKey: 'names',
      legacyKey: 'name',
      lang: 'en',
    );
    final ingList = trilingualStringList(
      recipe,
      mapKey: 'ingredients',
      legacyKey: 'ingredients',
      lang: lang,
    );
    final instList = trilingualStringList(
      recipe,
      mapKey: 'instructions',
      legacyKey: 'instructions',
      lang: lang,
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.navy800.withValues(alpha: 0.6) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? AppTheme.navy750.withValues(alpha: 0.5)
              : const Color(0xFFF1F5F9),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (detected.isNotEmpty) ...[
            Text(
              t.detectedIngredients,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
                color: isDark
                    ? const Color(0xFF64748B)
                    : const Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: detected
                  .map(
                    (item) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppTheme.emerald.withValues(alpha: 0.1)
                            : const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        item,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.emerald,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 16),
          ],
          Text(
            t.suggestedRecipe,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
              color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            recipeName,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : const Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _scanStat(
                t.calories,
                (recipe['calories'] as num?)?.round() ?? 0,
                AppTheme.indigo,
                isDark,
              ),
              const SizedBox(width: 8),
              _scanStat(
                t.protein,
                (recipe['protein'] as num?)?.round() ?? 0,
                AppTheme.rose,
                isDark,
              ),
              const SizedBox(width: 8),
              _scanStat(
                t.carbs,
                (recipe['carbs'] as num?)?.round() ?? 0,
                AppTheme.amber,
                isDark,
              ),
              const SizedBox(width: 8),
              _scanStat(
                t.fat,
                (recipe['fat'] as num?)?.round() ?? 0,
                AppTheme.emerald,
                isDark,
              ),
            ],
          ),
          if (ingList.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              t.ingredients,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
                color: isDark
                    ? const Color(0xFF64748B)
                    : const Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 8),
            ...ingList.map(
              (ing) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '• ',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: AppTheme.emerald,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        ing,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? const Color(0xFFCBD5E1)
                              : const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (instList.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              t.instructions,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
                color: isDark
                    ? const Color(0xFF64748B)
                    : const Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 8),
            ...instList.asMap().entries.map(
              (e) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${e.key + 1}. ',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.emerald,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        e.value,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: isDark
                              ? const Color(0xFFCBD5E1)
                              : const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () async {
                if (!await confirmAiEstimate(
                      context,
                      state,
                      details: ingList.join('\n'),
                    ) ||
                    !mounted) {
                  return;
                }
                final rawMicros =
                    recipe['micros'] as Map<String, dynamic>? ?? {};
                final saved = await state.addLogEntry(
                  LogEntry(
                    id: DateTime.now().millisecondsSinceEpoch.toString(),
                    foodId:
                        'fridge-${recipeNameEn.isNotEmpty ? recipeNameEn : recipeName}',
                    name: recipeName.isNotEmpty ? recipeName : t.unknownFood,
                    amount: Meal.fromMap(recipe).portionGrams ?? 100,
                    calories: (recipe['calories'] as num?)?.round() ?? 0,
                    protein: (recipe['protein'] as num?)?.round() ?? 0,
                    carbs: (recipe['carbs'] as num?)?.round() ?? 0,
                    fat: (recipe['fat'] as num?)?.round() ?? 0,
                    timestamp: DateTime.now().millisecondsSinceEpoch,
                    mealId: _selectedMealType,
                    micros: rawMicros.map(
                      (k, v) => MapEntry(k, (v as num).toDouble()),
                    ),
                  ),
                );
                if (!mounted || !saved) return;
                setState(() => _fridgeResult = null);
              },
              icon: const Icon(Icons.add, size: 18),
              label: Text(t.logAsEaten),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.inkTeal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _scanStat(String label, int value, Color color, bool isDark) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: isDark
              ? AppTheme.navy750.withValues(alpha: 0.5)
              : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '$value',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
