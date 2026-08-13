import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/services/recent_cities_store.dart';

void main() {
  test(
    'salva le città recenti, elimina duplicati e ignora valori vuoti',
    () async {
      final store = RecentCitiesStore(preferences: _MemoryPreferences());

      await store.remember('Milano, Italia');
      await store.remember('Roma, Italia');
      await store.remember('roma, italia');
      await store.remember('  ');

      expect(await store.load(), ['roma, italia', 'Milano, Italia']);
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

    expect(await store.load(), [
      'Bisceglie, Puglia, Italia',
      'Milan, Missouri, Stati Uniti',
    ]);
  });

  test(
    'conserva località omonime che appartengono a province diverse',
    () async {
      final store = RecentCitiesStore(preferences: _MemoryPreferences());

      await store.remember('Bisceglie, Puglia, Italia');
      await store.remember('Bisceglie, Campania, Italia');

      expect(await store.load(), [
        'Bisceglie, Campania, Italia',
        'Bisceglie, Puglia, Italia',
      ]);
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
      await store.remember(city);
    }

    expect(await store.load(), [
      'Napoli, Italia',
      'Firenze, Italia',
      'Bologna, Italia',
      'Torino, Italia',
      'Milano, Italia',
    ]);
  });
}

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
