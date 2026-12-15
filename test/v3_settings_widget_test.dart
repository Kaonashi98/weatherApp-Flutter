import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/main.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/app_language_store.dart';
import 'package:weather_app_flutter/services/favorite_cities_store.dart';
import 'package:weather_app_flutter/services/recent_cities_store.dart';
import 'package:weather_app_flutter/services/weather_cache_store.dart';
import 'package:weather_app_flutter/services/weather_service.dart';
import 'package:weather_app_flutter/services/weather_units_store.dart';

import 'italian_phone.dart';

void main() {
  useItalianPhone();
  testWidgets('impostazioni con font grandi rispettano la barra di stato', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = const FakeViewPadding(top: 44, bottom: 24);
    tester.view.padding = const FakeViewPadding(top: 44, bottom: 24);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _EmptyRecentCitiesRepository(),
        favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
      ),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Impostazioni'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      tester.getTopLeft(find.byType(BottomSheet)).dy,
      greaterThanOrEqualTo(44),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  for (final language in [false, true]) {
    testWidgets(
      'se il salvataggio ${language ? "lingua" : "unità"} fallisce avvisa e mantiene la scelta corrente',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final service = _FailingUnitChangeWeatherService();
        addTearDown(service.dispose);
        await tester.pumpWidget(
          WeatherApp(
            weatherService: service,
            recentCitiesRepository: _EmptyRecentCitiesRepository(),
            favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
            appLanguageRepository: _FailingLanguageRepository(),
            weatherUnitsRepository: _FailingUnitsRepository(),
          ),
        );
        await tester.pump();
        await tester.tap(find.byTooltip('Impostazioni'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.ensureVisible(
          find.text(language ? 'English' : 'Imperiali'),
        );
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.text(language ? 'English' : 'Imperiali'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(SnackBar), findsOneWidget);
        if (language) {
          expect(find.textContaining('Unable to save'), findsOneWidget);
          expect(find.byTooltip('Settings'), findsOneWidget);
        } else {
          expect(find.textContaining('Impossibile salvare'), findsOneWidget);
          expect(service.unitSystem, WeatherUnitSystem.imperial);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  for (final newSearchFinishesFirst in [false, true]) {
    testWidgets(
      'nuova città durante cambio unità resta coerente (prima nuova: $newSearchFinishesFirst)',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final units = _MemoryWeatherUnitsRepository();
        final service = _InterleavedUnitsService();
        addTearDown(service.dispose);
        await tester.pumpWidget(
          WeatherApp(
            weatherService: service,
            weatherUnitsRepository: units,
            recentCitiesRepository: _EmptyRecentCitiesRepository(),
            favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
          ),
        );
        await tester.enterText(find.byType(TextField), 'Roma');
        await tester.tap(find.text('Cerca'));
        await tester.pump();
        await tester.tap(find.byTooltip('Impostazioni'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.ensureVisible(find.text('Imperiali'));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.text('Imperiali'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(service.fullCalls, 1);
        await tester.enterText(find.byType(TextField), 'Milano');
        await tester.tap(find.text('Cerca'));
        await tester.pump();
        if (newSearchFinishesFirst) {
          service.newSearch.complete();
          await tester.pump();
        }
        service.pending.complete(_imperialWeather);
        await tester.pump();
        if (!newSearchFinishesFirst) service.newSearch.complete();
        await tester.pump(const Duration(milliseconds: 300));
        expect(service.unitSystem, WeatherUnitSystem.imperial);
        expect(units.saved, WeatherUnitSystem.imperial);
        expect(find.text('79°F', findRichText: true), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('cambiare unità attende anche la ricerca iniziale in corso', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final units = _MemoryWeatherUnitsRepository();
    final service = _PendingInitialWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        weatherService: service,
        weatherUnitsRepository: units,
        recentCitiesRepository: _EmptyRecentCitiesRepository(),
        favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.tap(find.text('Cerca'));
    await tester.pump();
    await tester.tap(find.byTooltip('Impostazioni'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('Imperiali'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Imperiali'));
    await tester.pump(const Duration(milliseconds: 300));
    final unitsDuringSearch = service.unitSystem;
    service.initial.complete(_metricWeather);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(unitsDuringSearch, WeatherUnitSystem.metric);
    expect(units.saved, WeatherUnitSystem.imperial);
    expect(find.text('79°F', findRichText: true), findsOneWidget);
    expect(find.text('26°C', findRichText: true), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'un cambio della lingua di sistema elimina i dati nella vecchia lingua',
    (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('it', 'IT')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      final language = _DelayedLanguageRepository()
        ..loaded.complete(AppLanguageMode.system);
      final service = _FailingUnitChangeWeatherService();
      addTearDown(service.dispose);
      await tester.pumpWidget(
        WeatherApp(
          initialLanguageMode: AppLanguageMode.system,
          appLanguageRepository: language,
          weatherService: service,
          weatherUnitsRepository: _MemoryWeatherUnitsRepository(),
          recentCitiesRepository: _EmptyRecentCitiesRepository(),
          favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
        ),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Roma');
      await tester.tap(find.text('Cerca'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Sereno'), findsWidgets);
      tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Sereno'), findsNothing);
      expect(find.text('Search'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'cambiare unità attende il refresh precedente e richiede nuovi valori',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final units = _MemoryWeatherUnitsRepository();
      final service = _QueuedUnitChangeWeatherService();
      await tester.pumpWidget(
        WeatherApp(
          weatherService: service,
          weatherUnitsRepository: units,
          recentCitiesRepository: _EmptyRecentCitiesRepository(),
          favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
          currentWeatherRefreshTtl: const Duration(hours: 1),
          weatherRefreshTtl: const Duration(seconds: 5),
        ),
      );
      await tester.enterText(find.byType(TextField), 'Roma');
      await tester.tap(find.text('Cerca'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(service.fullRefreshes, 1);
      await tester.tap(find.byTooltip('Impostazioni'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.ensureVisible(find.text('Imperiali'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Imperiali'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(service.unitSystem, WeatherUnitSystem.metric);
      service.pending.complete(_metricWeather);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(service.fullRefreshes, 2);
      expect(service.unitSystem, WeatherUnitSystem.imperial);
      expect(units.saved, WeatherUnitSystem.imperial);
      expect(find.text('79°F', findRichText: true), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final selection in [AppLanguageMode.english, AppLanguageMode.italian]) {
    testWidgets(
      'la scelta $selection prevale sulla lingua caricata in ritardo',
      (tester) async {
        final language = _DelayedLanguageRepository();
        await tester.pumpWidget(
          WeatherApp(
            appLanguageRepository: language,
            recentCitiesRepository: _EmptyRecentCitiesRepository(),
            favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
            weatherUnitsRepository: _MemoryWeatherUnitsRepository(),
          ),
        );
        await tester.pump();
        await tester.tap(find.byTooltip('Impostazioni'));
        await tester.pumpAndSettle();
        if (selection == AppLanguageMode.italian) {
          await tester.tap(find.text('English'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Settings'));
          await tester.pumpAndSettle();
        }
        await tester.tap(
          find.text(
            selection == AppLanguageMode.english ? 'English' : 'Italiano',
          ),
        );
        await tester.pumpAndSettle();
        language.loaded.complete(
          selection == AppLanguageMode.english
              ? AppLanguageMode.italian
              : AppLanguageMode.english,
        );
        await tester.pumpAndSettle();
        expect(
          find.byTooltip(
            selection == AppLanguageMode.english ? 'Settings' : 'Impostazioni',
          ),
          findsOneWidget,
        );
        expect(language.saved, selection);
      },
    );
  }

  testWidgets('l ultima scelta delle unità prevale sul caricamento iniziale', (
    tester,
  ) async {
    final units = _DelayedUnitsRepository();
    final service = _FailingUnitChangeWeatherService();
    await tester.pumpWidget(
      WeatherApp(
        weatherService: service,
        weatherUnitsRepository: units,
        recentCitiesRepository: _EmptyRecentCitiesRepository(),
        favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
      ),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Impostazioni'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Imperiali'));
    await tester.tap(find.text('Imperiali'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Impostazioni'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Metriche'));
    await tester.tap(find.text('Metriche'));
    await tester.pumpAndSettle();
    units.loaded.complete(WeatherUnitSystem.imperial);
    await tester.pumpAndSettle();
    expect(service.unitSystem, WeatherUnitSystem.metric);
    expect(units.saved, WeatherUnitSystem.metric);
  });

  testWidgets('sceglie e salva le unità imperiali dalle impostazioni', (
    tester,
  ) async {
    final units = _MemoryWeatherUnitsRepository();
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _EmptyRecentCitiesRepository(),
        favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
        weatherUnitsRepository: units,
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Impostazioni'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Unità di misura'), findsOneWidget);
    expect(find.text('°C · km/h · mm'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Imperiali'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Imperiali'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(units.saved, WeatherUnitSystem.imperial);
    expect(find.text('Unità di misura'), findsNothing);
  });

  testWidgets('mantiene le unità precedenti se il nuovo meteo non arriva', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final units = _MemoryWeatherUnitsRepository();
    final service = _FailingUnitChangeWeatherService();
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _EmptyRecentCitiesRepository(),
        favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
        weatherUnitsRepository: units,
        weatherService: service,
        currentWeatherRefreshTtl: const Duration(hours: 1),
        weatherRefreshTtl: const Duration(hours: 2),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.tap(find.text('Cerca'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('26°C', findRichText: true), findsOneWidget);

    await tester.tap(find.byTooltip('Impostazioni'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('Imperiali'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Imperiali'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(units.saved, isNull);
    expect(service.unitSystem, WeatherUnitSystem.metric);
    expect(find.text('26°C', findRichText: true), findsOneWidget);
    expect(
      find.text(
        'Impossibile aggiornare il meteo. I dati precedenti restano disponibili.',
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('AQI tardivo conserva le unità del meteo salvato', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _PendingAirQualityUnitChangeService();
    final cache = _RecordingWeatherCache();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        weatherService: service,
        weatherCacheRepository: cache,
        weatherUnitsRepository: _MemoryWeatherUnitsRepository(),
        recentCitiesRepository: _EmptyRecentCitiesRepository(),
        favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.tap(find.text('Cerca'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byTooltip('Impostazioni'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('Imperiali'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Imperiali'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(service.fullRefreshes, 1);

    service.air.complete(
      const AirQualityResult(
        AirQualityStatus.available,
        AirQualitySummary(europeanAqi: 28),
      ),
    );
    await tester.pump();
    final duringChange = cache.snapshot!;

    service.pending.completeError(const WeatherConnectionException());
    await tester.pump();
    expect(duringChange.weather.airQuality?.europeanAqi, 28);
    expect(duringChange.weather.temperatureUnit, '°C');
    expect(duringChange.unitSystem, WeatherUnitSystem.metric);
    expect(service.unitSystem, WeatherUnitSystem.metric);
    expect(find.text('26°C', findRichText: true), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _RecordingWeatherCache implements WeatherCacheRepository {
  CachedWeatherSnapshot? snapshot;

  @override
  Future<CachedWeatherSnapshot?> load() async => snapshot;

  @override
  Future<CachedWeatherSnapshot?> loadForLocation(
    SavedLocation location,
  ) async => snapshot;

  @override
  Future<void> save(CachedWeatherSnapshot snapshot) async {
    this.snapshot = snapshot;
  }
}

class _MemoryWeatherUnitsRepository implements WeatherUnitsRepository {
  WeatherUnitSystem? saved;

  @override
  Future<WeatherUnitSystem> load() async => WeatherUnitSystem.metric;

  @override
  Future<void> save(WeatherUnitSystem units) async {
    saved = units;
  }
}

class _FailingUnitsRepository extends _MemoryWeatherUnitsRepository {
  @override
  Future<void> save(WeatherUnitSystem units) async =>
      throw StateError('Storage unavailable');
}

class _FailingLanguageRepository implements AppLanguageRepository {
  @override
  Future<AppLanguageMode> load() async => AppLanguageMode.italian;
  @override
  Future<void> save(AppLanguageMode mode) async =>
      throw StateError('Storage unavailable');
}

class _DelayedLanguageRepository implements AppLanguageRepository {
  final loaded = Completer<AppLanguageMode>();
  AppLanguageMode? saved;
  @override
  Future<AppLanguageMode> load() => loaded.future;
  @override
  Future<void> save(AppLanguageMode mode) async {
    saved = mode;
  }
}

class _DelayedUnitsRepository implements WeatherUnitsRepository {
  final loaded = Completer<WeatherUnitSystem>();
  WeatherUnitSystem? saved;
  @override
  Future<WeatherUnitSystem> load() => loaded.future;
  @override
  Future<void> save(WeatherUnitSystem units) async {
    saved = units;
  }
}

class _EmptyRecentCitiesRepository implements RecentCitiesRepository {
  @override
  Future<void> clear() async {}

  @override
  Future<List<SavedLocation>> load() async => [];

  @override
  Future<List<SavedLocation>> remember(SavedLocation city) async => [city];

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> cities) async =>
      cities;
}

class _EmptyFavoriteCitiesRepository implements FavoriteCitiesRepository {
  @override
  Future<List<SavedLocation>> load() async => [];

  @override
  Future<List<SavedLocation>> toggle(SavedLocation city) async => [city];

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> cities) async =>
      cities;
}

class _FailingUnitChangeWeatherService extends WeatherService {
  WeatherUnitSystem unitSystem = WeatherUnitSystem.metric;

  @override
  void setUnitSystem(WeatherUnitSystem unitSystem) {
    this.unitSystem = unitSystem;
    super.setUnitSystem(unitSystem);
  }

  @override
  Future<WeatherViewModel> getWeather(String city) async => _metricWeather;

  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(
    SavedLocation location,
  ) async {
    throw const WeatherConnectionException();
  }

  @override
  WeatherViewModel refreshLiveFields(WeatherViewModel weather) => weather;
}

class _QueuedUnitChangeWeatherService extends _FailingUnitChangeWeatherService {
  final pending = Completer<WeatherViewModel>();
  int fullRefreshes = 0;
  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(
    SavedLocation location,
  ) async {
    fullRefreshes++;
    if (fullRefreshes == 1) return pending.future;
    return _metricWeather.copyWith(
      temperature: 79,
      temperatureUnit: '°F',
      windSpeedUnit: 'mph',
      precipitationUnit: 'in',
      snowfallUnit: 'in',
      visibilityUnit: 'm',
    );
  }
}

class _PendingAirQualityUnitChangeService
    extends _QueuedUnitChangeWeatherService {
  final air = Completer<AirQualityResult>();

  @override
  Future<AirQualityResult> getAirQualityForSavedLocation(
    SavedLocation location,
  ) => air.future;
}

class _PendingInitialWeatherService extends _QueuedUnitChangeWeatherService {
  final initial = Completer<WeatherViewModel>();
  _PendingInitialWeatherService() {
    fullRefreshes = 1;
  }
  @override
  Future<WeatherViewModel> getWeather(String city) => initial.future;
}

class _InterleavedUnitsService extends _FailingUnitChangeWeatherService {
  final pending = Completer<WeatherViewModel>();
  final newSearch = Completer<void>();
  int fullCalls = 0;
  @override
  Future<List<CitySuggestion>> searchCities(String query) async => [];
  @override
  Future<WeatherViewModel> getWeather(String city) async {
    if (city == 'Roma') return _metricWeather;
    final requested = unitSystem;
    await newSearch.future;
    if (requested != unitSystem) throw const WeatherInvalidResponseException();
    return _imperialWeather;
  }

  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(SavedLocation location) {
    fullCalls++;
    return pending.future;
  }
}

final _imperialWeather = _metricWeather.copyWith(
  temperature: 79,
  temperatureUnit: '°F',
  windSpeedUnit: 'mph',
  precipitationUnit: 'in',
  snowfallUnit: 'in',
  visibilityUnit: 'm',
);

final _metricWeather = WeatherViewModel(
  city: 'Roma',
  country: 'Italia',
  locationLabel: 'Roma, Lazio, Italia',
  savedLocation: const SavedLocation(
    name: 'Roma',
    country: 'Italia',
    admin1: 'Lazio',
    countryCode: 'IT',
    latitude: 41.9,
    longitude: 12.5,
    label: 'Roma, Lazio, Italia',
    timezoneId: 'Europe/Rome',
  ),
  temperature: 26,
  windSpeed: 8,
  humidity: 50,
  cloudCover: 10,
  description: 'Sereno',
  iconUrl: 'assets/weather_icons/day/113.png',
  theme: WeatherTheme.sunny,
  weatherCode: 0,
  utcOffsetSeconds: 7200,
  isDaylight: true,
  sunRise: null,
  sunSet: null,
  moonRise: null,
  moonSet: null,
  sunRiseLabel: '06:00',
  sunSetLabel: '20:00',
  moonRiseLabel: 'Non disponibile',
  moonSetLabel: 'Non disponibile',
  localNow: DateTime(2026, 8, 30, 12),
  localDateTime: '30 agosto 2026, 12:00',
  updatedAtLabel: '30 agosto 2026, alle 12:00',
);
