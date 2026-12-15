import 'package:shared_preferences/shared_preferences.dart';

import '../models/weather_models.dart';

abstract interface class StartupCityRepository {
  Future<SavedLocation?> load();
  Future<void> save(SavedLocation location);
  Future<void> clear();
}

abstract interface class StartupCityPreferences {
  Future<String?> getString(String key);
  Future<void> setString(String key, String value);
  Future<void> remove(String key);
}

class SharedPreferencesStartupCityPreferences
    implements StartupCityPreferences {
  SharedPreferencesStartupCityPreferences({SharedPreferencesAsync? delegate})
    : _delegate = delegate;

  SharedPreferencesAsync? _delegate;
  SharedPreferencesAsync get _instance =>
      _delegate ??= SharedPreferencesAsync();

  @override
  Future<String?> getString(String key) => _instance.getString(key);

  @override
  Future<void> setString(String key, String value) =>
      _instance.setString(key, value);

  @override
  Future<void> remove(String key) => _instance.remove(key);
}

class StartupCityStore implements StartupCityRepository {
  StartupCityStore({StartupCityPreferences? preferences})
    : _preferences = preferences ?? SharedPreferencesStartupCityPreferences();

  static const _storageKey = 'startup_city_v1';
  final StartupCityPreferences _preferences;

  @override
  Future<SavedLocation?> load() async {
    final stored = await _preferences.getString(_storageKey);
    if (stored == null || !stored.trimLeft().startsWith('{')) return null;
    final location = SavedLocation.fromStorage(stored);
    return location.name.isEmpty ||
            location.label.isEmpty ||
            (location.sourceId == null && location.latitude == null)
        ? null
        : location;
  }

  @override
  Future<void> save(SavedLocation location) =>
      _preferences.setString(_storageKey, location.toStorage());

  @override
  Future<void> clear() => _preferences.remove(_storageKey);
}
