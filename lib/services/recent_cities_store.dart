import 'package:shared_preferences/shared_preferences.dart';

abstract interface class RecentCitiesRepository {
  Future<List<String>> load();

  Future<List<String>> remember(String city);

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

  @override
  Future<List<String>> load() async {
    final storedCities = await _preferences.getStringList(_storageKey) ?? [];
    final updated = _uniqueNonEmpty(
      storedCities.map(_compactLocationLabel),
    ).take(maxRecentCities).toList();
    if (!_sameItems(storedCities, updated)) {
      await _preferences.setStringList(_storageKey, updated);
    }
    return updated;
  }

  @override
  Future<List<String>> remember(String city) async {
    final existing = await load();
    final updated = _uniqueNonEmpty([
      city,
      ...existing,
    ]).take(maxRecentCities).toList();
    await _preferences.setStringList(_storageKey, updated);
    return updated;
  }

  @override
  Future<void> clear() => _preferences.remove(_storageKey);

  List<String> _uniqueNonEmpty(Iterable<String> cities) {
    final normalized = <String>{};
    final result = <String>[];

    for (final city in cities) {
      final trimmed = city.trim();
      if (trimmed.isEmpty) continue;
      final key = _normalize(trimmed);
      if (!normalized.add(key)) continue;

      final parts = _normalizedParts(trimmed);
      final moreDetailedMatch = result.any((savedCity) {
        final savedParts = _normalizedParts(savedCity);
        return _isSameLocationVariant(parts, savedParts) &&
            savedParts.length >= parts.length;
      });
      if (moreDetailedMatch) continue;

      result.removeWhere((savedCity) {
        final savedParts = _normalizedParts(savedCity);
        final isLessDetailedVariant =
            _isSameLocationVariant(parts, savedParts) &&
            savedParts.length < parts.length;
        if (isLessDetailedVariant) normalized.remove(_normalize(savedCity));
        return isLessDetailedVariant;
      });

      result.add(trimmed);
    }

    return result;
  }

  List<String> _normalizedParts(String value) => value
      .split(',')
      .map(_normalize)
      .where((part) => part.isNotEmpty)
      .toList(growable: false);

  bool _isSameLocationVariant(List<String> first, List<String> second) {
    if (first.length < 2 || second.length < 2) return false;
    if (first.first != second.first || first.last != second.last) return false;

    final firstDetails = first.sublist(1, first.length - 1).toSet();
    final secondDetails = second.sublist(1, second.length - 1).toSet();
    return firstDetails.containsAll(secondDetails) ||
        secondDetails.containsAll(firstDetails);
  }

  String _normalize(String value) {
    const accents = 'àáâäãåèéêëìíîïòóôöõùúûüçñ';
    const plain = 'aaaaaaeeeeiiiiooooouuuucn';
    var result = value.trim().toLowerCase();
    for (var index = 0; index < accents.length; index++) {
      result = result.replaceAll(accents[index], plain[index]);
    }
    return result.replaceAll(RegExp(r'\s+'), ' ');
  }

  String _compactLocationLabel(String value) {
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
