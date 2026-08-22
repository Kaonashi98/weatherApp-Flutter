import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLanguageMode { system, italian, english }

extension AppLanguageModeX on AppLanguageMode {
  Locale? get locale => switch (this) {
    AppLanguageMode.system => null,
    AppLanguageMode.italian => const Locale('it'),
    AppLanguageMode.english => const Locale('en'),
  };

  String get storageValue => name;
}

abstract interface class AppLanguageRepository {
  Future<AppLanguageMode> load();

  Future<void> save(AppLanguageMode mode);
}

abstract interface class AppLanguagePreferences {
  Future<String?> getString(String key);

  Future<void> setString(String key, String value);
}

class SharedPreferencesAppLanguagePreferences
    implements AppLanguagePreferences {
  SharedPreferencesAppLanguagePreferences({SharedPreferencesAsync? delegate})
    : _delegate = delegate;

  SharedPreferencesAsync? _delegate;
  SharedPreferencesAsync get _instance =>
      _delegate ??= SharedPreferencesAsync();

  @override
  Future<String?> getString(String key) => _instance.getString(key);

  @override
  Future<void> setString(String key, String value) =>
      _instance.setString(key, value);
}

class AppLanguageStore implements AppLanguageRepository {
  AppLanguageStore({AppLanguagePreferences? preferences})
    : _preferences = preferences ?? SharedPreferencesAppLanguagePreferences();

  static const _storageKey = 'app_language';
  final AppLanguagePreferences _preferences;

  @override
  Future<AppLanguageMode> load() async {
    final value = await _preferences.getString(_storageKey);
    return AppLanguageMode.values.firstWhere(
      (mode) => mode.storageValue == value,
      orElse: () => AppLanguageMode.system,
    );
  }

  @override
  Future<void> save(AppLanguageMode mode) =>
      _preferences.setString(_storageKey, mode.storageValue);
}
