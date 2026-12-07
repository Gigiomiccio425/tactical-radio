import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_settings.dart';
import '../models/radio_notice.dart';
import '../models/session.dart';

class StorageService {
  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  static const _sessionKey = 'tactical.session';
  static const _channelKeyPrefix = 'tactical.channelKey.';
  static const _settingsKey = 'tactical.settings';
  static const _noticesKey = 'tactical.notices';

  Future<Session?> loadSession() async {
    final raw = await _secure.read(key: _sessionKey);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      return Session.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSession(Session session) async {
    await _secure.write(key: _sessionKey, value: jsonEncode(session.toJson()));
  }

  Future<void> clearSession() async {
    await _secure.delete(key: _sessionKey);
    final all = await _secure.readAll();
    for (final key in all.keys.where((key) => key.startsWith(_channelKeyPrefix))) {
      await _secure.delete(key: key);
    }
  }

  Future<Map<String, String>> loadChannelKeys() async {
    final all = await _secure.readAll();
    return {
      for (final entry in all.entries)
        if (entry.key.startsWith(_channelKeyPrefix))
          entry.key.substring(_channelKeyPrefix.length): entry.value,
    };
  }

  Future<String?> loadChannelKey(String channelId) {
    return _secure.read(key: '$_channelKeyPrefix$channelId');
  }

  Future<void> saveChannelKey(String channelId, String key) {
    return _secure.write(key: '$_channelKeyPrefix$channelId', value: key);
  }

  Future<void> deleteChannelKey(String channelId) {
    return _secure.delete(key: '$_channelKeyPrefix$channelId');
  }

  Future<AppSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_settingsKey);
    if (raw == null || raw.isEmpty) {
      return AppSettings.defaults();
    }
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return AppSettings.defaults();
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  Future<List<RadioNotice>> loadNotices() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_noticesKey);
    if (raw == null || raw.isEmpty) {
      return const [];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return const [];
      }
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(RadioNotice.fromJson)
          .where((notice) => notice.id.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveNotices(List<RadioNotice> notices) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _noticesKey,
      jsonEncode(notices.map((notice) => notice.toJson()).toList()),
    );
  }
}
