import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nutrify/screens/meal_camera.dart';
import 'package:camera/camera.dart';
import 'scanner_result_native_test.dart' show frames;
import 'keyboard_native_test.dart' as keyboard;
import 'visual_review_native_test.dart' as visual;
import 'scan_editor_corrections_native_test.dart' as corrections;
import 'native_photo_review_test.dart' as photos;

void main() {
  cameraTest();
  keyboard.main();
  visual.runVisual(true);
  corrections.main();
  photos.main();
}

void cameraTest() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('virtual camera or simulator library fallback', (tester) async {
    Object? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.push<Object>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const MealCamera(lang: 'en', side: false),
                  ),
                );
              },
              child: const Text('Camera'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Camera'));
    await frames(tester, 15);
    final shutter = find.byKey(const ValueKey('meal-shutter'));
    for (
      var i = 0;
      i < 60 &&
          shutter.evaluate().isNotEmpty &&
          tester.widget<IconButton>(shutter).onPressed == null;
      i++
    ) {
      await frames(tester, 2);
    }
    if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
    await frames(tester);
    await binding.takeScreenshot('${Platform.operatingSystem}-camera');
    if (Platform.isAndroid) {
      expect(shutter, findsOneWidget);
      await tester.tap(shutter);
      for (var i = 0; i < 100 && result == null; i++) {
        await frames(tester, 2);
      }
      expect(result, isA<XFile>());
      final bytes = await (result as XFile).readAsBytes();
      expect(bytes.length, inInclusiveRange(12, 512000));
    } else {
      expect(find.text('Photo library'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
    }
    await frames(tester);
    expect(tester.takeException(), isNull);
  });
}
