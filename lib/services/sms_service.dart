import 'package:flutter/services.dart';

class SmsService {
  static const MethodChannel _channel = MethodChannel('com.safecommute/sms');

  static Future<void> sendSms({
    required List<String> numbers,
    required String message,
  }) async {
    final cleaned = numbers.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (cleaned.isEmpty) {
      throw PlatformException(code: 'INVALID_NUMBERS', message: 'No recipient numbers provided.');
    }
    await _channel.invokeMethod<String>('sendSms', <String, dynamic>{
      'numbers': cleaned,
      'message': message,
    });
  }
}
