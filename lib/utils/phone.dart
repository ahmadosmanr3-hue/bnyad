import 'package:nutrify/l10n/localized_numbers.dart';

String? normalizePhone(String value) {
  var phone = normalizeDigits(value).trim();
  if (!RegExp(r'^[+\d\s().-]+$').hasMatch(phone)) return null;
  phone = phone.replaceAll(RegExp(r'[\s().-]'), '');
  if (phone.startsWith('00')) phone = '+${phone.substring(2)}';
  if (RegExp(r'^07\d{9}$').hasMatch(phone)) {
    phone = '+964${phone.substring(1)}';
  } else if (RegExp(r'^7\d{9}$').hasMatch(phone)) {
    phone = '+964$phone';
  } else if (RegExp(r'^9647\d{9}$').hasMatch(phone)) {
    phone = '+$phone';
  }
  if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phone)) return null;
  if (phone.startsWith('+964') && !RegExp(r'^\+9647\d{9}$').hasMatch(phone)) {
    return null;
  }
  return phone;
}
