import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/favorite_cities_store.dart';

void main() {
  test('aggiunge e rimuove un preferito mantenendo l ordine locale', () async {
    final preferences = _MemoryFavoritePreferences();
    final store = FavoriteCitiesStore(preferences: preferences);

    expect(_labels(await store.toggle(_legacy('Roma, Lazio, Italia'))), [
      'Roma, Lazio, Italia',
    ]);
    expect(_labels(await store.toggle(_legacy('Milano, Lombardia, Italia'))), [
      'Milano, Lombardia, Italia',
      'Roma, Lazio, Italia',
    ]);
    expect(_labels(await store.toggle(_legacy('Roma, Lazio, Italia'))), [
      'Milano, Lombardia, Italia',
    ]);
  });

  test('elimina duplicati e limita i preferiti salvati', () async {
    final preferences = _MemoryFavoritePreferences();
    final store = FavoriteCitiesStore(preferences: preferences);

    for (var index = 0; index < 10; index++) {
      await store.toggle(_legacy('Città $index, Italia'));
    }

    final saved = await store.load();
    expect(saved, hasLength(FavoriteCitiesStore.maxFavoriteCities));
    expect(saved.first.label, 'Città 9, Italia');
    expect(saved.last.label, 'Città 2, Italia');
  });

  test('serializza toggle concorrenti senza perdere preferiti', () async {
    final store = FavoriteCitiesStore(
      preferences: _DelayedFavoritePreferences(),
    );

    await Future.wait([
      store.toggle(_legacy('Roma, Lazio, Italia')),
      store.toggle(_legacy('Milano, Lombardia, Italia')),
    ]);

    expect(_labels(await store.load()), [
      'Milano, Lombardia, Italia',
      'Roma, Lazio, Italia',
    ]);
  });
}

SavedLocation _legacy(String label) => SavedLocation.legacy(label);

List<String> _labels(List<SavedLocation> locations) =>
    locations.map((location) => location.label).toList();

class _MemoryFavoritePreferences implements FavoriteCitiesPreferences {
  List<String>? values;

  @override
  Future<List<String>?> getStringList(String key) async =>
      values == null ? null : List.of(values!);

  @override
  Future<void> setStringList(String key, List<String> value) async {
    values = List.of(value);
  }
}

class _DelayedFavoritePreferences extends _MemoryFavoritePreferences {
  @override
  Future<List<String>?> getStringList(String key) async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    return super.getStringList(key);
  }
}
