import 'package:shared_preferences/shared_preferences.dart';

enum V5FeatureHint {
  recentCities,
  favoriteCities,
  todayTomorrow,
  dayBrief,
  precipitation,
  chart;

  String get version => switch (this) {
    recentCities || favoriteCities || todayTomorrow => 'v5',
    dayBrief || precipitation || chart => 'v6',
  };
}

abstract interface class V5FeatureHintsRepository {
  Future<bool> hasSeen(V5FeatureHint hint);
  Future<void> markSeen(V5FeatureHint hint);
}

abstract interface class V5FeatureHintsPreferences {
  Future<bool?> getBool(String key);
  Future<void> setBool(String key, bool value);
}

class SharedPreferencesV5FeatureHintsPreferences
    implements V5FeatureHintsPreferences {
  SharedPreferencesV5FeatureHintsPreferences({SharedPreferencesAsync? delegate})
    : _delegate = delegate;

  SharedPreferencesAsync? _delegate;
  SharedPreferencesAsync get _instance =>
      _delegate ??= SharedPreferencesAsync();

  @override
  Future<bool?> getBool(String key) => _instance.getBool(key);

  @override
  Future<void> setBool(String key, bool value) => _instance.setBool(key, value);
}

class V5FeatureHintsStore implements V5FeatureHintsRepository {
  V5FeatureHintsStore({V5FeatureHintsPreferences? preferences})
    : _preferences =
          preferences ?? SharedPreferencesV5FeatureHintsPreferences();

  final V5FeatureHintsPreferences _preferences;

  String _key(V5FeatureHint hint) =>
      '${hint.version}_feature_hint_guide3_${hint.name}_seen';

  @override
  Future<bool> hasSeen(V5FeatureHint hint) async =>
      await _preferences.getBool(_key(hint)) ?? false;

  @override
  Future<void> markSeen(V5FeatureHint hint) =>
      _preferences.setBool(_key(hint), true);
}
