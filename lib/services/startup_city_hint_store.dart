import 'package:shared_preferences/shared_preferences.dart';

abstract interface class StartupCityHintRepository {
  Future<bool> hasSeenHint();
  Future<void> markHintSeen();
}

class StartupCityHintStore implements StartupCityHintRepository {
  StartupCityHintStore({SharedPreferencesAsync? preferences})
    : _preferences = preferences;

  static const _storageKey = 'startup_city_hint_v5_guide3_seen';
  SharedPreferencesAsync? _preferences;
  SharedPreferencesAsync get _instance =>
      _preferences ??= SharedPreferencesAsync();

  @override
  Future<bool> hasSeenHint() async =>
      await _instance.getBool(_storageKey) ?? false;

  @override
  Future<void> markHintSeen() => _instance.setBool(_storageKey, true);
}
