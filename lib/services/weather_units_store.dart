import 'package:shared_preferences/shared_preferences.dart';

import '../models/weather_models.dart';

abstract interface class WeatherUnitsRepository {
  Future<WeatherUnitSystem> load();

  Future<void> save(WeatherUnitSystem units);
}

abstract interface class WeatherUnitsPreferences {
  Future<String?> getString(String key);

  Future<void> setString(String key, String value);
}

class SharedPreferencesWeatherUnitsPreferences
    implements WeatherUnitsPreferences {
  SharedPreferencesWeatherUnitsPreferences({SharedPreferencesAsync? delegate})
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

class WeatherUnitsStore implements WeatherUnitsRepository {
  WeatherUnitsStore({WeatherUnitsPreferences? preferences})
    : _preferences = preferences ?? SharedPreferencesWeatherUnitsPreferences();

  static const _storageKey = 'weather_units';
  final WeatherUnitsPreferences _preferences;

  @override
  Future<WeatherUnitSystem> load() async {
    final value = await _preferences.getString(_storageKey);
    return WeatherUnitSystem.values.firstWhere(
      (units) => units.storageValue == value,
      orElse: () => WeatherUnitSystem.metric,
    );
  }

  @override
  Future<void> save(WeatherUnitSystem units) =>
      _preferences.setString(_storageKey, units.storageValue);
}
