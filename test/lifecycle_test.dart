import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/main.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/recent_cities_store.dart';
import 'package:weather_app_flutter/services/weather_service.dart';

void main() {
  testWidgets('l\'orologio si ferma in background e riprende al ritorno', (
    tester,
  ) async {
    final service = _CountingWeatherService();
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
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Roma, Lazio, Italia'), findsWidgets);

    await tester.pump(const Duration(seconds: 3));
    final ticksWhileVisible = service.refreshCount;
    expect(ticksWhileVisible, greaterThan(0));

    // Sequenza reale con cui Android manda l'app in background.
    await _changeLifecycle(tester, const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    await tester.pump(const Duration(seconds: 5));
    expect(
      service.refreshCount,
      ticksWhileVisible,
      reason: 'l\'orologio ha continuato a girare con l\'app in background',
    );

    // Sequenza reale del ritorno in primo piano.
    await _changeLifecycle(tester, const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await tester.pump(const Duration(seconds: 2));
    expect(
      service.refreshCount,
      greaterThan(ticksWhileVisible),
      reason: 'l\'orologio non è ripartito al ritorno in primo piano',
    );

    // Evita che il timer resti attivo oltre la fine del test.
    await _changeLifecycle(tester, const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
  });

  testWidgets(
    'sul telefono il ritorno di sistema riporta alla ricerca invece di uscire',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final service = _CountingWeatherService();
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
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Cambia città'), findsOneWidget);

      await _simulateSystemBack();
      await tester.pumpAndSettle();

      expect(
        find.text('Cambia città'),
        findsNothing,
        reason: 'il pannello meteo è rimasto aperto',
      );
      expect(find.text('CITTÀ SUGGERITE'), findsOneWidget);
    },
  );

  testWidgets('non chiude il servizio meteo ricevuto dall\'esterno', (
    tester,
  ) async {
    final service = _CountingWeatherService();
    addTearDown(service.dispose);

    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        weatherService: service,
      ),
    );
    await tester.pumpWidget(const SizedBox());

    expect(service.disposed, isFalse);
  });

  testWidgets('mantiene i dati e segnala un refresh automatico fallito', (
    tester,
  ) async {
    final service = _FailingRefreshWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        weatherService: service,
        weatherRefreshTtl: const Duration(seconds: 1),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Cerca'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Roma, Lazio, Italia'), findsWidgets);

    await tester.pump(const Duration(seconds: 2));

    expect(service.savedLocationRefreshCount, 1);
    expect(find.text('Roma, Lazio, Italia'), findsWidgets);
    expect(find.byKey(const ValueKey('stale-weather-notice')), findsOneWidget);
  });

  testWidgets('al rientro pianifica soltanto il TTL residuo', (tester) async {
    var now = DateTime(2026, 8, 24, 10);
    final service = _SuccessfulRefreshWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        weatherService: service,
        now: () => now,
        weatherRefreshTtl: const Duration(seconds: 10),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Cerca'));
    await tester.pump(const Duration(milliseconds: 400));
    await _changeLifecycle(tester, const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    now = now.add(const Duration(seconds: 9));
    await _changeLifecycle(tester, const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);

    await tester.pump(const Duration(seconds: 2));

    expect(service.savedLocationRefreshCount, 1);
  });
}

/// Invia lo stesso messaggio di piattaforma che il motore Flutter riceve dal
/// gesto di ritorno di Android.
Future<void> _simulateSystemBack() {
  return TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        'flutter/navigation',
        const JSONMessageCodec().encodeMessage(<String, dynamic>{
          'method': 'popRoute',
        }),
        (ByteData? _) {},
      );
}

Future<void> _changeLifecycle(
  WidgetTester tester,
  List<AppLifecycleState> states,
) async {
  for (final state in states) {
    tester.binding.handleAppLifecycleStateChanged(state);
    await tester.pump();
  }
}

class _CountingWeatherService extends WeatherService {
  int refreshCount = 0;
  bool disposed = false;

  @override
  Future<List<CitySuggestion>> searchCities(String query) async => const [];

  @override
  Future<WeatherViewModel> getWeather(String city) async => _sample;

  @override
  WeatherViewModel refreshLiveFields(WeatherViewModel weather) {
    refreshCount++;
    return weather;
  }

  @override
  double solarOrbTop(WeatherViewModel weather) => 0.2;

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}

class _FailingRefreshWeatherService extends _CountingWeatherService {
  int savedLocationRefreshCount = 0;

  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(
    SavedLocation location,
  ) async {
    savedLocationRefreshCount++;
    throw const WeatherConnectionException();
  }
}

class _SuccessfulRefreshWeatherService extends _CountingWeatherService {
  int savedLocationRefreshCount = 0;

  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(
    SavedLocation location,
  ) async {
    savedLocationRefreshCount++;
    return _sample;
  }
}

const _sample = WeatherViewModel(
  city: 'Roma',
  country: 'Italia',
  locationLabel: 'Roma, Lazio, Italia',
  savedLocation: SavedLocation(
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
  sunRise: '2026-08-17T06:00:00+02:00',
  sunSet: '2026-08-17T20:00:00+02:00',
  moonRise: null,
  moonSet: null,
  sunRiseLabel: '06:00',
  sunSetLabel: '20:00',
  moonRiseLabel: 'Non disponibile',
  moonSetLabel: 'Non disponibile',
  localDateTime: '17 agosto 2026, 17:24:31',
  updatedAtLabel: '17 agosto 2026, alle 17:15',
);

class _MemoryRecentCitiesRepository implements RecentCitiesRepository {
  List<SavedLocation> cities = [];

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
}
