import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/favorite_cities_store.dart';
import 'package:weather_app_flutter/services/recent_cities_store.dart';

void main() {
  for (final record in [
    '{broken',
    '{"version":1,"name":"Roma"}',
    '{"version":1,"name":123,"label":"Roma"}',
    '["Roma"]',
    '{"version":1,"name":"Roma","label":"Roma","sourceId":1e309}',
    '{"version":1,"name":"Roma","label":"Roma","sourceId":1.5}',
    '{"version":1,"name":"Roma","label":"Roma","latitude":91,"longitude":12}',
    '{"version":1,"name":"Roma","label":"Roma","latitude":41,"longitude":181}',
    '{"version":1,"name":"Roma","label":"Roma","latitude":41}',
    '{"version":1,"name":"Roma","label":"Roma","latitude":1e309,"longitude":12}',
  ]) {
    for (final favorites in [false, true]) {
      test(
        '${favorites ? "preferiti" : "recenti"} isolano il record danneggiato $record',
        () async {
          final preferences = _Preferences([record, 'Milano, Italia']);
          final locations = favorites
              ? await FavoriteCitiesStore(preferences: preferences).load()
              : await RecentCitiesStore(preferences: preferences).load();
          expect(locations.map((city) => city.label), ['Milano, Italia']);
          expect(preferences.values, [
            SavedLocation.legacy('Milano, Italia').toStorage(),
          ]);
        },
      );
    }
  }

  for (final favorites in [false, true]) {
    test(
      '${favorites ? "preferiti" : "recenti"} restano leggibili se la migrazione non può essere salvata',
      () async {
        final preferences = _Preferences(['Milano, Italia'])..failWrites = true;
        final recentStore = RecentCitiesStore(preferences: preferences);
        final favoriteStore = FavoriteCitiesStore(preferences: preferences);
        final locations = favorites
            ? await favoriteStore.load()
            : await recentStore.load();
        expect(locations.single.label, 'Milano, Italia');
        final city = SavedLocation.legacy('Roma, Italia');
        await expectLater(
          favorites ? favoriteStore.toggle(city) : recentStore.remember(city),
          throwsStateError,
        );
        expect(preferences.values, ['Milano, Italia']);
      },
    );
  }
}

class _Preferences
    implements FavoriteCitiesPreferences, RecentCitiesPreferences {
  _Preferences(this.values);
  List<String> values;
  bool failWrites = false;
  @override
  Future<List<String>?> getStringList(String key) async => List.of(values);
  @override
  Future<void> setStringList(String key, List<String> value) async {
    if (failWrites) throw StateError('Storage unavailable');
    values = List.of(value);
  }

  @override
  Future<void> remove(String key) async => values = [];
}
