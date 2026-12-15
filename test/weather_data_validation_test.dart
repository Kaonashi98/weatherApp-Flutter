import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/services/weather_service.dart';
import 'package:weather_app_flutter/models/weather_models.dart';

void main() {
  Future<WeatherService> serviceFor(
    Map<String, dynamic> Function() data,
  ) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(data()));
      await request.response.close();
    });
    final service = WeatherService(
      forecastUrl: 'http://127.0.0.1:${server.port}/forecast',
      now: () => DateTime.utc(2026, 1, 1),
    );
    addTearDown(service.dispose);
    return service;
  }

  for (final sample in [
    ('current', 'temperature_2m', '°F'),
    ('current', 'wind_speed_10m', 'mph'),
    ('current', 'relative_humidity_2m', 'ratio'),
    ('current', 'cloud_cover', 'ratio'),
  ]) {
    test('rifiuta unità incompatibili in ${sample.$1}.${sample.$2}', () async {
      final data = _forecast();
      data['${sample.$1}_units'] = {sample.$2: sample.$3};
      final service = await serviceFor(() => data);
      await expectLater(
        service.getWeatherForCoordinates(
          latitude: 35.68,
          longitude: 139.69,
          name: 'Tokyo',
          countryCode: 'JP',
        ),
        throwsA(isA<WeatherInvalidResponseException>()),
      );
    });
  }

  test('isola unità errate nei dati facoltativi', () async {
    final data = _forecast();
    data['current_units'] = {
      'apparent_temperature': '°F',
      'pressure_msl': 'Pa',
    };
    data['current'] = {
      ...data['current'] as Map<String, dynamic>,
      'apparent_temperature': 55,
      'pressure_msl': 100000,
    };
    data['hourly_units'] = {'temperature_2m': '°F'};
    final service = await serviceFor(() => data);
    final weather = await service.getWeatherForCoordinates(
      latitude: 35.68,
      longitude: 139.69,
      name: 'Tokyo',
      countryCode: 'JP',
    );
    expect(weather.temperature, 12);
    expect(weather.apparentTemperature, isNull);
    expect(weather.pressure, isNull);
    expect(weather.hourlyForecast, isEmpty);
  });

  for (final timestamp in ['2026-01-01T09:00:99', '2026-01-01T09:00:garbage']) {
    test(
      'non presenta un timestamp malformato come ora valida: $timestamp',
      () async {
        final data = _forecast();
        (data['current'] as Map<String, dynamic>)['time'] = timestamp;
        final service = await serviceFor(() => data);
        final weather = await service.getWeatherForCoordinates(
          latitude: 35.68,
          longitude: 139.69,
          name: 'Tokyo',
          countryCode: 'JP',
        );
        expect(weather.updatedAt, isNull);
        expect(weather.updatedAtLabel, 'Non disponibile');
      },
    );
  }

  for (final timestamp in [
    '2026-02-30T10:00',
    '2026-13-01T10:00',
    '2026-02-29T10:00',
    '2026-09-11T25:00',
    '2026-09-11T10:60',
    '2026-09-11T10:00:60',
  ]) {
    test(
      'non sposta a un altro istante la previsione invalida $timestamp',
      () async {
        final service = await serviceFor(() => _forecast(hour: timestamp));
        final weather = await service.getWeatherForCoordinates(
          latitude: 35.68,
          longitude: 139.69,
          name: 'Tokyo',
          countryCode: 'JP',
        );
        expect(weather.hourlyForecast, isEmpty);
      },
    );
  }

  test('conserva i minuti effettivi della previsione ricevuta', () async {
    final service = await serviceFor(() => _forecast(hour: '2026-09-11T10:30'));
    final weather = await service.getWeatherForCoordinates(
      latitude: 35.68,
      longitude: 139.69,
      name: 'Tokyo',
      countryCode: 'JP',
    );
    expect(weather.hourlyForecast.single.timeLabel, '10:30');
  });

  for (final refresh in [false, true]) {
    test(
      'rifiuta il vento negativo nel ${refresh ? "refresh" : "caricamento"}',
      () async {
        var wind = refresh ? 8 : -0.4;
        final service = await serviceFor(() => _forecast(wind: wind));
        Future<WeatherViewModel> load() => service.getWeatherForCoordinates(
          latitude: 35.68,
          longitude: 139.69,
          name: 'Tokyo',
          countryCode: 'JP',
        );
        if (refresh) {
          final initial = await load();
          wind = -0.4;
          await expectLater(
            service.getCurrentWeatherForSavedLocation(
              initial.savedLocation,
              initial,
            ),
            throwsA(isA<WeatherInvalidResponseException>()),
          );
        } else {
          await expectLater(
            load(),
            throwsA(isA<WeatherInvalidResponseException>()),
          );
        }
      },
    );
  }

  for (final duplicate in [false, true]) {
    test(
      'valida ordine e unicità delle date giornaliere (duplicato: $duplicate)',
      () async {
        final data = _forecast();
        final dates = duplicate
            ? ['2026-01-02', '2026-01-02']
            : [
                '2026-01-09',
                '2026-01-08',
                '2026-01-07',
                '2026-01-06',
                '2026-01-05',
                '2026-01-04',
                '2026-01-03',
                '2026-01-02',
              ];
        data['daily'] = {
          'time': dates,
          'temperature_2m_min': List.filled(dates.length, 10),
          'temperature_2m_max': List.filled(dates.length, 20),
          'precipitation_probability_max': List.filled(dates.length, 0),
          'weather_code': List.filled(dates.length, 0),
        };
        final service = await serviceFor(() => data);
        final result = service.getWeatherForCoordinates(
          latitude: 35.68,
          longitude: 139.69,
          name: 'Tokyo',
          countryCode: 'JP',
        );
        final weather = await result;
        expect(weather.temperature, 12);
        expect(
          weather.dailyForecast.map((day) => day.date!.day),
          duplicate ? [2] : [2, 3, 4, 5, 6, 7, 8],
        );
      },
    );
  }

  test(
    'le ore di Tokyo restano distinte al cambio ora autunnale italiano',
    () async {
      final data = _forecast();
      data['hourly'] = {
        'time': ['2026-10-25T01:00', '2026-10-25T02:00', '2026-10-25T03:00'],
        'temperature_2m': [12, 11, 10],
        'precipitation_probability': [0, 0, 0],
        'weather_code': [0, 0, 0],
        'is_day': [0, 0, 0],
      };
      final service = await serviceFor(() => data);
      final weather = await service.getWeatherForCoordinates(
        latitude: 35.68,
        longitude: 139.69,
        name: 'Tokyo',
        countryCode: 'JP',
      );
      expect(weather.hourlyForecast.map((hour) => hour.timeLabel), [
        '01:00',
        '02:00',
        '03:00',
      ]);
      final hours = weather.hourlyForecast
          .map((hour) => hour.localDateTime)
          .toList();
      expect(hours[1].difference(hours[0]), const Duration(hours: 1));
      expect(hours[2].difference(hours[1]), const Duration(hours: 1));
    },
  );
}

Map<String, dynamic> _forecast({
  String hour = '2026-09-11T10:00',
  num wind = 8,
}) => {
  'timezone': 'Asia/Tokyo',
  'utc_offset_seconds': 32400,
  'current': {
    'time': '2026-01-01T09:00',
    'temperature_2m': 12,
    'wind_speed_10m': wind,
    'relative_humidity_2m': 50,
    'cloud_cover': 10,
    'weather_code': 0,
    'is_day': 1,
  },
  'hourly': {
    'time': [hour],
    'temperature_2m': [12],
    'precipitation_probability': [0],
    'weather_code': [0],
    'is_day': [1],
  },
};
