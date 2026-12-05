import 'package:nutrify/widgets/food_browse_tile.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nutrify/demo/demo_backend.dart';
import 'package:nutrify/demo/demo_storage.dart';
import 'package:nutrify/main.dart' show BnyadApp;
import 'package:nutrify/main_iphone_preview.dart'
    show OfflinePreviewHttpOverrides;
import 'package:nutrify/navigation/main_shell_tabs.dart';
import 'package:nutrify/providers/app_state.dart';
import 'package:nutrify/services/api_service.dart';
import 'package:nutrify/services/auth_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'scanner_result_native_test.dart' show frames, tap;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('numeric keyboard can dismiss without losing a catalog portion', (
    tester,
  ) async {
    HttpOverrides.global = OfflinePreviewHttpOverrides();
    SharedPreferences.setPrefix('bnyad_keyboard_native_qa.');
    final prefs = await SharedPreferences.getInstance();
    final backend = DemoBackend(prefs);
    await backend.reset();
    final api = ApiService(
      baseUrl: DemoBackend.baseUrl,
      storage: DemoStorage(prefs),
      client: backend.client,
    );
    final state = AppState(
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
    if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
    const done = ValueKey('ios-keyboard-done');
    final field = find.byKey(const ValueKey('portion-weight'));

    Future<void> waitKeyboard(bool open) async {
      for (
        var i = 0;
        i < 55 && (tester.view.viewInsets.bottom > 0) != open;
        i++
      ) {
        await frames(tester, 2);
      }
      expect(tester.view.viewInsets.bottom > 0, open);
      await frames(tester, 3);
    }

    for (final (lang, theme) in [
      ('en', 'light'),
      ('ar', 'dark'),
      ('ku', 'light'),
    ]) {
      await state.setLang(lang);
      await state.setTheme(theme);
      state.setActiveTab(MainShellTab.foodLog);
      await frames(tester);
      final add = find.byIcon(Icons.add);
      await tap(tester, add.first);
      final search = find.byType(TextField).first;
      // Set the catalog query through the actual field callback without
      // replacing the device keyboard with Flutter's test keyboard.
      tester.widget<TextField>(search).onChanged!('White rice, cooked');
      await frames(tester);
      final favorite = find.byKey(const ValueKey('favorite-usda_sr_168878'));
      await tap(
        tester,
        find.ancestor(of: favorite, matching: find.byType(FoodBrowseTile)).last,
      );
      await tap(tester, field);
      await waitKeyboard(true);
      final widget = tester.widget<TextField>(field);
      final decimal = {'en': '125.5', 'ar': '١٢٥٫٥', 'ku': '۱۲۵٫۵'}[lang]!;
      widget.controller!.text = decimal;
      widget.onChanged!(decimal);
      await frames(tester);
      if (Platform.isIOS) {
        expect(find.byKey(done), findsOneWidget);
        await binding.takeScreenshot('ios-$lang-numeric-keyboard-done');
        await tester.tap(find.byKey(done));
      } else {
        expect(find.byKey(done), findsNothing);
        FocusManager.instance.primaryFocus?.unfocus();
      }
      await waitKeyboard(false);
      expect(widget.controller!.text, decimal);
      await tap(tester, field);
      await waitKeyboard(true);
      final other = find.byKey(const ValueKey('portion-count'));
      await tester.ensureVisible(other);
      await frames(tester);
      await tester.tap(other);
      await waitKeyboard(true);
      // Blank row margin at the numeric field height is outside both fields.
      await tester.tapAt(Offset(10, tester.getCenter(other).dy));
      if (Platform.isIOS) await waitKeyboard(false);
      if (Platform.isAndroid) FocusManager.instance.primaryFocus?.unfocus();
      await tap(tester, field);
      await waitKeyboard(true);
      await tester.drag(
        find.byType(SingleChildScrollView).last,
        const Offset(0, -135),
      );
      await waitKeyboard(false);
      expect(widget.controller!.text, decimal);
      await binding.takeScreenshot(
        '${Platform.operatingSystem}-$lang-portion-dismissed',
      );
      await tap(
        tester,
        find.widgetWithText(ElevatedButton, state.t.addFood).last,
      );
      await frames(tester);
      expect(
        state.dailyLog.any(
          (row) => row.foodId == 'usda_sr_168878' && row.amount == 125.5,
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    }
  });
}
