import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/services/v5_feature_hints_store.dart';

void main() {
  test('le tre vignette conservano conferme indipendenti', () async {
    final preferences = _MemoryPreferences();
    final firstSession = V5FeatureHintsStore(preferences: preferences);
    for (final hint in V5FeatureHint.values) {
      expect(await firstSession.hasSeen(hint), isFalse);
    }

    await firstSession.markSeen(V5FeatureHint.recentCities);
    await firstSession.markSeen(V5FeatureHint.favoriteCities);

    final nextSession = V5FeatureHintsStore(preferences: preferences);
    expect(await nextSession.hasSeen(V5FeatureHint.recentCities), isTrue);
    expect(await nextSession.hasSeen(V5FeatureHint.favoriteCities), isTrue);
    expect(await nextSession.hasSeen(V5FeatureHint.todayTomorrow), isFalse);
  });
}

class _MemoryPreferences implements V5FeatureHintsPreferences {
  final Map<String, bool> values = {};

  @override
  Future<bool?> getBool(String key) async => values[key];

  @override
  Future<void> setBool(String key, bool value) async {
    values[key] = value;
  }
}
