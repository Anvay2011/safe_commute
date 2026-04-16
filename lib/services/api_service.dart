import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

// ignore: constant_identifier_names
const String BASE_URL = 'http://192.168.1.24:3000';

class ApiService {
  static const Duration _timeout = Duration(seconds: 10);

  static Future<bool> startSession({
    required String sessionId,
    required List<String> contacts,
    required int checkinMinutes,
  }) {
    return _postJson(
      '/api/session/start',
      <String, dynamic>{
        'sessionId': sessionId,
        'contacts': contacts,
        'checkinMinutes': checkinMinutes,
      },
    );
  }

  static Future<bool> cancelSession({required String sessionId}) {
    return _postJson('/api/session/cancel', <String, dynamic>{'sessionId': sessionId});
  }

  static Future<bool> postLocation({
    required String sessionId,
    required double lat,
    required double lng,
    required int timestamp,
  }) {
    return _postJson(
      '/api/location',
      <String, dynamic>{
        'sessionId': sessionId,
        'lat': lat,
        'lng': lng,
        'timestamp': timestamp,
      },
    );
  }

  static Future<bool> postHeartbeat({
    required String sessionId,
    required int timestamp,
  }) {
    return _postJson('/api/heartbeat', <String, dynamic>{'sessionId': sessionId, 'timestamp': timestamp});
  }

  static Future<bool> uploadAudioChunk({
    required String sessionId,
    required int timestamp,
    required File file,
  }) async {
    final uri = Uri.parse('$BASE_URL/api/audio');
    try {
      final request = http.MultipartRequest('POST', uri)
        ..fields['sessionId'] = sessionId
        ..fields['timestamp'] = timestamp.toString()
        ..files.add(await http.MultipartFile.fromPath('file', file.path));
      final streamed = await request.send().timeout(_timeout);
      return streamed.statusCode >= 200 && streamed.statusCode < 300;
    } catch (e) {
      return false;
    }
  }

  static Future<bool> _postJson(String path, Map<String, dynamic> body) async {
    final uri = Uri.parse('$BASE_URL$path');
    try {
      final response = await http
          .post(
            uri,
            headers: <String, String>{'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(_timeout);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      return false;
    }
  }
}
