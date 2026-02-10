import 'package:shared_preferences/shared_preferences.dart';

class PreferencesService {
  static const String _botTokenKey = 'bot_token';
  static const String _chatIdKey = 'chat_id';
  static const String _serviceEnabledKey = 'service_enabled';
  static const String _lastEventTimeKey = 'last_event_time';
  static const String _lastEventTypeKey = 'last_event_type';

  static Future<String> getBotToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_botTokenKey) ?? '';
  }

  static Future<void> setBotToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_botTokenKey, token);
  }

  static Future<String> getChatId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_chatIdKey) ?? '';
  }

  static Future<void> setChatId(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_chatIdKey, id);
  }

  static Future<bool> isServiceEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_serviceEnabledKey) ?? false;
  }

  static Future<void> setServiceEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_serviceEnabledKey, enabled);
  }

  static Future<DateTime?> getLastEventTime() async {
    final prefs = await SharedPreferences.getInstance();
    final millis = prefs.getInt(_lastEventTimeKey);
    if (millis == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(millis);
  }

  static Future<void> setLastEventTime(DateTime time) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastEventTimeKey, time.millisecondsSinceEpoch);
  }

  /// "charging" or "discharging"
  static Future<String?> getLastEventType() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastEventTypeKey);
  }

  static Future<void> setLastEventType(String type) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastEventTypeKey, type);
  }
}
