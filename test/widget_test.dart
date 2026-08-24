import 'dart:async';
import 'dart:ui' show Offset, Size;

import 'package:flutter/material.dart'
    show
        Color,
        EditableText,
        EditableTextState,
        Locale,
        Text,
        TextButton,
        TextField,
        ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/main.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/app_language_store.dart';
import 'package:weather_app_flutter/services/recent_cities_store.dart';
import 'package:weather_app_flutter/services/weather_service.dart';

void main() {
  testWidgets('segue la lingua inglese del telefono con fallback globale', (
    tester,
  ) async {
    tester.binding.platformDispatcher.localeTestValue = const Locale(
      'zh',
      'CN',
    );
    addTearDown(tester.binding.platformDispatcher.clearLocaleTestValue);
    await tester.pumpWidget(
      WeatherApp(
        initialLanguageMode: AppLanguageMode.system,
        appLanguageRepository: _MemoryAppLanguageRepository(
          AppLanguageMode.system,
        ),
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
      ),
    );
    await tester.pump();

    expect(find.text('Check the current weather in your city'), findsOneWidget);
    expect(find.text('Search'), findsWidgets);
  });

  testWidgets('cambia lingua dalle impostazioni e salva la scelta', (
    tester,
  ) async {
    final languageRepository = _MemoryAppLanguageRepository(
      AppLanguageMode.italian,
    );
    await tester.pumpWidget(
      WeatherApp(
        initialLanguageMode: AppLanguageMode.italian,
        appLanguageRepository: languageRepository,
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('settings-button')));
    await tester.pumpAndSettle();
    expect(find.text('Impostazioni'), findsOneWidget);
    expect(find.text('Sistema'), findsOneWidget);
    expect(find.text('Italiano'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(find.text('Check the current weather in your city'), findsOneWidget);
    expect(languageRepository.mode, AppLanguageMode.english);
  });

  testWidgets('le impostazioni scorrono su schermo piccolo con testo grande', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      WeatherApp(recentCitiesRepository: _MemoryRecentCitiesRepository()),
    );
    await tester.tap(find.byKey(const ValueKey('settings-button')));
    await tester.pumpAndSettle();

    expect(find.text('Impostazioni'), findsOneWidget);
    await tester.ensureVisible(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('English').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('traduce le città recenti quando cambia la lingua', (
    tester,
  ) async {
    final recent = _MemoryRecentCitiesRepository(['Milano, Lombardia, Italia']);
    final service = _LocalizedSavedLocationsWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        initialLanguageMode: AppLanguageMode.italian,
        appLanguageRepository: _MemoryAppLanguageRepository(
          AppLanguageMode.italian,
        ),
        recentCitiesRepository: recent,
        weatherService: service,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Milano, Lombardia, Italia'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('settings-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(find.text('Milano, Lombardia, Italia'), findsNothing);
    expect(find.text('Milan, Lombardy, Italy'), findsOneWidget);
    expect(recent.cities.single.languageCode, 'en');
    expect(recent.cities.single.sourceId, 1);
  });

  testWidgets('ignora una localizzazione lenta della lingua precedente', (
    tester,
  ) async {
    final recent = _MemoryRecentCitiesRepository(['Milano, Lombardia, Italia']);
    final service = _RacingLocalizedWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        initialLanguageMode: AppLanguageMode.italian,
        appLanguageRepository: _MemoryAppLanguageRepository(
          AppLanguageMode.italian,
        ),
        recentCitiesRepository: recent,
        weatherService: service,
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('settings-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Milan, Lombardy, Italy'), findsOneWidget);

    service.completeItalian();
    await tester.pumpAndSettle();

    expect(find.text('Milan, Lombardy, Italy'), findsOneWidget);
    expect(find.text('Milano, Lombardia, Italia'), findsNothing);
  });

  testWidgets('mostra la schermata meteo iniziale', (tester) async {
    await tester.pumpWidget(
      WeatherApp(recentCitiesRepository: _MemoryRecentCitiesRepository()),
    );

    expect(
      find.text('Controlla il meteo attuale della tua citt\u00e0'),
      findsOneWidget,
    );
    expect(find.text('Cerca'), findsOneWidget);
  });

  testWidgets('mantiene la ricerca entro il pannello su Pixel', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      WeatherApp(recentCitiesRepository: _MemoryRecentCitiesRepository()),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('mostra i suggerimenti senza overflow con la tastiera aperta', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        weatherService: _SuggestionWeatherService(),
      ),
    );

    final cityInput = find.byType(TextField);
    await tester.tap(cityInput);
    await tester.pump();
    expect(tester.widget<TextField>(cityInput).focusNode?.hasFocus, isTrue);
    final editableStateBeforeKeyboard = tester.state<EditableTextState>(
      find.byType(EditableText),
    );

    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    tester.view.padding = const FakeViewPadding(top: 24);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.widget<TextField>(cityInput).focusNode?.hasFocus, isTrue);
    expect(
      identical(
        editableStateBeforeKeyboard,
        tester.state<EditableTextState>(find.byType(EditableText)),
      ),
      isTrue,
    );

    await tester.enterText(cityInput, 'Bisceglie');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    expect(
      find.text('Controlla il meteo attuale della tua citt\u00e0'),
      findsNothing,
    );
    expect(find.text('Bisceglie'), findsNWidgets(2));
    expect(find.text('Puglia, Italia'), findsWidgets);
    final suggestionName = find.text('Trani');
    final suggestionMeta = find.text('Puglia, Italia').last;
    expect(
      tester.getSize(suggestionMeta).width,
      greaterThan(tester.getSize(suggestionName).width),
    );
    expect(find.text('Trani'), findsOneWidget);
    expect(find.text('Barletta'), findsOneWidget);
    expect(find.text('Andria'), findsOneWidget);
    expect(find.text('Bari'), findsOneWidget);
    expect(find.byKey(const ValueKey('suggestions-list')), findsOneWidget);
    await tester.drag(
      find.byKey(const ValueKey('suggestions-list')),
      const Offset(0, -120),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('suggestions')), findsOneWidget);
    expect(tester.widget<TextField>(cityInput).focusNode?.hasFocus, isTrue);
    final keyboardTop =
        tester.view.physicalSize.height / tester.view.devicePixelRatio -
        tester.view.viewInsets.bottom;
    final suggestionsRect = tester.getRect(
      find.byKey(const ValueKey('suggestions')),
    );
    expect(suggestionsRect.bottom, lessThanOrEqualTo(keyboardTop));
    expect(suggestionsRect.height, greaterThan(100));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'il caricamento non va in overflow mentre la tastiera si chiude',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewInsets);

      await tester.pumpWidget(
        WeatherApp(
          recentCitiesRepository: _MemoryRecentCitiesRepository(),
          weatherService: _DelayedSuggestionWeatherService(),
        ),
      );

      await tester.enterText(find.byType(TextField), 'Bisceglie');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.tap(find.text('Bisceglie').last);
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const ValueKey('loading')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('compact-loading-weather')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('modificare la città annulla anche lo stato di caricamento', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _DelayedSearchWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        weatherService: service,
      ),
    );

    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Cerca'));
    await tester.pump();
    expect(find.byKey(const ValueKey('loading')), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Milano');
    await tester.pump();

    expect(find.byKey(const ValueKey('loading')), findsNothing);
  });

  testWidgets('permette di cancellare il testo e chiudere la tastiera', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      WeatherApp(recentCitiesRepository: _MemoryRecentCitiesRepository()),
    );

    final cityInput = find.byType(TextField);
    await tester.tap(cityInput);
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pump();

    expect(find.text('Chiudi'), findsOneWidget);
    final closeKeyboardButton = tester.widget<TextButton>(
      find.ancestor(of: find.text('Chiudi'), matching: find.byType(TextButton)),
    );
    expect(
      closeKeyboardButton.style?.foregroundColor?.resolve({}),
      const Color(0xFFB42318),
    );
    await tester.enterText(cityInput, 'Bisceglie');
    await tester.pump();
    expect(find.byTooltip('Cancella testo'), findsOneWidget);

    await tester.tap(find.byTooltip('Cancella testo'));
    await tester.pump();
    expect(tester.widget<TextField>(cityInput).controller?.text, isEmpty);
    expect(tester.widget<TextField>(cityInput).focusNode?.hasFocus, isTrue);

    await tester.enterText(cityInput, 'Roma');
    await tester.tapAt(const Offset(8, 8));
    await tester.pump();
    expect(tester.widget<TextField>(cityInput).focusNode?.hasFocus, isFalse);
    expect(tester.widget<TextField>(cityInput).controller?.text, 'Roma');

    await tester.tap(cityInput);
    await tester.pump();
    expect(tester.widget<TextField>(cityInput).focusNode?.hasFocus, isTrue);

    await tester.enterText(cityInput, 'Milano');
    await tester.pump();
    await tester.tap(find.text('Chiudi'));
    await tester.pump();

    expect(tester.widget<TextField>(cityInput).focusNode?.hasFocus, isFalse);
    expect(tester.widget<TextField>(cityInput).controller?.text, 'Milano');

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pump();
    expect(
      find.text('Controlla il meteo attuale della tua citt\u00e0'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('il tocco che apre il campo non chiude subito la tastiera', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      WeatherApp(recentCitiesRepository: _MemoryRecentCitiesRepository()),
    );

    final cityInput = find.byType(TextField);
    await tester.tap(cityInput);
    await tester.pump();
    await tester.tapAt(const Offset(8, 8));
    await tester.pump();

    expect(
      tester.widget<TextField>(cityInput).focusNode?.hasFocus,
      isTrue,
      reason:
          'un tocco fuori dal campo, prima che la tastiera sia visibile, '
          'non deve togliere il focus',
    );
  });

  testWidgets('valida una ricerca vuota o troppo corta', (tester) async {
    await tester.pumpWidget(
      WeatherApp(recentCitiesRepository: _MemoryRecentCitiesRepository()),
    );

    await tester.tap(find.text('Cerca'));
    await tester.pump();

    expect(find.text('Inserisci il nome di una citt\u00e0.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Rom');
    await tester.tap(find.text('Cerca'));
    await tester.pump();

    expect(
      find.text(
        'Scrivi almeno 4 lettere, cos\u00ec evitiamo risultati casuali.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('rende accessibili privacy, fonti e licenze', (tester) async {
    await tester.pumpWidget(
      WeatherApp(recentCitiesRepository: _MemoryRecentCitiesRepository()),
    );

    await tester.ensureVisible(find.text('Privacy e fonti'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.text('Privacy e fonti')).style?.fontSize,
      12,
    );
    await tester.tap(find.text('Privacy e fonti'));
    await tester.pumpAndSettle();

    expect(find.text('Privacy, fonti e licenze'), findsOneWidget);
    expect(find.text('Dati trattati'), findsOneWidget);
    expect(find.text('Fonti e licenze'), findsOneWidget);
    expect(find.text('Informativa privacy'), findsOneWidget);
    expect(find.text('Open-Meteo'), findsOneWidget);
  });

  testWidgets('mostra e cancella le città recenti salvate sul dispositivo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _MemoryRecentCitiesRepository([
      "Mila, Al Quraishiyah, governatorato di al-Bayda', Yemen",
      "Bogo, regione dell'Estremo Nord, Camerun",
      'Bisceglie, Puglia, Italia',
      'Bisceglie, Campania, Italia',
    ]);

    await tester.pumpWidget(WeatherApp(recentCitiesRepository: repository));
    await tester.pumpAndSettle();

    expect(find.text('RECENTI', skipOffstage: false), findsOneWidget);
    expect(find.byKey(const ValueKey('recent-cities-strip')), findsOneWidget);
    expect(find.text('CITTÀ SUGGERITE', skipOffstage: false), findsOneWidget);
    expect(find.text('Roma', skipOffstage: false), findsOneWidget);
    expect(tester.getBottomLeft(find.text('Roma')).dy, lessThan(915));
    final suggestedCitiesScroll = find.byKey(
      const ValueKey('suggested-cities-scroll'),
    );
    expect(tester.getSize(suggestedCitiesScroll).height, greaterThan(250));
    await tester.drag(suggestedCitiesScroll, const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.text('Singapore', skipOffstage: false), findsOneWidget);
    expect(tester.getBottomLeft(find.text('Singapore')).dy, lessThan(915));
    expect(tester.takeException(), isNull);

    final clearButton = find.text('Cancella', skipOffstage: false);
    await tester.ensureVisible(clearButton);
    final clearRecentCitiesButton = tester.widget<TextButton>(
      find.ancestor(of: clearButton, matching: find.byType(TextButton)),
    );
    expect(
      clearRecentCitiesButton.style?.foregroundColor?.resolve({}),
      const Color(0xFFB42318),
    );
    await tester.tap(clearButton);
    await tester.pumpAndSettle();

    expect(find.text('RECENTI', skipOffstage: false), findsNothing);
    expect(repository.cities, isEmpty);
  });
}

class _MemoryRecentCitiesRepository implements RecentCitiesRepository {
  _MemoryRecentCitiesRepository([List<String>? initial])
    : cities = (initial ?? [])
          .asMap()
          .entries
          .map((entry) => _saved(entry.value, entry.key))
          .toList();

  List<SavedLocation> cities;

  @override
  Future<void> clear() async => cities = [];

  @override
  Future<List<SavedLocation>> load() async => List.of(cities);

  @override
  Future<List<SavedLocation>> remember(SavedLocation city) async {
    cities = [
      city,
      ...cities.where((value) => value.stableKey != city.stableKey),
    ];
    return List.of(cities);
  }

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> values) async {
    cities = List.of(values);
    return List.of(cities);
  }

  static SavedLocation _saved(String label, int index) {
    final legacy = SavedLocation.legacy(label);
    return SavedLocation(
      sourceId: index + 1,
      name: legacy.name,
      country: legacy.country,
      admin1: legacy.admin1,
      latitude: 0,
      longitude: 0,
      label: label,
      languageCode: 'it',
    );
  }
}

class _MemoryAppLanguageRepository implements AppLanguageRepository {
  _MemoryAppLanguageRepository(this.mode);

  AppLanguageMode mode;

  @override
  Future<AppLanguageMode> load() async => mode;

  @override
  Future<void> save(AppLanguageMode mode) async => this.mode = mode;
}

class _SuggestionWeatherService extends WeatherService {
  @override
  Future<List<CitySuggestion>> searchCities(String query) async => const [
    CitySuggestion(
      id: '41.24,16.5',
      name: 'Bisceglie',
      country: 'Italia',
      admin1: 'Puglia',
      admin2: 'Barletta - Andria - Trani',
      countryCode: 'IT',
      latitude: 41.24,
      longitude: 16.5,
      label: 'Bisceglie, Puglia, Italia',
    ),
    CitySuggestion(
      id: '41.32,16.42',
      name: 'Trani',
      country: 'Italia',
      admin1: 'Puglia',
      admin2: 'Barletta - Andria - Trani',
      countryCode: 'IT',
      latitude: 41.32,
      longitude: 16.42,
      label: 'Trani, Puglia, Italia',
    ),
    CitySuggestion(
      id: '41.32,16.28',
      name: 'Barletta',
      country: 'Italia',
      admin1: 'Puglia',
      admin2: 'Barletta - Andria - Trani',
      countryCode: 'IT',
      latitude: 41.32,
      longitude: 16.28,
      label: 'Barletta, Puglia, Italia',
    ),
    CitySuggestion(
      id: '41.23,16.29',
      name: 'Andria',
      country: 'Italia',
      admin1: 'Puglia',
      admin2: 'Barletta - Andria - Trani',
      countryCode: 'IT',
      latitude: 41.23,
      longitude: 16.29,
      label: 'Andria, Puglia, Italia',
    ),
    CitySuggestion(
      id: '41.12,16.87',
      name: 'Bari',
      country: 'Italia',
      admin1: 'Puglia',
      admin2: 'Bari',
      countryCode: 'IT',
      latitude: 41.12,
      longitude: 16.87,
      label: 'Bari, BA, Puglia, Italia',
    ),
  ];
}

class _LocalizedSavedLocationsWeatherService extends WeatherService {
  String languageCode = 'it';

  @override
  void setLanguageCode(String languageCode) {
    this.languageCode = languageCode;
  }

  @override
  Future<SavedLocation> localizeSavedLocation(SavedLocation location) async {
    final english = languageCode == 'en';
    return SavedLocation(
      sourceId: location.sourceId,
      name: english ? 'Milan' : 'Milano',
      country: english ? 'Italy' : 'Italia',
      admin1: english ? 'Lombardy' : 'Lombardia',
      countryCode: 'IT',
      latitude: 45.4642,
      longitude: 9.19,
      label: english ? 'Milan, Lombardy, Italy' : 'Milano, Lombardia, Italia',
      languageCode: languageCode,
    );
  }
}

class _RacingLocalizedWeatherService
    extends _LocalizedSavedLocationsWeatherService {
  final Completer<SavedLocation> _italian = Completer<SavedLocation>();

  @override
  Future<SavedLocation> localizeSavedLocation(SavedLocation location) {
    if (languageCode == 'it') return _italian.future;
    return super.localizeSavedLocation(location);
  }

  void completeItalian() {
    if (_italian.isCompleted) return;
    _italian.complete(
      const SavedLocation(
        sourceId: 1,
        name: 'Milano',
        country: 'Italia',
        admin1: 'Lombardia',
        countryCode: 'IT',
        latitude: 45.4642,
        longitude: 9.19,
        label: 'Milano, Lombardia, Italia',
        languageCode: 'it',
      ),
    );
  }
}

class _DelayedSuggestionWeatherService extends _SuggestionWeatherService {
  final Completer<WeatherViewModel> _weather = Completer<WeatherViewModel>();

  @override
  Future<WeatherViewModel> getWeatherForSuggestion(CitySuggestion suggestion) =>
      _weather.future;
}

class _DelayedSearchWeatherService extends WeatherService {
  final Completer<WeatherViewModel> _weather = Completer<WeatherViewModel>();

  @override
  Future<List<CitySuggestion>> searchCities(String query) async => const [];

  @override
  Future<WeatherViewModel> getWeather(String city) => _weather.future;
}
