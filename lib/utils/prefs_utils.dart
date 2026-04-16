import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class PrefsUtils {
  static const String _contactsKey = 'trusted_contacts';
  static const String _checkinMinutesKey = 'checkin_minutes';
  static const String _nameKey = 'user_name';
  static const String _firstLaunchDoneKey = 'first_launch_done';
  static const String _activeSessionIdKey = 'active_session_id';
  static const String _activeSessionStartedAtKey = 'active_session_started_at';
  static const String _activeSessionCheckinMinutesKey = 'active_session_checkin_minutes';
  static const String _isActiveKey = 'is_active';

  static Future<void> setTrustedContacts(List<String> contacts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_contactsKey, jsonEncode(contacts));
  }

  static Future<List<String>> getTrustedContacts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_contactsKey);
    if (raw == null || raw.isEmpty) return <String>[];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return <String>[];
    return decoded.map((e) => e.toString()).toList();
  }

  static Future<void> setCheckinMinutes(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_checkinMinutesKey, minutes);
  }

  static Future<int> getCheckinMinutes() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_checkinMinutesKey) ?? 15;
  }

  static Future<void> setUserName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_nameKey, name.trim());
  }

  static Future<String> getUserName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_nameKey) ?? 'User';
  }

  static Future<void> setFirstLaunchDone(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_firstLaunchDoneKey, value);
  }

  static Future<bool> isFirstLaunchDone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_firstLaunchDoneKey) ?? false;
  }

  static Future<void> setActiveSession({
    required String sessionId,
    required int startedAtEpochMs,
    required int checkinMinutes,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_activeSessionIdKey, sessionId);
    await prefs.setInt(_activeSessionStartedAtKey, startedAtEpochMs);
    await prefs.setInt(_activeSessionCheckinMinutesKey, checkinMinutes);
    await prefs.setBool(_isActiveKey, true);
  }

  static Future<Map<String, dynamic>> getActiveSession() async {
    final prefs = await SharedPreferences.getInstance();
    return <String, dynamic>{
      'sessionId': prefs.getString(_activeSessionIdKey),
      'startedAt': prefs.getInt(_activeSessionStartedAtKey),
      'checkinMinutes': prefs.getInt(_activeSessionCheckinMinutesKey),
      'isActive': prefs.getBool(_isActiveKey) ?? false,
    };
  }

  static Future<void> clearActiveSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_activeSessionIdKey);
    await prefs.remove(_activeSessionStartedAtKey);
    await prefs.remove(_activeSessionCheckinMinutesKey);
    await prefs.setBool(_isActiveKey, false);
  }
}
