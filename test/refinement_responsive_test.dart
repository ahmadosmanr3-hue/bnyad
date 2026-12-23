import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nutrify/providers/app_state.dart';
import 'package:nutrify/screens/dashboard_screen.dart';
import 'package:nutrify/screens/food_log_screen.dart';
import 'package:nutrify/screens/login_screen.dart';
import 'package:nutrify/screens/onboarding_screen.dart';
import 'package:nutrify/screens/meal_plan_screen.dart';
import 'package:nutrify/screens/scanner_screen.dart';
import 'package:nutrify/screens/settings_screen.dart';
import 'package:nutrify/services/api_service.dart';
import 'package:nutrify/theme/app_theme.dart';
import 'package:nutrify/widgets/app_bottom_nav.dart';
import 'food_catalog_ui_test.dart' show FoodUiState;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final family in ['NotoSans', 'NotoSansArabic']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('fonts/$family-Regular.ttf'))).load();
    }
  });
  for (final lang in ['en', 'ar', 'ku']) {
    for (final size in const [
      Size(320, 640),
      Size(844, 390),
      Size(1024, 1366),
    ]) {
      testWidgets('Shell, sign-in and five tabs at $size in $lang', (t) async {
        SharedPreferences.setMockInitialValues({});
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = size;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final state = FoodUiState(
          ApiService(
            baseUrl: 'https://example.invalid/api',
            client: MockClient((_) async => http.Response('{}', 404)),
          ),
          lang,
          size.width != 320,
        );
        for (final (index, page) in const [
          SettingsScreen(),
          FoodLogScreen(),
          DashboardScreen(),
          MealPlanScreen(),
          ScannerScreen(),
          LoginScreen(),
          OnboardingScreen(),
        ].indexed) {
          int? selected;
          await t.pumpWidget(
            ChangeNotifierProvider<AppState>.value(
              value: state,
              child: MaterialApp(
                theme: state.isDark ? AppTheme.darkTheme : AppTheme.lightTheme,
                home: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: const TextScaler.linear(1.4),
                    disableAnimations: true,
                  ),
                  child: Directionality(
                    textDirection: state.isRTL
                        ? TextDirection.rtl
                        : TextDirection.ltr,
                    child: Scaffold(
                      body: page,
                      bottomNavigationBar: index >= 5
                          ? null
                          : AppBottomNav(
                              selectedIndex: index,
                              onDestinationSelected: (i) => selected = i,
                              t: state.t,
                              isDark: state.isDark,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await t.pump(const Duration(milliseconds: 500));
          expect(
            t.takeException(),
            isNull,
            reason: page.runtimeType.toString(),
          );
          if (index < 5) {
            final nav = find.byType(AppBottomNav);
            final destinations = find.descendant(
              of: nav,
              matching: find.byType(InkWell),
            );
            expect(destinations, findsNWidgets(5));
            final next = (index + 1) % 5;
            await t.tap(destinations.at(next));
            expect(selected, next);
          }
        }
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 1));
        state.dispose();
      });
    }
  }
}
