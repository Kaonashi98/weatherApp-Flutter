import 'package:shared_preferences/shared_preferences.dart';

abstract interface class WhatsNewRepository {
  Future<String?> loadLastSeenVersion();
  Future<void> saveLastSeenVersion(String version);
}

class WhatsNewStore implements WhatsNewRepository {
  WhatsNewStore({SharedPreferencesAsync? preferences})
    : _preferences = preferences;

  static const _storageKey = 'whats_new_last_seen_version';
  SharedPreferencesAsync? _preferences;
  SharedPreferencesAsync get _instance =>
      _preferences ??= SharedPreferencesAsync();

  @override
  Future<String?> loadLastSeenVersion() => _instance.getString(_storageKey);

  @override
  Future<void> saveLastSeenVersion(String version) =>
      _instance.setString(_storageKey, version);
}
