import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/startup_city_store.dart';

void main() {
  test('ripristina una città identificata e la rimuove su richiesta', () async {
    final preferences = _MemoryPreferences();
    final store = StartupCityStore(preferences: preferences);
    const city = SavedLocation(
      name: 'Roma',
      country: 'Italia',
      label: 'Roma, Lazio, Italia',
      sourceId: 3169070,
      latitude: 41.8919,
      longitude: 12.5113,
      countryCode: 'IT',
      timezoneId: 'Europe/Rome',
    );

    expect(await store.load(), isNull);
    await store.save(city);
    expect((await store.load())?.stableKey, city.stableKey);
    await store.clear();
    expect(await store.load(), isNull);
  });

  test('non apre una città da una preferenza danneggiata', () async {
    final preferences = _MemoryPreferences()..value = '{broken';
    final store = StartupCityStore(preferences: preferences);
    expect(await store.load(), isNull);
  });

  test('selezionare una seconda città sostituisce la prima', () async {
    final store = StartupCityStore(preferences: _MemoryPreferences());
    const roma = SavedLocation(
      name: 'Roma',
      country: 'Italia',
      label: 'Roma, Lazio, Italia',
      sourceId: 3169070,
      latitude: 41.8919,
      longitude: 12.5113,
      countryCode: 'IT',
      timezoneId: 'Europe/Rome',
    );
    const milano = SavedLocation(
      name: 'Milano',
      country: 'Italia',
      label: 'Milano, Lombardia, Italia',
      sourceId: 3173435,
      latitude: 45.4642,
      longitude: 9.1900,
      countryCode: 'IT',
      timezoneId: 'Europe/Rome',
    );

    await store.save(roma);
    await store.save(milano);
    expect((await store.load())?.stableKey, milano.stableKey);
  });
}

class _MemoryPreferences implements StartupCityPreferences {
  String? value;

  @override
  Future<String?> getString(String key) async => value;

  @override
  Future<void> setString(String key, String value) async {
    this.value = value;
  }

  @override
  Future<void> remove(String key) async {
    value = null;
  }
}
