import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nutrify/l10n/app_localizations.dart';
import 'package:nutrify/l10n/framework_localizations.dart';
import 'package:nutrify/providers/app_state.dart';
import 'package:nutrify/services/api_service.dart';
import 'package:nutrify/services/auth_service.dart';
import 'package:nutrify/theme/app_theme.dart';
import 'package:nutrify/widgets/adaptive_layout.dart';
import 'package:nutrify/screens/dashboard_screen.dart';
import 'package:nutrify/screens/settings_screen.dart';
import 'package:nutrify/screens/scanner_screen.dart';
import 'package:nutrify/screens/food_log_screen.dart';
import 'package:nutrify/screens/meal_plan_screen.dart';
import 'package:nutrify/screens/login_screen.dart';
import 'package:nutrify/screens/onboarding_screen.dart';
import 'package:nutrify/screens/notifications_screen.dart';
import 'package:nutrify/screens/shopping_list_screen.dart';
import 'package:nutrify/screens/weekly_summary_screen.dart';
import 'package:nutrify/screens/body_fat_estimator_screen.dart';

class ResponsiveState extends AppState {
  ResponsiveState(ApiService api, this.language)
    : super(
        authService: AuthService(api: api),
        apiService: api,
        initializeOnCreate: false,
        optionalDeviceServicesEnabled: false,
      );
  final String language;
  @override
  String get lang => language;
  @override
  AppLocalizations get t => AppLocalizations(language);
  @override
  bool get isRTL => language != 'en';
  @override
  bool get isLoggedIn => true;
  @override
  bool get isAuthenticated => true;
  @override
  bool get hasPremiumFeatures => true;
}

void main() {
  final pages = <String, Widget>{
    'dashboard': const DashboardScreen(),
    'settings': const SettingsScreen(),
    'scanner': const ScannerScreen(),
    'food log': const FoodLogScreen(),
    'meal plan': const MealPlanScreen(),
    'login': const LoginScreen(),
    'onboarding': const OnboardingScreen(),
    'notifications': const NotificationsScreen(),
    'shopping': const ShoppingListScreen(),
    'weekly': const WeeklySummaryScreen(),
    'body fat': const BodyFatEstimatorScreen(),
  };
  for (final (width, height, scale) in [
    for (final width in [
      320.0,
      360.0,
      390.0,
      430.0,
      600.0,
      768.0,
      834.0,
      1024.0,
      1366.0,
    ])
      (width, 900.0, width == 600 ? 1.5 : 1.0),
    (320.0, 640.0, 2.0),
    (768.0, 430.0, 1.5),
    (1024.0, 600.0, 2.0),
  ]) {
    for (final lang in ['en', 'ku', 'ar']) {
      testWidgets(
        'all major screens render $lang at $width x $height scale $scale',
        (tester) async {
          SharedPreferences.setMockInitialValues({});
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, height);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final api = ApiService(
            baseUrl: 'https://example.invalid/api',
            client: MockClient((_) async => http.Response('{"data":[]}', 200)),
          );
          final state = ResponsiveState(api, lang);
          state.catalog.accept(
            jsonDecode(File('assets/catalog/catalog.json').readAsStringSync()),
          );
          addTearDown(() => state.dispose());
          addTearDown(api.dispose);
          final allErrors = <String>[];
          for (final page in pages.entries) {
            final previousError = FlutterError.onError;
            FlutterError.onError = (details) {
              FlutterError.dumpErrorToConsole(details, forceReport: true);
              previousError?.call(details);
            };
            await tester.pumpWidget(
              ChangeNotifierProvider<AppState>.value(
                value: state,
                child: MaterialApp(
                  locale: bnyadLocale(lang),
                  supportedLocales: bnyadLocales,
                  localizationsDelegates: bnyadDelegates,
                  theme: AppTheme.lightTheme,
                  home: MediaQuery(
                    data: MediaQueryData(
                      size: Size(width, height),
                      textScaler: TextScaler.linear(scale),
                    ),
                    child: Directionality(
                      textDirection: state.isRTL
                          ? TextDirection.rtl
                          : TextDirection.ltr,
                      child: Scaffold(
                        body: AdaptivePage(
                          maxWidth:
                              page.key == 'settings' || page.key == 'scanner'
                              ? 760
                              : 1200,
                          child: page.value,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 700));
            FlutterError.onError = previousError;
            final errors = <Object>[];
            Object? error;
            while ((error = tester.takeException()) != null) {
              errors.add(error!);
            }
            allErrors.addAll(errors.map((e) => '${page.key}: $e'));
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump();
          }
          expect(
            allErrors,
            isEmpty,
            reason: '$lang $width x $height scale $scale',
          );
        },
      );
    }
  }
}
