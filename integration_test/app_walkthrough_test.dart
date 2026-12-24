import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nutrify/activity/step_widgets.dart';
import 'package:nutrify/demo/demo_backend.dart';
import 'package:nutrify/demo/demo_storage.dart';
import 'package:nutrify/main.dart' show BnyadApp;
import 'package:nutrify/main_iphone_preview.dart'
    show OfflinePreviewHttpOverrides;
import 'package:nutrify/providers/app_state.dart';
import 'package:nutrify/services/api_service.dart';
import 'package:nutrify/services/auth_service.dart';
import 'package:nutrify/screens/login_screen.dart';
import 'package:nutrify/screens/onboarding_screen.dart';
import 'package:nutrify/screens/premium_paywall_screen.dart';
import 'package:nutrify/screens/premium_gifts_screen.dart';
import 'package:nutrify/screens/medical_citations_screen.dart';
import 'package:nutrify/screens/weekly_summary_screen.dart';
import 'package:nutrify/screens/notifications_screen.dart';
import 'package:nutrify/screens/shopping_list_screen.dart';
import 'package:nutrify/screens/body_fat_estimator_screen.dart';
import 'package:nutrify/widgets/food_browse_tile.dart';
import 'package:nutrify/widgets/app_bottom_nav.dart';
import 'scanner_result_native_test.dart' show frames;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('BNYAD offline walkthrough', (tester) async {
    HttpOverrides.global = OfflinePreviewHttpOverrides();
    SharedPreferences.resetStatic();
    SharedPreferences.setPrefix('bnyad_refinement_qa.');
    final prefs = await SharedPreferences.getInstance();
    final demo = DemoBackend(prefs);
    await demo.reset();
    demo.data['premium'] = true;
    demo.data['consent'] = true;
    await demo.persist();
    final api = ApiService(
      allowSimulatedAi: true,
      baseUrl: DemoBackend.baseUrl,
      storage: DemoStorage(prefs),
      client: demo.client,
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
    await state.setLang('en');
    await state.setTheme('light');
    tester.testTextInput.register();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const BnyadApp()),
    );
    await frames(tester, 4);
    if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
    Future<void> capture(String name) async {
      await frames(tester, 5);
      debugPrint('capture $name');
      await binding.takeScreenshot('${Platform.operatingSystem}-$name');
      expect(tester.takeException(), isNull, reason: name);
    }

    await capture('launch');
    await frames(tester, 38);
    expect(find.byType(AppBottomNav), findsOneWidget);
    final navigator = Navigator.of(tester.element(find.byType(AppBottomNav)));
    Future<void> back() async {
      navigator.pop();
      await frames(tester, 5);
    }

    Future<void> page(String name, Widget child) async {
      navigator.push(MaterialPageRoute<void>(builder: (_) => child));
      await capture(name);
      await back();
    }

    await capture('home');
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -620),
    );
    await capture('home-lower');
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, 900),
    );
    await frames(tester, 5);
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
    );
    await capture('welcome');
    final login = find.widgetWithText(ElevatedButton, state.t.login);
    await tester.ensureVisible(login);
    await tester.tap(login);
    await capture('login');
    await back();
    await page('onboarding', const OnboardingScreen());
    await page(
      'activity',
      StepDetailsScreen(tracker: state.steps, locale: 'en', isDark: false),
    );
    await page('weekly', const WeeklySummaryScreen());
    state.setActiveTab(1);
    await capture('food');
    await tester.tap(find.byIcon(Icons.add).first);
    await capture('browse');
    await tester.enterText(find.byType(TextField).first, 'whole milk');
    await capture('search');
    final tile = find
        .ancestor(
          of: find.byKey(const ValueKey('favorite-usda_sr_171265')),
          matching: find.byType(FoodBrowseTile),
        )
        .first;
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await capture('portion');
    await back();
    if (navigator.canPop()) await back();
    state.setActiveTab(3);
    await capture('planner');
    await page('shopping', const ShoppingListScreen());
    state.setActiveTab(4);
    await capture('scanner');
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -550),
    );
    await capture('fridge');
    state.setActiveTab(0);
    await capture('settings');
    showPremiumPaywall(tester.element(find.byType(AppBottomNav)));
    await capture('premium');
    await back();
    await page('gifts', const PremiumGiftsScreen());
    await page('notifications', const NotificationsScreen());
    showMedicalCitationsModal(tester.element(find.byType(AppBottomNav)));
    await capture('references');
    await back();
    await page('body', const BodyFatEstimatorScreen());
    for (final lang in ['ar', 'ku']) {
      await state.setLang(lang);
      await state.setTheme(lang == 'ar' ? 'light' : 'dark');
      for (final (i, name) in [
        'settings',
        'food',
        'home',
        'planner',
        'scanner',
      ].indexed) {
        state.setActiveTab(i);
        await capture('$name-$lang');
      }
    }
    tester.testTextInput.unregister();
  });
}
