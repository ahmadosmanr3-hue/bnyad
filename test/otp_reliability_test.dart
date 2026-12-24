import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nutrify/services/api_service.dart';
import 'package:nutrify/utils/phone.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'phone normalization accepts local and pasted international Iraqi numbers',
    () {
      for (final phone in [
        '07500000000',
        '7500000000',
        '+9647500000000',
        '009647500000000',
        '٠٧٥٠٠٠٠٠٠٠٠',
        '۰۷۵۰۰۰۰۰۰۰۰',
      ]) {
        expect(normalizePhone(phone), '+9647500000000');
      }
      expect(normalizePhone('+9649647500000000'), isNull);
      expect(normalizePhone('0750971'), isNull);
      expect(normalizePhone('+447700900000'), '+447700900000');
    },
  );
  test('provider acceptance and retry timing do not claim delivery', () async {
    final api = ApiService(
      baseUrl: 'https://example.invalid/api',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'delivery_status': 'unknown',
            'channel': 'whatsapp',
            'retry_after': 90,
          }),
          200,
        ),
      ),
    );
    addTearDown(api.dispose);
    expect(await api.requestOtp('+9647500000000'), isNull);
    expect(api.otpDeliveryUnknown, isTrue);
    expect(api.otpRetryAfter, 90);
    expect(api.otpChannel, 'whatsapp');
  });
  test('lost send response exposes uncertainty without an automatic resend',()async{
    var count=0;
    final api=ApiService(baseUrl:'https://example.invalid/api',client:MockClient((_)async{count++;throw Exception('fictional offline');}));
    addTearDown(api.dispose);
    expect(await api.requestOtp('+9647500000000'),isNotNull);
    expect(api.otpDeliveryUnknown,true);expect(count,1);expect(api.otpRetryAfter,60);
  });
}
