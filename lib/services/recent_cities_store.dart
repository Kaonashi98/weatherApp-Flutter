import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/weather_models.dart';

abstract interface class RecentCitiesRepository {
  Future<List<SavedLocation>> load();
  Future<List<SavedLocation>> remember(SavedLocation city);
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> cities);
  Future<void> clear();
}

abstract interface class RecentCitiesPreferences {
  Future<List<String>?> getStringList(String key);
  Future<void> setStringList(String key, List<String> value);
  Future<void> remove(String key);
}

class SharedPreferencesRecentCitiesPreferences
    implements RecentCitiesPreferences {
  SharedPreferencesRecentCitiesPreferences({SharedPreferencesAsync? delegate})
    : _delegate = delegate ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _delegate;

  @override
  Future<List<String>?> getStringList(String key) =>
      _delegate.getStringList(key);

  @override
  Future<void> setStringList(String key, List<String> value) =>
      _delegate.setStringList(key, value);

  @override
  Future<void> remove(String key) => _delegate.remove(key);
}

class RecentCitiesStore implements RecentCitiesRepository {
  RecentCitiesStore({RecentCitiesPreferences? preferences})
    : _preferences = preferences ?? SharedPreferencesRecentCitiesPreferences();

  static const _storageKey = 'recent_cities';
  static const maxRecentCities = 5;

  final RecentCitiesPreferences _preferences;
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
    final locations = normalizeLocations(
      stored.map(SavedLocation.fromStorage),
    ).take(maxRecentCities).toList(growable: false);
    final serialized = locations
        .map((location) => location.toStorage())
        .toList();
    if (!_sameItems(stored, serialized)) {
      try {
        await _preferences.setStringList(_storageKey, serialized);
      } catch (_) {
        // La migrazione è accessoria alla lettura: conserva le voci valide
        // anche quando la memoria è temporaneamente non scrivibile.
      }
    }
    return locations;
  }

  @override
  Future<List<SavedLocation>> remember(SavedLocation city) => _serialize(
    () async => _replaceAllUnlocked([city, ...await _loadUnlocked()]),
  );

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> cities) =>
      _serialize(() => _replaceAllUnlocked(cities));

  Future<List<SavedLocation>> _replaceAllUnlocked(
    List<SavedLocation> cities,
  ) async {
    final updated = normalizeLocations(
      cities,
    ).take(maxRecentCities).toList(growable: false);
    await _preferences.setStringList(
      _storageKey,
      updated.map((location) => location.toStorage()).toList(),
    );
    return updated;
  }

  @override
  Future<void> clear() => _serialize(() => _preferences.remove(_storageKey));

  /// Mantiene la voce più recente anche quando la traduzione rende uguali
  /// etichette provenienti dalla ricerca manuale e dalla posizione.
  static List<SavedLocation> normalizeLocations(
    Iterable<SavedLocation> locations,
  ) {
    final seen = <String>{};
    final seenLabels = <String>{};
    final result = <SavedLocation>[];
    for (var location in locations) {
      if (location.label.trim().isEmpty) continue;
      if (location.sourceId == null &&
          location.latitude == null &&
          location.longitude == null) {
        location = SavedLocation.legacy(_compactLocationLabel(location.label));
      }
      final normalizedLabel = location.label.trim().toLowerCase();
      if (!seen.add(location.stableKey) || !seenLabels.add(normalizedLabel)) {
        continue;
      }
      result.add(location);
    }
    return result;
  }

  static String _compactLocationLabel(String value) {
    final parts = value
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    if (parts.length < 4) return parts.join(', ');
    return [parts.first, parts[parts.length - 2], parts.last].join(', ');
  }

  bool _sameItems(List<String> first, List<String> second) {
    if (first.length != second.length) return false;
    for (var index = 0; index < first.length; index++) {
      if (first[index] != second[index]) return false;
    }
    return true;
  }
}
