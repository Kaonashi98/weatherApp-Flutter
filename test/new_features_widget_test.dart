import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/main.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/favorite_cities_store.dart';
import 'package:weather_app_flutter/services/recent_cities_store.dart';
import 'package:weather_app_flutter/services/weather_service.dart';

void main() {
  testWidgets('mostra previsioni orarie, giornaliere e gestisce i preferiti', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final favorites = _MemoryFavoriteCitiesRepository();

    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: favorites,
        weatherService: _ForecastWeatherService(),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.tap(find.text('Cerca'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const ValueKey('weather-view-selector')), findsOneWidget);
    final locationTitle = tester.widget<Text>(
      find.byKey(const ValueKey('weather-location-label')),
    );
    expect(locationTitle.maxLines, isNull);
    expect(locationTitle.overflow, isNull);
    expect(find.text('ADESSO'), findsOneWidget);
    expect(find.text('PREVISIONI'), findsOneWidget);
    expect(find.byKey(const ValueKey('current-weather-view')), findsOneWidget);
    expect(find.text('PROSSIME 24 ORE'), findsNothing);
    expect(find.byKey(const ValueKey('hourly-forecast')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('favorite-toggle')));
    await tester.pump();
    expect(favorites.cities.map((city) => city.label), ['Roma, Lazio, Italia']);
    expect(find.byTooltip('Rimuovi dai preferiti'), findsOneWidget);

    await tester.tap(find.text('PREVISIONI'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const ValueKey('current-weather-view')), findsNothing);
    expect(find.text('PROSSIME 24 ORE'), findsOneWidget);
    expect(find.byKey(const ValueKey('hourly-forecast')), findsOneWidget);
    expect(find.text('PROSSIMI 7 GIORNI'), findsOneWidget);
    expect(find.byKey(const ValueKey('daily-forecast')), findsOneWidget);
    expect(find.text('Mattina'), findsOneWidget);
    expect(find.text('Sera'), findsOneWidget);
    expect(find.text('06–12'), findsOneWidget);
    expect(find.text('18–24'), findsOneWidget);
    expect(find.text('Notte/mattina'), findsNothing);
    expect(find.text('Pomeriggio/sera'), findsNothing);
    expect(find.text('Rovesci possibili · 20%'), findsOneWidget);
    expect(find.text('Oggi'), findsNothing);

    await tester.tap(find.text('Mercoledì'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('daily-details-page')), findsOneWidget);
    expect(find.byKey(const ValueKey('daily-details-back')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('daily-details-atmosphere')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('daily-details-background')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('daily-details-sky-band')),
      findsOneWidget,
    );
    final location = tester.widget<Text>(
      find.byKey(const ValueKey('daily-details-location')),
    );
    expect(location.style?.fontSize, 15);
    expect(location.style?.fontWeight, FontWeight.w800);
    expect(find.byKey(const ValueKey('daily-details-close')), findsNothing);
    expect(find.text('DETTAGLI GIORNALIERI'), findsOneWidget);
    expect(find.text('Mercoledì, 19 agosto'), findsOneWidget);
    expect(find.text('Percepita'), findsOneWidget);
    expect(find.text('Accumulo previsto'), findsOneWidget);
    expect(find.text('Evento possibile: Rovesci deboli · 20%'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('daily-details-back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('daily-details-page')), findsNothing);
    expect(find.byKey(const ValueKey('daily-forecast')), findsOneWidget);

    await tester.tap(find.text('ADESSO'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('current-weather-view')), findsOneWidget);
    expect(find.byKey(const ValueKey('hourly-forecast')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('le schede mattina e sera non vanno in overflow su telefono', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        weatherService: _ForecastWeatherService(),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.tap(find.text('Cerca'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('PREVISIONI'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Mattina'), findsOneWidget);
    expect(find.text('Sera'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Mercoledì'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Mercoledì'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('daily-details-page')), findsOneWidget);
    expect(tester.takeException(), isNull);

    final hourlyDetail = find.byKey(
      const ValueKey('daily-hour-2026-08-19T01:00:00.000'),
    );
    await tester.scrollUntilVisible(
      hourlyDetail,
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(hourlyDetail, findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('daily-details-page')), findsNothing);
    expect(find.byKey(const ValueKey('daily-forecast')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _MemoryRecentCitiesRepository implements RecentCitiesRepository {
  @override
  Future<void> clear() async {}

  @override
  Future<List<SavedLocation>> load() async => [];

  @override
  Future<List<SavedLocation>> remember(SavedLocation city) async => [city];

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> cities) async =>
      List.of(cities);
}

class _MemoryFavoriteCitiesRepository implements FavoriteCitiesRepository {
  List<SavedLocation> cities = [];

  @override
  Future<List<SavedLocation>> load() async => List.of(cities);

  @override
  Future<List<SavedLocation>> toggle(SavedLocation city) async {
    cities = cities.any((value) => value.stableKey == city.stableKey)
        ? cities.where((value) => value.stableKey != city.stableKey).toList()
        : [city, ...cities];
    return List.of(cities);
  }

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> values) async {
    cities = List.of(values);
    return List.of(cities);
  }
}

class _ForecastWeatherService extends WeatherService {
  @override
  Future<WeatherViewModel> getWeather(String city) async => _weather;

  @override
  WeatherViewModel refreshLiveFields(WeatherViewModel weather) => weather;

  @override
  double solarOrbTop(WeatherViewModel weather) => .2;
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
  temperature: 28,
  windSpeed: 8,
  humidity: 55,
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
  sunRiseLabel: '06:20',
  sunSetLabel: '20:05',
  moonRiseLabel: '12:40',
  moonSetLabel: '22:30',
  localDateTime: '18 agosto 2026, 10:20:00',
  updatedAtLabel: '18 agosto 2026, alle 10:15',
  hourlyForecast: [
    HourlyForecast(
      localDateTime: DateTime(2026, 8, 18, 10),
      timeLabel: '10:00',
      temperature: 28,
      precipitationProbability: 5,
      description: 'Sereno',
      iconUrl: 'assets/weather_icons/day/113.png',
    ),
    HourlyForecast(
      localDateTime: DateTime(2026, 8, 18, 11),
      timeLabel: '11:00',
      temperature: 29,
      precipitationProbability: 10,
      description: 'Parzialmente nuvoloso',
      iconUrl: 'assets/weather_icons/day/116.png',
    ),
  ],
  dailyForecast: [
    DailyForecast(
      dayLabel: 'Mercoledì',
      dateLabel: '19 agosto',
      minimumTemperature: 20,
      maximumTemperature: 31,
      precipitationProbability: 10,
      description: 'Sereno',
      iconUrl: 'assets/weather_icons/day/113.png',
      eventDescription: 'Rovesci deboli',
      eventProbability: 20,
      minimumApparentTemperature: 20,
      maximumApparentTemperature: 32,
      precipitationAmount: 0.2,
      rainAmount: 0.2,
      showersAmount: 0,
      snowfallAmount: 0,
      maximumWindSpeed: 18,
      maximumWindGust: 29,
      uvIndex: 6.5,
      sunriseLabel: '06:20',
      sunsetLabel: '20:05',
      morningForecast: const DailyPeriodForecast(
        label: 'Mattina',
        timeRangeLabel: '06–12',
        minimumTemperature: 20,
        maximumTemperature: 27,
        precipitationProbability: 10,
        description: 'Sereno',
        iconUrl: 'assets/weather_icons/day/113.png',
      ),
      eveningForecast: const DailyPeriodForecast(
        label: 'Sera',
        timeRangeLabel: '18–24',
        minimumTemperature: 24,
        maximumTemperature: 31,
        precipitationProbability: 5,
        description: 'Parzialmente nuvoloso',
        iconUrl: 'assets/weather_icons/night/116.png',
      ),
      hourlyForecast: [
        HourlyForecast(
          localDateTime: DateTime(2026, 8, 19),
          timeLabel: '00:00',
          temperature: 28,
          apparentTemperature: 29,
          humidity: 55,
          cloudCover: 10,
          windSpeed: 8,
          windGust: 14,
          precipitationProbability: 5,
          precipitationAmount: 0,
          description: 'Sereno',
          iconUrl: 'assets/weather_icons/day/113.png',
        ),
        HourlyForecast(
          localDateTime: DateTime(2026, 8, 19, 1),
          timeLabel: '01:00',
          temperature: 29,
          apparentTemperature: 30,
          humidity: 52,
          cloudCover: 20,
          windSpeed: 9,
          windGust: 16,
          precipitationProbability: 10,
          precipitationAmount: 0.2,
          description: 'Parzialmente nuvoloso',
          iconUrl: 'assets/weather_icons/day/116.png',
        ),
      ],
    ),
    const DailyForecast(
      dayLabel: 'Giovedì',
      dateLabel: '20 agosto',
      minimumTemperature: 19,
      maximumTemperature: 29,
      precipitationProbability: 35,
      description: 'Pioggia',
      iconUrl: 'assets/weather_icons/day/302.png',
    ),
  ],
);
