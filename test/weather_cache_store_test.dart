import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:weather_app_flutter/main.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/app_language_store.dart';
import 'package:weather_app_flutter/services/favorite_cities_store.dart';
import 'package:weather_app_flutter/services/recent_cities_store.dart';
import 'package:weather_app_flutter/services/weather_cache_store.dart';
import 'package:weather_app_flutter/services/weather_service.dart';
import 'package:weather_app_flutter/services/weather_units_store.dart';
import 'package:weather_app_flutter/services/whats_new_store.dart';

import 'italian_phone.dart';

void main() {
  useItalianPhone();
  test('V6 conserva serie compresse e limita le previsioni a 24 ore', () async {
    final prefs = _MemoryPreferences();
    final store = WeatherCacheStore(preferences: prefs);
    final time = DateTime.utc(2026, 12, 12, 10);
    final snapshot = CachedWeatherSnapshot(
      weather: _weather.copyWith(
        todayHours: List.filled(24, _weather.hourlyForecast.first),
        hourlyForecast: List.filled(168, _weather.hourlyForecast.first),
      ),
      currentFetchedAt: time,
      forecastFetchedAt: time,
      unitSystem: WeatherUnitSystem.metric,
      languageCode: 'it',
    );
    await store.save(snapshot);
    expect(prefs.values.values.first, startsWith('gz:'));
    expect((await store.load())!.weather.todayHours, hasLength(24));
    expect(
      (await store.loadForLocation(
        _weather.savedLocation,
      ))!.weather.hourlyForecast,
      hasLength(168),
    );
    expect(
      CachedWeatherSnapshot.forecastValid(
        time,
        time.add(const Duration(hours: 23, minutes: 59)),
      ),
      isTrue,
    );
    expect(
      CachedWeatherSnapshot.forecastValid(
        time,
        time.add(const Duration(hours: 24)),
      ),
      isFalse,
    );
    expect(
      CachedWeatherSnapshot.forecastValid(
        time,
        time.subtract(const Duration(minutes: 1)),
      ),
      isFalse,
    );
    prefs.values['weather_cache_v1'] = 'gz:AAAA';
    expect(await store.load(), isNull);
  });

  testWidgets(
    'perdita di rete conserva le previsioni e mostra il meteo salvato',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _OnlineThenOfflineService();
      addTearDown(service.dispose);
      await tester.pumpWidget(
        WeatherApp(
          weatherService: service,
          recentCitiesRepository: _SingleRecentRepository(
            _weather.savedLocation,
          ),
          favoriteCitiesRepository: _EmptyFavoriteRepository(),
          appLanguageRepository: _ItalianLanguageRepository(),
          weatherUnitsRepository: _MetricUnitsRepository(),
          weatherCacheRepository: _EmptyCacheRepository(),
          whatsNewRepository: _SeenWhatsNewRepository(),
          now: () => DateTime(2026, 9, 15, 16),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(
        find.byKey(const ValueKey('recent-city-geonames:3169070')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('PREVISIONI'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.byKey(const ValueKey('refresh-weather-button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.byKey(const ValueKey('offline-weather-banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('weather-view-selector')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('forecast-weather-view')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('una cache lenta non modifica una schermata già chiusa', (
    tester,
  ) async {
    final cache = _DelayedCacheRepository();
    final service = _OfflineWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        weatherService: service,
        recentCitiesRepository: _SingleRecentRepository(_weather.savedLocation),
        favoriteCitiesRepository: _EmptyFavoriteRepository(),
        appLanguageRepository: _ItalianLanguageRepository(),
        weatherUnitsRepository: _MetricUnitsRepository(),
        weatherCacheRepository: cache,
        whatsNewRepository: _SeenWhatsNewRepository(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(
      find.byKey(const ValueKey('recent-city-geonames:3169070')),
    );
    await tester.pump();
    expect(cache.requested, isTrue);
    await tester.pumpWidget(const SizedBox());
    cache.pending.complete(null);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  test('salva e ripristina meteo, previsioni e date separate', () async {
    final preferences = _MemoryPreferences();
    final store = WeatherCacheStore(preferences: preferences);
    final snapshot = CachedWeatherSnapshot(
      weather: _weather.copyWith(
        yesterdayMeanTemperature: 19.5,
        todayMeanTemperature: 20.5,
        tomorrowMeanTemperature: 21.5,
      ),
      currentFetchedAt: DateTime(2026, 9, 15, 15, 28),
      forecastFetchedAt: DateTime(2026, 9, 15, 14, 55),
      unitSystem: WeatherUnitSystem.metric,
      languageCode: 'it',
    );

    await store.save(snapshot);
    final restored = await store.load();

    expect(restored, isNotNull);
    final encoded =
        jsonDecode(WeatherCacheCodec.encode(snapshot)) as Map<String, dynamic>;
    expect(encoded['forecastFetchedAt'], endsWith('Z'));
    encoded['forecastFetchedAt'] = snapshot.forecastFetchedAt.toIso8601String();
    expect(
      WeatherCacheCodec.decode(jsonEncode(encoded)).forecastFetchedAt,
      snapshot.forecastFetchedAt,
    );
    expect(restored!.currentFetchedAt, snapshot.currentFetchedAt);
    expect(restored.forecastFetchedAt, snapshot.forecastFetchedAt);
    expect(restored.weather.locationLabel, 'Roma, Lazio, Italia');
    expect(restored.weather.updatedAt, DateTime(2026, 9, 15, 15, 25));
    expect(restored.weather.hourlyForecast.single.temperature, 25);
    expect(restored.weather.dailyForecast.single.maximumTemperature, 27);
    expect(restored.weather.yesterdayMeanTemperature, 19.5);
    expect(restored.weather.todayMeanTemperature, 20.5);
    expect(restored.weather.tomorrowMeanTemperature, 21.5);
    expect(restored.weather.airQuality?.europeanAqi, 31);
    expect(restored.weather.solarNoon, '2026-09-15T13:02:00');
    expect(
      (await store.loadForLocation(_weather.savedLocation))?.weather.city,
      'Roma',
    );
    expect(preferences.values, hasLength(2));
  });

  test('ignora in sicurezza una cache danneggiata', () async {
    final preferences = _MemoryPreferences()
      ..values['weather_cache_v1'] = '{non-json';
    final store = WeatherCacheStore(preferences: preferences);

    expect(await store.load(), isNull);
  });

  test('interpreta la visibilità della vecchia cache imperiale in metri', () {
    final snapshot = CachedWeatherSnapshot(
      weather: _weather.copyWith(
        visibility: 12000,
        visibilityUnit: 'm',
        temperatureUnit: '°F',
        windSpeedUnit: 'mph',
        precipitationUnit: 'in',
        snowfallUnit: 'in',
      ),
      currentFetchedAt: DateTime.utc(2026, 9, 15),
      forecastFetchedAt: DateTime.utc(2026, 9, 15),
      unitSystem: WeatherUnitSystem.imperial,
      languageCode: 'it',
    );
    final legacy =
        jsonDecode(WeatherCacheCodec.encode(snapshot)) as Map<String, dynamic>;
    legacy['version'] = 1;
    (legacy['weather'] as Map<String, dynamic>)['visibilityUnit'] = 'ft';

    final restored = WeatherCacheCodec.decode(jsonEncode(legacy));
    expect(restored.weather.visibility, 12000);
    expect(restored.weather.visibilityUnit, 'm');
  });

  test('cache V5 in metri e campo corrotto isolato', () {
    final snapshot = CachedWeatherSnapshot(
      weather: _weather.copyWith(visibility: 27420, usesIanaTime: true),
      currentFetchedAt: DateTime.utc(2026, 9, 15),
      forecastFetchedAt: DateTime.utc(2026, 9, 15),
      unitSystem: WeatherUnitSystem.metric,
      languageCode: 'it',
    );
    final json =
        jsonDecode(WeatherCacheCodec.encode(snapshot)) as Map<String, dynamic>;
    final data = json['weather'] as Map<String, dynamic>;
    data.remove('usesIanaTime');
    final legacy = WeatherCacheCodec.decode(jsonEncode(json));
    expect(legacy.weather.visibility, 27420);
    expect(legacy.weather.usesIanaTime, isFalse);
    data['visibilityUnit'] = 'ft';
    final untrusted = WeatherCacheCodec.decode(jsonEncode(json));
    expect(untrusted.weather.visibility, isNull);
    expect(untrusted.weather.temperature, snapshot.weather.temperature);
    expect(
      untrusted.currentFetchedAt.isAtSameMomentAs(snapshot.currentFetchedAt),
      isTrue,
    );
  });

  testWidgets('all avvio resta sulla ricerca anche se esiste una cache', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _OfflineWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        weatherService: service,
        recentCitiesRepository: _EmptyRecentRepository(),
        favoriteCitiesRepository: _EmptyFavoriteRepository(),
        appLanguageRepository: _ItalianLanguageRepository(),
        weatherUnitsRepository: _MetricUnitsRepository(),
        weatherCacheRepository: _SnapshotRepository(
          CachedWeatherSnapshot(
            weather: _weather,
            currentFetchedAt: DateTime(2026, 9, 15, 15, 28),
            forecastFetchedAt: DateTime(2026, 9, 15, 14, 55),
            unitSystem: WeatherUnitSystem.metric,
            languageCode: 'it',
          ),
        ),
        whatsNewRepository: _SeenWhatsNewRepository(),
        now: () => DateTime(2026, 9, 15, 16),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Meteo e previsioni per la tua città'), findsOneWidget);
    expect(find.byKey(const ValueKey('weather-location-label')), findsNothing);
    expect(find.byKey(const ValueKey('offline-weather-banner')), findsNothing);
    expect(service.refreshCalls, 0);
  });

  testWidgets('mostra le novità V6 una volta e le rende accessibili', (
    tester,
  ) async {
    final whatsNew = _RecordingWhatsNewRepository();
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _EmptyRecentRepository(),
        favoriteCitiesRepository: _EmptyFavoriteRepository(),
        appLanguageRepository: _ItalianLanguageRepository(),
        weatherUnitsRepository: _MetricUnitsRepository(),
        weatherCacheRepository: _EmptyCacheRepository(),
        whatsNewRepository: whatsNew,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byKey(const ValueKey('whats-new-dialog')), findsOneWidget);
    expect(whatsNew.savedVersion, isNull);
    await tester.tap(find.byKey(const ValueKey('close-whats-new')));
    await tester.pump(const Duration(milliseconds: 350));
    expect(whatsNew.savedVersion, '1.6.0');
    await tester.tap(find.byKey(const ValueKey('settings-button')));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('show-whats-new-button')),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.byKey(const ValueKey('show-whats-new-button')), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('show-whats-new-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('show-whats-new-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('release-history')), findsOneWidget);
    expect(find.byKey(const ValueKey('release-V6')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('release-V5')),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.byKey(const ValueKey('release-V5')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('release-V4')),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.byKey(const ValueKey('release-V4')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('release-V3')),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.byKey(const ValueKey('release-V3')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('release-V2')),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.drag(
      find.byKey(const ValueKey('release-history')),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('release-V2')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Previsioni orarie per le prossime 24 ore e giornaliere per 7 giorni.',
      ),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('release-V1')),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.drag(
      find.byKey(const ValueKey('release-history')),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('release-V1')));
    await tester.pumpAndSettle();
    expect(
      find.text('Meteo attuale con temperatura, umidità e vento.'),
      findsOneWidget,
    );
  });

  testWidgets('un recente apre i propri dati salvati quando non c è rete', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final snapshot = CachedWeatherSnapshot(
      weather: _weather,
      currentFetchedAt: DateTime(2026, 9, 15, 15, 28),
      forecastFetchedAt: DateTime(2026, 9, 15, 14, 55),
      unitSystem: WeatherUnitSystem.metric,
      languageCode: 'it',
    );
    final service = _OfflineWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        weatherService: service,
        recentCitiesRepository: _SingleRecentRepository(_weather.savedLocation),
        favoriteCitiesRepository: _EmptyFavoriteRepository(),
        appLanguageRepository: _ItalianLanguageRepository(),
        weatherUnitsRepository: _MetricUnitsRepository(),
        weatherCacheRepository: _LocationOnlySnapshotRepository(snapshot),
        whatsNewRepository: _SeenWhatsNewRepository(),
        now: () => DateTime(2026, 9, 15, 16),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(
      find.byKey(const ValueKey('recent-city-geonames:3169070')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.byKey(const ValueKey('weather-location-label')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('offline-weather-banner')),
      findsOneWidget,
    );
    expect(find.text('Sei offline'), findsOneWidget);
    expect(
      find.textContaining('Ultimo aggiornamento: 15 settembre 2026, 15:25'),
      findsOneWidget,
    );
    expect(
      find.text('Previsioni salvate · potrebbero essere cambiate'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('weather-view-selector')), findsOneWidget);

    double markerProgress(String trackId) {
      final line = tester.getRect(
        find.byKey(ValueKey('$trackId-timeline-line')),
      );
      final marker = tester.getRect(
        find.byKey(ValueKey('$trackId-current-position')),
      );
      return (marker.center.dx - line.left) / line.width;
    }

    expect(markerProgress('sun'), closeTo(0.69, 0.03));
    expect(markerProgress('moon'), closeTo(0.44, 0.03));
    expect(find.text('≈ 13:02'), findsOneWidget);
    expect(find.text('≈ 16:08'), findsOneWidget);
    expect(find.text('≈ Orario stimato'), findsOneWidget);
  });

  testWidgets('la città suggerita selezionata non ha il bordo nero', (
    tester,
  ) async {
    final service = _OfflineWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        weatherService: service,
        recentCitiesRepository: _EmptyRecentRepository(),
        favoriteCitiesRepository: _EmptyFavoriteRepository(),
        appLanguageRepository: _ItalianLanguageRepository(),
        weatherUnitsRepository: _MetricUnitsRepository(),
        weatherCacheRepository: _EmptyCacheRepository(),
        whatsNewRepository: _SeenWhatsNewRepository(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    final chip = find.byKey(const ValueKey('suggested-city-Londra'));
    await tester.tap(chip);
    await tester.pump(const Duration(milliseconds: 350));

    final material = tester.widget<Material>(
      find.descendant(of: chip, matching: find.byType(Material)).first,
    );
    final border = material.shape! as StadiumBorder;
    expect(border.side.color, const Color(0xFF7BA6F8));
    expect(border.side.color, isNot(Colors.black));
  });

  for (final (failure, title, cachedUnit) in [
    (
      const WeatherTimeoutException(),
      'Il servizio meteo non ha risposto in tempo.',
      '°C',
    ),
    (
      const WeatherHttpException(503),
      'Il servizio meteo non è disponibile.',
      '°C',
    ),
    (
      const WeatherHttpException(503),
      'Il servizio meteo non è disponibile.',
      '°F',
    ),
  ]) {
    testWidgets(
      'ripiego per ${failure.runtimeType} con cache in $cachedUnit dichiarata metrica',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final snapshot = CachedWeatherSnapshot(
          weather: _weather.copyWith(temperatureUnit: cachedUnit),
          currentFetchedAt: DateTime(2026, 9, 15, 15, 28),
          forecastFetchedAt: DateTime(2026, 9, 15, 14, 55),
          unitSystem: WeatherUnitSystem.metric,
          languageCode: 'it',
        );
        final service = _OfflineWeatherService(failure: failure);
        addTearDown(service.dispose);
        await tester.pumpWidget(
          WeatherApp(
            weatherService: service,
            recentCitiesRepository: _SingleRecentRepository(
              _weather.savedLocation,
            ),
            favoriteCitiesRepository: _EmptyFavoriteRepository(),
            appLanguageRepository: _ItalianLanguageRepository(),
            weatherUnitsRepository: _MetricUnitsRepository(),
            weatherCacheRepository: _LocationOnlySnapshotRepository(snapshot),
            whatsNewRepository: _SeenWhatsNewRepository(),
            now: () => DateTime(2026, 9, 15, 16),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(
          find.byKey(const ValueKey('recent-city-geonames:3169070')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          find.byKey(const ValueKey('offline-weather-banner')),
          cachedUnit == '°C' ? findsOneWidget : findsNothing,
        );
        expect(find.textContaining(title), findsOneWidget);
        expect(find.text('Sei offline'), findsNothing);
        expect(
          find.byKey(const ValueKey('weather-view-selector')),
          cachedUnit == '°C' ? findsOneWidget : findsNothing,
        );
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}

class _DelayedCacheRepository implements WeatherCacheRepository {
  final pending = Completer<CachedWeatherSnapshot?>();
  bool requested = false;

  @override
  Future<CachedWeatherSnapshot?> load() async => null;

  @override
  Future<CachedWeatherSnapshot?> loadForLocation(SavedLocation location) {
    requested = true;
    return pending.future;
  }

  @override
  Future<void> save(CachedWeatherSnapshot snapshot) async {}
}

class _MemoryPreferences implements WeatherCachePreferences {
  final Map<String, String> values = {};

  @override
  Future<String?> getString(String key) async => values[key];

  @override
  Future<void> setString(String key, String value) async => values[key] = value;
}

class _SnapshotRepository implements WeatherCacheRepository {
  _SnapshotRepository(this.snapshot);

  final CachedWeatherSnapshot snapshot;

  @override
  Future<CachedWeatherSnapshot?> load() async => snapshot;

  @override
  Future<CachedWeatherSnapshot?> loadForLocation(
    SavedLocation location,
  ) async => snapshot.weather.savedLocation.stableKey == location.stableKey
      ? snapshot
      : null;

  @override
  Future<void> save(CachedWeatherSnapshot snapshot) async {}
}

class _EmptyCacheRepository implements WeatherCacheRepository {
  @override
  Future<CachedWeatherSnapshot?> load() async => null;

  @override
  Future<CachedWeatherSnapshot?> loadForLocation(
    SavedLocation location,
  ) async => null;

  @override
  Future<void> save(CachedWeatherSnapshot snapshot) async {}
}

class _LocationOnlySnapshotRepository implements WeatherCacheRepository {
  _LocationOnlySnapshotRepository(this.snapshot);

  final CachedWeatherSnapshot snapshot;

  @override
  Future<CachedWeatherSnapshot?> load() async => null;

  @override
  Future<CachedWeatherSnapshot?> loadForLocation(
    SavedLocation location,
  ) async => snapshot.weather.savedLocation.stableKey == location.stableKey
      ? snapshot
      : null;

  @override
  Future<void> save(CachedWeatherSnapshot snapshot) async {}
}

class _OfflineWeatherService extends WeatherService {
  _OfflineWeatherService({this.failure = const WeatherConnectionException()});

  final Object failure;
  int refreshCalls = 0;

  @override
  WeatherViewModel refreshLiveFields(WeatherViewModel weather) => weather;

  @override
  Future<SavedLocation> localizeSavedLocation(SavedLocation location) async =>
      location;

  @override
  Future<WeatherViewModel> getWeather(String city) async =>
      throw const WeatherConnectionException();

  @override
  Future<WeatherViewModel> getCurrentWeatherForSavedLocation(
    SavedLocation location,
    WeatherViewModel previous,
  ) async => throw const WeatherConnectionException();

  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(
    SavedLocation location,
  ) async {
    refreshCalls++;
    throw failure;
  }
}

class _OnlineThenOfflineService extends _OfflineWeatherService {
  bool loaded = false;

  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(
    SavedLocation location,
  ) async {
    if (loaded) throw const WeatherConnectionException();
    loaded = true;
    return _weather;
  }
}

class _SeenWhatsNewRepository implements WhatsNewRepository {
  @override
  Future<String?> loadLastSeenVersion() async => '1.6.0';

  @override
  Future<void> saveLastSeenVersion(String version) async {}
}

class _RecordingWhatsNewRepository implements WhatsNewRepository {
  String? savedVersion;

  @override
  Future<String?> loadLastSeenVersion() async => savedVersion;

  @override
  Future<void> saveLastSeenVersion(String version) async {
    savedVersion = version;
  }
}

class _EmptyRecentRepository implements RecentCitiesRepository {
  @override
  Future<void> clear() async {}

  @override
  Future<List<SavedLocation>> load() async => const [];

  @override
  Future<List<SavedLocation>> remember(SavedLocation city) async => [city];

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> cities) async =>
      cities;
}

class _SingleRecentRepository implements RecentCitiesRepository {
  _SingleRecentRepository(this.location);

  final SavedLocation location;

  @override
  Future<void> clear() async {}

  @override
  Future<List<SavedLocation>> load() async => [location];

  @override
  Future<List<SavedLocation>> remember(SavedLocation city) async => [city];

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> cities) async =>
      cities;
}

class _EmptyFavoriteRepository implements FavoriteCitiesRepository {
  @override
  Future<List<SavedLocation>> load() async => const [];

  @override
  Future<List<SavedLocation>> toggle(SavedLocation city) async => [city];

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> cities) async =>
      cities;
}

class _ItalianLanguageRepository implements AppLanguageRepository {
  @override
  Future<AppLanguageMode> load() async => AppLanguageMode.italian;

  @override
  Future<void> save(AppLanguageMode mode) async {}
}

class _MetricUnitsRepository implements WeatherUnitsRepository {
  @override
  Future<WeatherUnitSystem> load() async => WeatherUnitSystem.metric;

  @override
  Future<void> save(WeatherUnitSystem units) async {}
}

final _weather = WeatherViewModel(
  city: 'Roma',
  country: 'Italia',
  locationLabel: 'Roma, Lazio, Italia',
  savedLocation: const SavedLocation(
    sourceId: 3169070,
    name: 'Roma',
    country: 'Italia',
    admin1: 'Lazio',
    countryCode: 'IT',
    latitude: 41.8919,
    longitude: 12.5113,
    label: 'Roma, Lazio, Italia',
    languageCode: 'it',
  ),
  temperature: 24,
  windSpeed: 9,
  humidity: 52,
  cloudCover: 10,
  description: 'Sereno',
  iconUrl: 'assets/weather_icons/day/113.png',
  theme: WeatherTheme.sunny,
  weatherCode: 0,
  utcOffsetSeconds: 7200,
  isDaylight: true,
  sunRise: '2026-09-15T06:48:00',
  sunSet: '2026-09-15T19:18:00',
  moonRise: '2026-09-15T10:42:00',
  moonSet: '2026-09-15T21:34:00',
  sunRiseLabel: '06:48',
  sunSetLabel: '19:18',
  moonRiseLabel: '10:42',
  moonSetLabel: '21:34',
  localNow: DateTime.utc(2026, 9, 15, 15, 28),
  localDateTime: '15 settembre 2026, 15:28',
  updatedAtLabel: '15 settembre 2026, alle 15:25',
  updatedAt: DateTime(2026, 9, 15, 15, 25),
  timezoneLabel: 'Europe/Rome',
  solarNoon: '2026-09-15T13:02:00',
  moonHigh: '2026-09-15T16:08:00',
  apparentTemperature: 25,
  airQuality: const AirQualitySummary(
    europeanAqi: 31,
    pm25: 7.2,
    updatedAtLabel: '15:00',
  ),
  hourlyForecast: [
    HourlyForecast(
      localDateTime: DateTime(2026, 9, 15, 16),
      timeLabel: '16:00',
      temperature: 25,
      precipitationProbability: 5,
      description: 'Sereno',
      iconUrl: 'assets/weather_icons/day/113.png',
    ),
  ],
  dailyForecast: [
    DailyForecast(
      dayLabel: 'Oggi',
      dateLabel: '15 settembre',
      minimumTemperature: 17,
      maximumTemperature: 27,
      precipitationProbability: 5,
      description: 'Sereno',
      iconUrl: 'assets/weather_icons/day/113.png',
      date: DateTime(2026, 9, 15),
    ),
  ],
);
