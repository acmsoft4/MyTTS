import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/tts_models.dart';

/// Unified persistence wrapper:
/// - Sensitive API keys -> OS Keystore / Keychain / WebCrypto (`FlutterSecureStorage`)
///   with graceful fallback when WebCrypto is unavailable on plain HTTP.
/// - Preferences, dictionary, script, cloned voice metadata, saved scripts -> `SharedPreferences`.
class AppStorage {
  AppStorage({
    required SharedPreferences prefs,
    FlutterSecureStorage? secureStorage,
  }) : this._(prefs, secureStorage ?? const FlutterSecureStorage());

  AppStorage._(this._prefs, this._secure);

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure;

  static const String _kGeminiKey = 'tts.geminiApiKey';
  static const String _kRememberKey = 'tts.rememberGeminiKey';
  static const String _kFallbackKey = 'tts.geminiApiKeyFallback';

  Future<String> readGeminiApiKey() async {
    if (!getBool(_kRememberKey, defaultValue: true)) return '';
    try {
      final v = await _secure.read(key: _kGeminiKey);
      if (v != null && v.isNotEmpty) return v;
    } catch (_) {}
    return _prefs.getString(_kFallbackKey) ?? '';
  }

  Future<void> writeGeminiApiKey(String apiKey, {required bool remember}) async {
    await _prefs.setBool(_kRememberKey, remember);
    final trimmed = apiKey.trim();
    if (!remember || trimmed.isEmpty) {
      try {
        await _secure.delete(key: _kGeminiKey);
      } catch (_) {}
      await _prefs.remove(_kFallbackKey);
      return;
    }
    try {
      await _secure.write(key: _kGeminiKey, value: trimmed);
      await _prefs.remove(_kFallbackKey);
    } catch (_) {
      // Non-HTTPS Web environments without crypto.subtle fall back cleanly.
      await _prefs.setString(_kFallbackKey, trimmed);
    }
  }

  bool getRememberGeminiKey() => getBool(_kRememberKey, defaultValue: true);

  String getString(String key, {String defaultValue = ''}) =>
      _prefs.getString('tts.$key') ?? defaultValue;

  Future<void> setString(String key, String value) =>
      _prefs.setString('tts.$key', value);

  bool getBool(String key, {bool defaultValue = false}) =>
      _prefs.getBool('tts.$key') ?? defaultValue;

  Future<void> setBool(String key, bool value) =>
      _prefs.setBool('tts.$key', value);

  double getDouble(String key, {double defaultValue = 0.0}) =>
      _prefs.getDouble('tts.$key') ?? defaultValue;

  Future<void> setDouble(String key, double value) =>
      _prefs.setDouble('tts.$key', value);

  int getInt(String key, {int defaultValue = 0}) =>
      _prefs.getInt('tts.$key') ?? defaultValue;

  Future<void> setInt(String key, int value) =>
      _prefs.setInt('tts.$key', value);

  List<ClonedVoice> getClonedVoices() {
    final raw = _prefs.getString('tts.gmMine');
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ClonedVoice.fromJson)
          .where((v) => v.id.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveClonedVoices(List<ClonedVoice> voices) {
    return _prefs.setString(
      'tts.gmMine',
      jsonEncode(voices.map((v) => v.toJson()).toList()),
    );
  }

  List<SavedScript> getSavedScripts() {
    final raw = _prefs.getString('tts.savedScripts');
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(SavedScript.fromJson)
          .where((s) => s.id.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveSavedScripts(List<SavedScript> scripts) {
    return _prefs.setString(
      'tts.savedScripts',
      jsonEncode(scripts.map((s) => s.toJson()).toList()),
    );
  }
}
