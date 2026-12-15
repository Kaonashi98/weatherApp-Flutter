import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/weather_units_store.dart';

void main() {
  test('salva e ripristina le unità imperiali', () async {
    final preferences = _MemoryWeatherUnitsPreferences();
    final store = WeatherUnitsStore(preferences: preferences);

    expect(await store.load(), WeatherUnitSystem.metric);
    await store.save(WeatherUnitSystem.imperial);

    expect(preferences.value, 'imperial');
    expect(await store.load(), WeatherUnitSystem.imperial);
  });
}

class _MemoryWeatherUnitsPreferences implements WeatherUnitsPreferences {
  String? value;

  @override
  Future<String?> getString(String key) async => value;

  @override
  Future<void> setString(String key, String value) async {
    this.value = value;
  }
}
