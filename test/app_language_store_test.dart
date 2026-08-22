import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/services/app_language_store.dart';

void main() {
  test('usa Sistema quando non esiste ancora una preferenza', () async {
    final preferences = _MemoryAppLanguagePreferences();
    final store = AppLanguageStore(preferences: preferences);

    expect(await store.load(), AppLanguageMode.system);
  });

  test('salva e ripristina la lingua scelta', () async {
    final preferences = _MemoryAppLanguagePreferences();
    final store = AppLanguageStore(preferences: preferences);

    await store.save(AppLanguageMode.english);

    expect(await store.load(), AppLanguageMode.english);
  });

  test('ignora in sicurezza un valore non riconosciuto', () async {
    final preferences = _MemoryAppLanguagePreferences('unknown');
    final store = AppLanguageStore(preferences: preferences);

    expect(await store.load(), AppLanguageMode.system);
  });
}

class _MemoryAppLanguagePreferences implements AppLanguagePreferences {
  _MemoryAppLanguagePreferences([this.value]);

  String? value;

  @override
  Future<String?> getString(String key) async => value;

  @override
  Future<void> setString(String key, String value) async {
    this.value = value;
  }
}
