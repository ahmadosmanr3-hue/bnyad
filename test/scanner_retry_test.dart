import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nutrify/providers/app_state.dart';
import 'package:nutrify/screens/scanner_screen.dart';
import 'package:nutrify/services/api_service.dart';
import 'package:nutrify/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../integration_test/fixtures/dolma_image.dart';
import 'food_catalog_ui_test.dart' show FoodUiState;

class _Picker extends ImagePicker {
  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async => XFile.fromData(licensedDolmaPhoto);
}

class _State extends FoodUiState {
  _State(super.api, super.language, super.dark);
  @override
  bool get isAuthenticated => true;
  @override
  int? get sessionAccountId => 7;
  @override
  bool get hasPremiumFeatures => true;
  @override
  Future<bool?> getAiConsent() async => true;
  @override
  Future<bool> checkConnectivity() async => true;
}

void main() {
  for (final lang in ['en', 'ku']) {
    testWidgets('failed scan keeps the photo and waits a minute in $lang', (
      t,
    ) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({
        'api_token': 'fixture-token',
        'api_user_id': '7',
      });
      var sent = 0;
      final api = ApiService(
        baseUrl: 'https://example.invalid/api',
        client: MockClient((r) async {
          if (r.method == 'GET') {
            return http.Response(
              jsonEncode({
                'enabled': true,
                'available': true,
                'version': ApiService.aiConsentVersion,
              }),
              200,
            );
          }
          if (r.url.path.endsWith('/ai/generate')) sent++;
          return http.Response('{"code":"unavailable"}', 503);
        }),
      );
      await api.loadToken();
      final state = _State(api, lang, false);
      addTearDown(state.dispose);
      await t.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(body: ScannerScreen(picker: _Picker())),
          ),
        ),
      );
      Future<void> frames() async {
        for (var i = 0; i < 12; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await t.pump(const Duration(milliseconds: 50));
        }
      }

      final upload = find.widgetWithIcon(OutlinedButton, Icons.upload).first;
      await t.ensureVisible(upload);
      await t.tap(upload);
      await frames();
      final analyze = find.text(
        lang == 'en' ? 'Analyze meal' : 'شیکردنەوەی ژەم',
      );
      await t.ensureVisible(analyze);
      await t.tap(analyze);
      await frames();
      expect(sent, 1);
      final retry = find.byKey(const ValueKey('retry-meal-analysis'));
      ButtonStyleButton button() => t.widget<ButtonStyleButton>(retry);
      expect(button().onPressed, isNull);
      await t.pump(const Duration(seconds: 30));
      expect(button().onPressed, isNull);
      for (var i = 0; i < 31; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      expect(button().onPressed, isNotNull);
      await t.ensureVisible(retry);
      await t.tap(retry);
      await frames();
      expect(sent, 2);
      expect(button().onPressed, isNull);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
