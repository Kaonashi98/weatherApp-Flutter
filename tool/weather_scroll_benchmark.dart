// Local release-mode benchmark. This entry point is never used by the AAB.
// Uses the real WeatherApp UI with in-memory weather and persistence.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:weather_app_flutter/main.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/app_language_store.dart';
import 'package:weather_app_flutter/services/favorite_cities_store.dart';
import 'package:weather_app_flutter/services/recent_cities_store.dart';
import 'package:weather_app_flutter/services/weather_service.dart';
import 'package:weather_app_flutter/services/weather_units_store.dart';
import 'package:weather_app_flutter/services/weather_widget_service.dart';

Iterable<Element> elements(Element root) sync* {
  yield root;
  final children = <Element>[];
  root.visitChildren(children.add);
  for (final child in children) {
    yield* elements(child);
  }
}

void emit(Object data) {
  // ignore: avoid_print
  print('WEATHER_PERF ${jsonEncode(data)}');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  for (final theme in [
    WeatherTheme.sunny,
    WeatherTheme.cloudy,
    WeatherTheme.rainy,
    WeatherTheme.stormy,
    WeatherTheme.snowy,
    WeatherTheme.foggy,
  ]) {
    final service = _Weather(theme);
    runApp(
      WeatherApp(
        key: UniqueKey(),
        weatherService: service,
        recentCitiesRepository: _Cities(),
        favoriteCitiesRepository: _Cities(),
        appLanguageRepository: _Language(),
        weatherUnitsRepository: _Units(),
        weatherWidgetRepository: _Widget(),
        now: () => DateTime(2026, 9, 14, 12),
      ),
    );
    await Future<void>.delayed(const Duration(seconds: 2));
    var all = elements(WidgetsBinding.instance.rootElement!).toList();
    final field = all.map((e) => e.widget).whereType<TextField>().first;
    field.controller!.text = 'Roma';
    final search = all.firstWhere(
      (e) => e.widget.key == const ValueKey('search-button'),
    );
    elements(
      search,
    ).map((e) => e.widget).whereType<FilledButton>().first.onPressed!();
    await Future<void>.delayed(const Duration(seconds: 3));
    all = elements(WidgetsBinding.instance.rootElement!).toList();
    final scroll = all
        .map((e) => e.widget)
        .whereType<SingleChildScrollView>()
        .firstWhere(
          (w) => w.key == const ValueKey('weather-details-scroll-current'),
        );
    final controller = scroll.controller!;
    if (controller.position.maxScrollExtent <= 0)
      throw StateError('No scrollable weather');
    emit({
      'phase': 'ready',
      'theme': theme.name,
      'extent': controller.position.maxScrollExtent,
    });
    await controller.animateTo(
      controller.position.maxScrollExtent,
      duration: const Duration(seconds: 1),
      curve: Curves.linear,
    );
    await controller.animateTo(
      0,
      duration: const Duration(seconds: 1),
      curve: Curves.linear,
    );
    final frames = <FrameTiming>[];
    void record(List<FrameTiming> batch) => frames.addAll(batch);
    SchedulerBinding.instance.addTimingsCallback(record);
    for (var i = 0; i < 8; i++) {
      await controller.animateTo(
        i.isEven ? controller.position.maxScrollExtent : 0,
        duration: const Duration(seconds: 1),
        curve: Curves.linear,
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 150));
    SchedulerBinding.instance.removeTimingsCallback(record);
    Map<String, Object> stats(Iterable<double> values) {
      final v = values.toList()..sort();
      return {
        'mean_ms': v.reduce((a, b) => a + b) / v.length,
        'p50_ms': v[(v.length * .5).floor()],
        'p90_ms': v[(v.length * .9).floor()],
        'p99_ms': v[(v.length * .99).floor()],
        'over_16_67ms': v.where((t) => t > 16.667).length,
        'over_33_33ms': v.where((t) => t > 33.333).length,
      };
    }

    emit({
      'label': const String.fromEnvironment(
        'PERF_LABEL',
        defaultValue: 'local',
      ),
      'theme': theme.name,
      'frames': frames.length,
      'build': stats(frames.map((f) => f.buildDuration.inMicroseconds / 1000)),
      'raster': stats(
        frames.map((f) => f.rasterDuration.inMicroseconds / 1000),
      ),
    });
    runApp(const SizedBox.shrink());
    await Future<void>.delayed(const Duration(milliseconds: 500));
    service.dispose();
  }
  emit({'phase': 'complete'});
}

class _Weather extends WeatherService {
  _Weather(this.theme);
  final WeatherTheme theme;
  @override
  Future<WeatherViewModel> getWeather(String city) async => _weather.copyWith(
    theme: theme,
    cloudCover: theme == WeatherTheme.sunny ? 0 : 100,
    windSpeed: 25,
    weatherCode: switch (theme) {
      WeatherTheme.rainy => 65,
      WeatherTheme.stormy => 95,
      WeatherTheme.snowy => 75,
      WeatherTheme.foggy => 45,
      WeatherTheme.cloudy => 3,
      _ => 0,
    },
  );
  @override
  WeatherViewModel refreshLiveFields(WeatherViewModel weather) => weather;
  @override
  double celestialOrbTop(WeatherViewModel weather) => .2;
}

class _Cities implements RecentCitiesRepository, FavoriteCitiesRepository {
  @override
  Future<List<SavedLocation>> load() async => [];
  @override
  Future<List<SavedLocation>> remember(SavedLocation city) async => [city];
  @override
  Future<List<SavedLocation>> toggle(SavedLocation city) async => [city];
  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> cities) async =>
      cities;
  @override
  Future<void> clear() async {}
}

class _Language implements AppLanguageRepository {
  @override
  Future<AppLanguageMode> load() async => AppLanguageMode.italian;
  @override
  Future<void> save(AppLanguageMode mode) async {}
}

class _Units implements WeatherUnitsRepository {
  @override
  Future<WeatherUnitSystem> load() async => WeatherUnitSystem.metric;
  @override
  Future<void> save(WeatherUnitSystem units) async {}
}

class _Widget implements WeatherWidgetRepository {
  @override
  Future<void> update(WeatherViewModel weather) async {}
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
  localNow: DateTime(2026, 8, 18, 10, 20),
  localDateTime: '18 agosto 2026, 10:20:00',
  updatedAtLabel: '18 agosto 2026, alle 10:15',
  timezoneLabel: 'Europe/Rome · UTC+02:00',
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
      description: 'Prevalentemente sereno',
      iconUrl: 'assets/weather_icons/day/116.png',
    ),
    HourlyForecast(
      localDateTime: DateTime(2026, 8, 19),
      timeLabel: '00:00',
      temperature: 24,
      precipitationProbability: 5,
      description: 'Sereno',
      iconUrl: 'assets/weather_icons/night/113.png',
    ),
  ],
  dailyForecast: [
    DailyForecast(
      dayLabel: 'Mercoledì',
      date: DateTime(2026, 8, 19),
      dateLabel: '19 agosto',
      minimumTemperature: 20,
      maximumTemperature: 31,
      precipitationProbability: 10,
      description: 'Sereno',
      iconUrl: 'assets/weather_icons/day/113.png',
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
        HourlyForecast(
          localDateTime: DateTime(2026, 8, 19, 6),
          timeLabel: '06:00',
          temperature: 21,
          apparentTemperature: 22,
          humidity: 67,
          cloudCover: 22,
          windSpeed: 7,
          windGust: 12,
          precipitationProbability: 5,
          precipitationAmount: 0,
          description: 'Sereno',
          iconUrl: 'assets/weather_icons/day/113.png',
        ),
        HourlyForecast(
          localDateTime: DateTime(2026, 8, 19, 18),
          timeLabel: '18:00',
          temperature: 27,
          apparentTemperature: 28,
          humidity: 60,
          cloudCover: 36,
          windSpeed: 9,
          windGust: 15,
          precipitationProbability: 10,
          precipitationAmount: 0,
          description: 'Parzialmente nuvoloso',
          iconUrl: 'assets/weather_icons/night/116.png',
        ),
      ],
    ),
    DailyForecast(
      dayLabel: 'Giovedì',
      date: DateTime(2026, 8, 20),
      dateLabel: '20 agosto',
      minimumTemperature: 19,
      maximumTemperature: 29,
      precipitationProbability: 35,
      description: 'Pioggia',
      iconUrl: 'assets/weather_icons/day/302.png',
    ),
  ],
);
