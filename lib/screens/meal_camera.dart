import 'dart:async';
import 'dart:io' show File, FileSystemException;
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;
import '../l10n/scan_result_strings.dart';
import '../theme/app_theme.dart';

// Keep the whole field of view. Bake orientation before stripping metadata.
// Two 500 KiB images fit the server's decoded and JSON envelope limits.
Uint8List prepareMealPhoto(Uint8List bytes) {
  img.Image? decoded;
  try {
    decoded = img.decodeJpg(bytes);
  } on img.ImageException {
    throw const FormatException('Invalid capture');
  }
  if (decoded == null) throw const FormatException('Invalid capture');
  var frame = img.bakeOrientation(decoded);
  frame.exif.clear();
  for (final (edge, quality) in [
    (1280, 85),
    (1120, 78),
    (960, 72),
    (720, 68),
  ]) {
    if (frame.width > edge || frame.height > edge) {
      frame = frame.width >= frame.height
          ? img.copyResize(frame, width: edge)
          : img.copyResize(frame, height: edge);
    }
    final data = img.encodeJpg(frame, quality: quality);
    if (data.length <= 500 * 1024) return data;
  }
  throw const FormatException('Image too large');
}

Future<XFile?> pickMealPhoto(
  BuildContext context,
  ImagePicker picker,
  ImageSource source,
  String lang, {
  bool side = false,
}) async {
  if (!kIsWeb &&
      source == ImageSource.camera &&
      [
        TargetPlatform.iOS,
        TargetPlatform.android,
      ].contains(defaultTargetPlatform)) {
    final result = await Navigator.of(context).push<Object>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => MealCamera(lang: lang, side: side),
      ),
    );
    if (result is XFile) return result;
    if (result is! ImageSource || !context.mounted) return null;
    source = result;
  }
  return picker.pickImage(
    source: source,
    maxWidth: 1280,
    maxHeight: 1280,
    requestFullMetadata: false,
    imageQuality: 78,
  );
}

class MealCamera extends StatefulWidget {
  const MealCamera({super.key, required this.lang, required this.side});
  final String lang;
  final bool side;
  @override
  State<MealCamera> createState() => _MealCameraState();
}

class _MealCameraState extends State<MealCamera> with WidgetsBindingObserver {
  CameraController? controller;
  int generation = 0;
  bool failed = false, busy = false, torch = false, canFlash = true;
  Offset? marker;
  Timer? markerTimer;
  Future<void> closing = Future.value();
  ScanResultStrings get s => ScanResultStrings(widget.lang);
  static const mint = Color(0xff65e6c6);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    start();
  }

  void release() {
    generation++;
    final old = controller;
    controller = null;
    if (old != null) closing = old.dispose().catchError((Object _) {});
  }

  Future<void> start() async {
    final ticket = ++generation;
    try {
      await closing;
      final devices = await availableCameras();
      if (!mounted || ticket != generation) return;
      final back = devices.firstWhere(
        (d) => d.lensDirection == CameraLensDirection.back,
      );
      final c = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
      );
      controller = c;
      await c.initialize();
      if (!mounted || ticket != generation) return;
      try {
        await c.setFlashMode(FlashMode.off);
      } on CameraException {
        canFlash = false;
      }
      if (mounted && ticket == generation) {
        setState(() {
          failed = false;
          torch = false;
        });
      }
    } catch (_) {
      if (mounted && ticket == generation) {
        release();
        setState(() => failed = true);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (controller == null && !failed) start();
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      release();
      if (mounted) {
        setState(() {
          busy = false;
          torch = false;
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    markerTimer?.cancel();
    release();
    super.dispose();
  }

  Future<void> shoot() async {
    final c = controller;
    if (c == null || !c.value.isInitialized || busy) return;
    final ticket = generation;
    setState(() => busy = true);
    try {
      final photo = await c.takePicture();
      try {
        final data = await compute(prepareMealPhoto, await photo.readAsBytes());
        if (mounted && ticket == generation) {
          Navigator.pop(
            context,
            XFile.fromData(data, mimeType: 'image/jpeg', name: 'meal.jpg'),
          );
        }
      } finally {
        // Only the private temporary file returned by our own shutter.
        try {
          await File(photo.path).delete();
        } on FileSystemException catch (_) {}
      }
    } catch (_) {
      if (mounted && ticket == generation) {
        release();
        setState(() {
          failed = true;
          busy = false;
        });
      }
    }
  }

  Future<void> focus(CameraController c, Offset offset, Size size) async {
    if (busy || !c.value.focusPointSupported) return;
    final point = Offset(offset.dx / size.width, offset.dy / size.height);
    try {
      await c.setFocusPoint(point);
      if (!mounted || controller != c) return;
      setState(() => marker = offset);
      markerTimer?.cancel();
      markerTimer = Timer(const Duration(milliseconds: 900), () {
        if (mounted) setState(() => marker = null);
      });
    } on CameraException catch (_) {
      /* Device continues with autofocus. */
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final active = c != null && c.value.isInitialized;
    final side = widget.side;
    final hint = side
        ? s.tr(
            'Stay level with the rim. Keep the same food and show the container depth.',
            'صوّر بمحاذاة الحافة وأظهر عمق الوعاء دون تغيير الحصة.',
            'لە ئاستی لێواری دەفرەکە وێنە بگرە. بێ گۆڕینی پشکەکە قووڵایی دەفر پیشان بدە.',
          )
        : s.tr(
            'Center the full plate. A spoon beside it helps show scale.',
            'ضع الطبق كاملاً في الوسط. تساعد الملعقة بجانبه على تقدير الحجم.',
            'تەواوی قاپەکە لە ناوەڕاست دابنێ. کەوچکێک لە تەنیشتی یارمەتی خەمڵاندنی قەبارە دەدات.',
          );
    final gallery = s.tr('Photo library', 'الصور', 'وێنەکان');
    final camera = Scaffold(
      backgroundColor: const Color(0xff062521),
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  color: Colors.white,
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                  tooltip: s.cancel,
                ),
                Expanded(
                  child: Text(
                    side
                        ? s.tr('Side view', 'من الجانب', 'لە تەنیشتەوە')
                        : s.tr('From above', 'من الأعلى', 'لە سەرەوە'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                ),
                if (active && canFlash)
                  IconButton(
                    color: torch ? mint : Colors.white,
                    tooltip: s.tr('Light', 'الإضاءة', 'ڕووناکی'),
                    onPressed: busy
                        ? null
                        : () async {
                            try {
                              await c.setFlashMode(
                                torch ? FlashMode.off : FlashMode.torch,
                              );
                              if (mounted && controller == c) {
                                setState(() => torch = !torch);
                              }
                            } on CameraException {
                              if (mounted && controller == c) {
                                setState(() => canFlash = false);
                              }
                            }
                          },
                    icon: Icon(torch ? Icons.flash_on : Icons.flash_off),
                  )
                else
                  const SizedBox(width: 48),
              ],
            ),
            Expanded(
              child: Center(
                child: failed
                    ? SingleChildScrollView(
                        child: Column(
                          children: [
                            const Icon(
                              Icons.no_photography_outlined,
                              size: 42,
                              color: Colors.white,
                            ),
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                s.tr(
                                  'Live camera unavailable. Choose a photo or try the system camera.',
                                  'الكاميرا المباشرة غير متاحة. اختر صورة أو جرب كاميرا الجهاز.',
                                  'کامێرا بەردەست نییە. وێنەیەک هەڵبژێرە یان کامێرای ئامێرەکە تاقی بکەوە.',
                                ),
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                            FilledButton(
                              onPressed: () =>
                                  Navigator.pop(context, ImageSource.gallery),
                              child: Text(gallery),
                            ),
                            TextButton(
                              onPressed: () =>
                                  Navigator.pop(context, ImageSource.camera),
                              child: Text(
                                s.tr(
                                  'System camera',
                                  'كاميرا الجهاز',
                                  'کامێرای ئامێر',
                                ),
                                style: const TextStyle(color: mint),
                              ),
                            ),
                          ],
                        ),
                      )
                    : !active
                    ? const CircularProgressIndicator(color: mint)
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: CameraPreview(
                          c,
                          child: LayoutBuilder(
                            builder: (context, box) => GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapDown: (d) =>
                                  focus(c, d.localPosition, box.biggest),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  CustomPaint(painter: _Frame(side)),
                                  if (marker != null)
                                    Positioned(
                                      left: marker!.dx - 24,
                                      top: marker!.dy - 24,
                                      child: Container(
                                        width: 48,
                                        height: 48,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.white,
                                            width: 2,
                                          ),
                                        ),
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
            if (!failed)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: Text(
                  hint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15, color: Colors.white),
                ),
              ),
            if (!failed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      tooltip: gallery,
                      color: Colors.white,
                      onPressed: busy
                          ? null
                          : () => Navigator.pop(context, ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                    ),
                    SizedBox.square(
                      dimension: 76,
                      child: IconButton.filled(
                        key: const ValueKey('meal-shutter'),
                        tooltip: s.tr('Take photo', 'التقاط صورة', 'وێنە بگرە'),
                        style: IconButton.styleFrom(
                          backgroundColor: mint,
                          foregroundColor: const Color(0xff062521),
                          side: const BorderSide(color: Colors.white, width: 3),
                        ),
                        onPressed: active && !busy ? shoot : null,
                        icon: busy
                            ? const CircularProgressIndicator(color: mint)
                            : const Icon(Icons.camera_alt, size: 32),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    // The viewfinder stays dark even when the rest of the app is light.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.darkPageOverlay,
      child: camera,
    );
  }
}

class _Frame extends CustomPainter {
  const _Frame(this.side);
  final bool side;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * .86,
        h = side ? size.height * .46 : size.shortestSide * .86;
    final frame = RRect.fromRectAndRadius(
      Rect.fromCenter(center: size.center(Offset.zero), width: w, height: h),
      Radius.circular(side ? 22 : 60),
    );
    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(frame);
    canvas.drawPath(mask, Paint()..color = const Color(0x44000000));
    canvas.drawRRect(
      frame,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _MealCameraState.mint,
    );
    if (side) {
      canvas.drawLine(
        Offset(frame.left, frame.center.dy),
        Offset(frame.right, frame.center.dy),
        Paint()
          ..color = Colors.white70
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_Frame oldDelegate) => side != oldDelegate.side;
}
