import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/recent_cities_store.dart';

void main() {
  test(
    'salva le città recenti, elimina duplicati e ignora valori vuoti',
    () async {
      final store = RecentCitiesStore(preferences: _MemoryPreferences());

      await store.remember(SavedLocation.legacy('Milano, Italia'));
      await store.remember(SavedLocation.legacy('Roma, Italia'));
      await store.remember(SavedLocation.legacy('roma, italia'));
      await store.remember(SavedLocation.legacy('  '));

      expect(_labels(await store.load()), ['roma, italia', 'Milano, Italia']);
    },
  );

  test('cancella tutta la cronologia locale', () async {
    final store = RecentCitiesStore(
      preferences: _MemoryPreferences({
        'recent_cities': ['Roma, Italia'],
      }),
    );

    await store.clear();

    expect(await store.load(), isEmpty);
  });

  test('rimuove provincia o contea dalle etichette già salvate', () async {
    final store = RecentCitiesStore(
      preferences: _MemoryPreferences({
        'recent_cities': [
          'Bisceglie, BAT, Puglia, Italia',
          'Milan, Sullivan County, Missouri, Stati Uniti',
        ],
      }),
    );

    expect(_labels(await store.load()), [
      'Bisceglie, Puglia, Italia',
      'Milan, Missouri, Stati Uniti',
    ]);
  });

  test(
    'conserva località omonime che appartengono a province diverse',
    () async {
      final store = RecentCitiesStore(preferences: _MemoryPreferences());

      await store.remember(SavedLocation.legacy('Bisceglie, Puglia, Italia'));
      await store.remember(SavedLocation.legacy('Bisceglie, Campania, Italia'));

      expect(_labels(await store.load()), [
        'Bisceglie, Campania, Italia',
        'Bisceglie, Puglia, Italia',
      ]);
    },
  );

  test(
    'elimina località con la stessa etichetta ma identità diverse',
    () async {
      final store = RecentCitiesStore(preferences: _MemoryPreferences());

      await store.remember(
        const SavedLocation(
          sourceId: 3169070,
          name: 'Roma',
          country: 'Italia',
          countryCode: 'IT',
          admin1: 'Lazio',
          latitude: 41.8919,
          longitude: 12.5113,
          label: 'Roma, Lazio, Italia',
        ),
      );
      await store.remember(
        const SavedLocation(
          name: 'Roma',
          country: 'Italia',
          countryCode: 'IT',
          admin1: 'Lazio',
          latitude: 41.9001,
          longitude: 12.5001,
          label: 'Roma, Lazio, Italia',
        ),
      );

      final locations = await store.load();
      expect(locations, hasLength(1));
      expect(locations.single.sourceId, isNull);
      expect(locations.single.latitude, 41.9001);
    },
  );

  test('conserva al massimo cinque città dalla più recente', () async {
    final store = RecentCitiesStore(preferences: _MemoryPreferences());

    for (final city in [
      'Roma, Italia',
      'Milano, Italia',
      'Torino, Italia',
      'Bologna, Italia',
      'Firenze, Italia',
      'Napoli, Italia',
    ]) {
      await store.remember(SavedLocation.legacy(city));
    }

    expect(_labels(await store.load()), [
      'Napoli, Italia',
      'Firenze, Italia',
      'Bologna, Italia',
      'Torino, Italia',
      'Milano, Italia',
    ]);
  });

  test('serializza salvataggi concorrenti senza perdere città', () async {
    final store = RecentCitiesStore(preferences: _DelayedMemoryPreferences());

    await Future.wait([
      store.remember(SavedLocation.legacy('Roma, Italia')),
      store.remember(SavedLocation.legacy('Milano, Italia')),
    ]);

    expect(_labels(await store.load()), ['Milano, Italia', 'Roma, Italia']);
  });
}

List<String> _labels(List<SavedLocation> locations) =>
    locations.map((location) => location.label).toList();

class _MemoryPreferences implements RecentCitiesPreferences {
  _MemoryPreferences([Map<String, List<String>>? values])
    : _values = values ?? {};

  final Map<String, List<String>> _values;

  @override
  Future<List<String>?> getStringList(String key) async => _values[key];

  @override
  Future<void> remove(String key) async {
    _values.remove(key);
  }

  @override
  Future<void> setStringList(String key, List<String> value) async {
    _values[key] = List.of(value);
  }
}

class _DelayedMemoryPreferences extends _MemoryPreferences {
  @override
  Future<List<String>?> getStringList(String key) async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    return super.getStringList(key);
  }
}
