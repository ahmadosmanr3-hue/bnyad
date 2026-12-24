import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nutrify/l10n/framework_localizations.dart';
import 'package:nutrify/l10n/app_localizations.dart';
import 'package:nutrify/models/log_entry.dart';
import 'package:nutrify/providers/app_state.dart';
import 'package:nutrify/services/ai_service.dart';
import 'package:nutrify/services/api_service.dart';
import 'package:nutrify/services/auth_service.dart';
import 'package:nutrify/screens/scanner_screen.dart';
import 'package:nutrify/theme/app_theme.dart';
import 'package:nutrify/widgets/adaptive_layout.dart';

class PhotoFixture extends ImagePicker{
  int calls=0;
  @override
  Future<XFile?> pickImage({required ImageSource source,double? maxWidth,double? maxHeight,int? imageQuality,CameraDevice preferredCameraDevice=CameraDevice.rear,bool requestFullMetadata=true})async{
    expect(requestFullMetadata,false);expect(maxWidth,lessThanOrEqualTo(1600));
    final file=calls++==0?'test/goldens/catalog_ar_390_dark.png':'test/goldens/catalog_en_430_light.png';
    return XFile.fromData(File(file).readAsBytesSync(),mimeType:'image/png',name:'fictional-preview.png');
  }
}
class ScanFixture extends AiService{
  ScanFixture({required super.api});
  int requests=0;
  @override
  Future<Map<String,dynamic>?> analyzeFood({required Uint8List imageBytes,List<Uint8List> additionalImages=const[],Map<String,dynamic>? container,required int dailyCalories,required int dailyProtein,required int dailyCarbs,required int dailyFat,required String lang})async{
    requests++;expect(additionalImages.length,1);
    return {'names':{'en':'Fictional milk','ar':'حليب تجريبي','ku':'شیری تاقیکردنەوە'},'descriptions':{'en':'Editable photo estimate','ar':'تقدير قابل للتعديل','ku':'خەمڵاندنی گۆڕانکاری پێدەکرێت'},'amount_unit':'ml','estimated_amount':250,'calories':72,'protein':8.5,'carbs':9.4,'fat':.3,'components':[],'confirmation_required':true};
  }
}
class ScanState extends AppState{
  ScanState(ApiService api,this.language):super(authService:AuthService(api:api),apiService:api,initializeOnCreate:false,optionalDeviceServicesEnabled:false){fixture=ScanFixture(api:api);}
  final String language;
  late final ScanFixture fixture;
  final saved=<LogEntry>[];
  @override String get lang=>language;
  @override AppLocalizations get t=>AppLocalizations(language);
  @override bool get isRTL=>language!='en';
  @override bool get isAuthenticated=>true;
  @override bool get hasPremiumFeatures=>true;
  @override Future<bool?> getAiConsent()async=>true;
  @override Future<bool> checkConnectivity()async=>true;
  @override AiService get ai=>fixture;
  @override Future<bool> addLogEntry(LogEntry entry)async{saved.add(entry);return true;}
}
void main(){
  for(final lang in ['en','ku','ar']) { for(final width in [320.0,834.0]){
    testWidgets('two views, editable mL, explicit single log $lang $width',(tester)async{
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize=Size(width,1000);tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
      final api=ApiService(baseUrl:'https://example.invalid/api'),state=ScanState(api,lang);
      addTearDown(state.dispose);addTearDown(api.dispose);
      final picker=PhotoFixture();
      await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(value:state,child:MaterialApp(locale:bnyadLocale(lang),localizationsDelegates:bnyadDelegates,supportedLocales:bnyadLocales,theme:AppTheme.lightTheme,builder:(c,child)=>Directionality(textDirection:lang=='en'?TextDirection.ltr:TextDirection.rtl,child:child!),home:Scaffold(body:AdaptivePage(maxWidth:760,child:ScannerScreen(imagePicker:picker))))));
      for(var i=0;i<2;i++){await tester.ensureVisible(find.text(state.t.uploadPhoto).first);await tester.tap(find.text(state.t.uploadPhoto).first);await tester.pumpAndSettle();}
      expect(state.fixture.requests,0);expect(state.saved,isEmpty);
      final analyze=lang=='en'?'Analyze this meal':lang=='ar'?'حلّل هذه الوجبة':'ئەم ژەمە شیکەرەوە';
      await tester.ensureVisible(find.text(analyze));await tester.tap(find.text(analyze));await tester.pumpAndSettle();
      expect(state.fixture.requests,1);expect(state.saved,isEmpty);expect(tester.takeException(),isNull);
      final log=find.text('${state.t.logAsEaten} · 250 mL');
      await tester.ensureVisible(log);await tester.tap(log);await tester.pumpAndSettle();
      expect(find.byType(AlertDialog),findsOneWidget);expect(state.saved,isEmpty);
      await tester.tap(find.text(state.t.cancel));await tester.pumpAndSettle();expect(state.saved,isEmpty);
      await tester.ensureVisible(log);await tester.tap(log);await tester.pumpAndSettle();
      await tester.tap(find.descendant(of:find.byType(AlertDialog),matching:find.byType(FilledButton)));await tester.pumpAndSettle();
      expect(state.saved.length,1);expect(state.saved.single.amountUnit,'ml');expect(state.saved.single.amount,250);expect(state.saved.single.calories,180);
      expect(tester.takeException(),isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
  }
}
