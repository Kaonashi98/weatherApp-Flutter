import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/weather_models.dart';

abstract interface class FavoriteCitiesRepository {
  Future<List<SavedLocation>> load();
  Future<List<SavedLocation>> toggle(SavedLocation city);
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> cities);
}

abstract interface class FavoriteCitiesPreferences {
  Future<List<String>?> getStringList(String key);
  Future<void> setStringList(String key, List<String> value);
}

class SharedPreferencesFavoriteCitiesPreferences
    implements FavoriteCitiesPreferences {
  SharedPreferencesFavoriteCitiesPreferences({SharedPreferencesAsync? delegate})
    : _delegate = delegate;

  SharedPreferencesAsync? _delegate;
  SharedPreferencesAsync get _instance =>
      _delegate ??= SharedPreferencesAsync();

  @override
  Future<List<String>?> getStringList(String key) =>
      _instance.getStringList(key);

  @override
  Future<void> setStringList(String key, List<String> value) =>
      _instance.setStringList(key, value);
}

class FavoriteCitiesStore implements FavoriteCitiesRepository {
  FavoriteCitiesStore({FavoriteCitiesPreferences? preferences})
    : _preferences =
          preferences ?? SharedPreferencesFavoriteCitiesPreferences();

  static const _storageKey = 'favorite_cities';
  static const maxFavoriteCities = 8;

  final FavoriteCitiesPreferences _preferences;
  Future<void> _operationTail = Future.value();

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final completer = Completer<T>();
    _operationTail = _operationTail.then((_) async {
      try {
        completer.complete(await operation());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    return completer.future;
  }

  @override
  Future<List<SavedLocation>> load() => _serialize(_loadUnlocked);

  Future<List<SavedLocation>> _loadUnlocked() async {
    final stored = await _preferences.getStringList(_storageKey) ?? [];
    final locations = _normalizeLocations(
      stored.map(SavedLocation.fromStorage),
    ).take(maxFavoriteCities).toList(growable: false);
    final serialized = locations
        .map((location) => location.toStorage())
        .toList();
    if (!_sameItems(stored, serialized)) {
      try {
        await _preferences.setStringList(_storageKey, serialized);
      } catch (_) {
        // Un errore di migrazione non rende illeggibili i preferiti salvati.
      }
    }
    return locations;
  }

  @override
  Future<List<SavedLocation>> toggle(SavedLocation city) =>
      _serialize(() => _toggleUnlocked(city));

  Future<List<SavedLocation>> _toggleUnlocked(SavedLocation city) async {
    if (city.label.trim().isEmpty) return _loadUnlocked();
    final current = await _loadUnlocked();
    final isSaved = current.any(
      (location) => location.stableKey == city.stableKey,
    );
    return _replaceAllUnlocked(
      isSaved
          ? current
                .where((location) => location.stableKey != city.stableKey)
                .toList()
          : [city, ...current],
    );
  }

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> cities) =>
      _serialize(() => _replaceAllUnlocked(cities));

  Future<List<SavedLocation>> _replaceAllUnlocked(
    List<SavedLocation> cities,
  ) async {
    final updated = _normalizeLocations(
      cities,
    ).take(maxFavoriteCities).toList(growable: false);
    await _preferences.setStringList(
      _storageKey,
      updated.map((location) => location.toStorage()).toList(),
    );
    return updated;
  }

  List<SavedLocation> _normalizeLocations(Iterable<SavedLocation> locations) {
    final seen = <String>{};
    final result = <SavedLocation>[];
    for (final location in locations) {
      if (location.label.trim().isEmpty || !seen.add(location.stableKey)) {
        continue;
      }
      result.add(location);
    }
    return result;
  }

  bool _sameItems(List<String> first, List<String> second) {
    if (first.length != second.length) return false;
    for (var index = 0; index < first.length; index++) {
      if (first[index] != second[index]) return false;
    }
    return true;
  }
}
