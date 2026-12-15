import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/weather_service.dart';

void main() {
  late HttpServer server;
  late WeatherService service;
  late Future<void> Function(HttpRequest) respond;
  late DateTime now;

  setUp(() async {
    now = DateTime.utc(2026, 11, 10, 9);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) => unawaited(respond(request)));
    final base = 'http://127.0.0.1:${server.port}';
    service = WeatherService(
      forecastUrl: '$base/forecast',
      airQualityUrl: '$base/air',
      geocodingUrl: '$base/search',
      now: () => now,
    )..setSearchCountryCode('IT');
  });

  tearDown(() async {
    service.dispose();
    await server.close(force: true);
  });

  Future<WeatherViewModel> loadRome() => service.getWeatherForCoordinates(
    latitude: 41.9,
    longitude: 12.5,
    name: 'Roma',
    countryCode: 'IT',
  );

  test(
    'gli estremi includono le ore dello stesso giorno senza perdere i picchi giornalieri',
    () async {
      final start = _seconds(DateTime.utc(2026, 11, 10, 23));
      final data = _forecast(now);
      data['daily'] = {
        'time': [start, start + 86400],
        'temperature_2m_min': [-13, 2],
        'temperature_2m_max': [-6, 10],
        'precipitation_probability_max': [0, 0],
        'weather_code': [0, 0],
      };
      data['hourly'] = {
        'time': [start, start + 3600, start + 86400],
        'temperature_2m': [-14, -5, 7],
        'precipitation_probability': [0, 0, 0],
        'weather_code': [0, 0, 0],
        'is_day': [0, 0, 0],
      };
      respond = (request) => _reply(request, jsonEncode(data));
      final days = (await loadRome()).dailyForecast;
      expect(
        days.map((day) => (day.minimumTemperature, day.maximumTemperature)),
        [(-14, -5), (2, 10)],
      );
    },
  );

  test(
    'le ore trascorse restano solo nel riepilogo fino alla mezzanotte locale',
    () async {
      now = DateTime.utc(2026, 11, 10, 22, 30);
      final start = _seconds(DateTime.utc(2026, 11, 9, 23));
      final data = _forecast(now);
      data['hourly'] = {
        'time': List.generate(48, (i) => start + i * 3600),
        'temperature_2m': List.generate(48, (i) => i),
        'precipitation_probability': List.filled(48, 0),
        'weather_code': List.filled(48, 0),
        'is_day': List.filled(48, 1),
      };
      respond = (request) => _reply(request, jsonEncode(data));
      final w = await loadRome();
      expect(w.todayHours, hasLength(24));
      expect(w.todayHours.first.temperature, 0);
      expect(w.hourlyForecast.first.temperature, 24);
      now = DateTime.utc(2026, 11, 10, 23, 1);
      final next = service.refreshLiveFields(w);
      expect(next.todayHours, hasLength(24));
      expect(next.todayHours.first.temperature, 24);
      expect(next.hourlyForecast.first.temperature, 25);
    },
  );

  for (final light in [false, true]) {
    test(
      'eventi solari assenti durante ${light ? "il giorno" : "la notte"} polare',
      () async {
        now = DateTime.utc(2026, light ? 6 : 12, 13, 12);
        final offset = light ? 7200 : 3600;
        final midnight =
            _seconds(DateTime.utc(now.year, now.month, 13)) - offset;
        final data = _forecast(now)
          ..['timezone'] = 'Europe/Oslo'
          ..['utc_offset_seconds'] = offset;
        data['current']['is_day'] = light ? 1 : 0;
        data['daily'] = {
          'time': [midnight, midnight + 86400],
          'sunrise': [midnight, midnight + 86400],
          'sunset': [
            midnight + (light ? 86400 : 0),
            midnight + 86400 + (light ? 86400 : 0),
          ],
          'temperature_2m_min': [0, 0],
          'temperature_2m_max': [4, 4],
          'precipitation_probability_max': [0, 0],
          'weather_code': [0, 0],
        };
        respond = (request) => _reply(request, jsonEncode(data));
        final weather = await service.getWeatherForCoordinates(
          latitude: 69.65,
          longitude: 18.96,
          name: 'Tromsø',
          countryCode: 'NO',
        );
        expect(weather.sunRise, isNull);
        expect(weather.sunSet, isNull);
        expect(weather.solarNoon, isNull);
        expect(weather.dailyForecast.single.sunriseLabel, isNull);
        expect(weather.dailyForecast.single.sunsetLabel, isNull);
        expect(service.refreshLiveFields(weather).isDaylight, light);
      },
    );
  }

  for (final (unit, raw, expected) in <(String?, String?, int?)>[
    ('m', '27420', 27420),
    ('ft', '89960.632', 27420),
    ('m', '0', 0),
    ('m', null, null),
    ('m', 'null', null),
    ('yd', '89960', null),
    (null, '89960', null),
    ('m', '-0.1', null),
    ('ft', '1e999', null),
    ('m', '"unknown"', null),
  ]) {
    test('visibilità $raw $unit nel caricamento e nel refresh', () async {
      final data = _forecast(now);
      final current = data['current'] as Map<String, dynamic>;
      if (raw != null) current['visibility'] = 'VISIBILITY_VALUE';
      data['current_units'] = {if (unit != null) 'visibility': unit};
      // I metadati orari non devono reinterpretare la visibilità corrente.
      data['hourly_units'] = {'visibility': 'ft'};
      respond = (request) => _reply(
        request,
        jsonEncode(data).replaceFirst('"VISIBILITY_VALUE"', raw ?? 'null'),
      );
      if (unit == 'ft') service.setUnitSystem(WeatherUnitSystem.imperial);
      final weather = await loadRome();
      final refreshed = await service.getCurrentWeatherForSavedLocation(
        weather.savedLocation,
        weather,
      );
      expect(weather.temperature, 15);
      expect(weather.visibility, expected);
      expect(refreshed.visibility, expected);
      expect(weather.visibilityUnit, 'm');
      expect(refreshed.visibilityUnit, 'm');
    });
  }

  for (final (global, local, expected) in <(int, int, int?)>[
    (200, 503, 1),
    (503, 200, 1),
    (200, 200, 1),
    (503, 503, null),
    (429, 429, null),
    (400, 400, null),
    (404, 404, null),
    (500, 500, null),
    (502, 502, null),
    (504, 504, null),
    (200, 422, 1),
    (422, 422, null),
    (204, 204, 0),
  ]) {
    test('geocodifica globale $global e per Paese $local', () async {
      respond = (request) async {
        final query = request.uri.queryParameters;
        final code = query['language'] == 'en'
            ? 200
            : query['countryCode'] == 'IT'
            ? local
            : global;
        final data = jsonEncode({
          'results': [
            if (global != 204)
              {
                'id': 3169070,
                'name': 'Roma',
                'feature_code': 'PPLC',
                'country_code': 'IT',
                'latitude': 41.9,
                'longitude': 12.5,
                'timezone': 'Europe/Rome',
              },
          ],
        });
        await _reply(
          request,
          code == 422 ? '{invalid' : data,
          status: code == 204 || code == 422 ? 200 : code,
        );
      };
      final result = service.searchCities('Roma');
      if (expected == null) {
        await expectLater(result, throwsA(isA<WeatherServiceException>()));
      } else {
        final suggestions = await result;
        expect(suggestions, hasLength(expected));
        if (expected > 0) expect(suggestions.single.sourceId, 3169070);
      }
    });
  }

  test('Retry-After evita richieste prima della scadenza', () async {
    var requests = 0;
    respond = (request) async {
      requests++;
      if (requests == 1) {
        request.response.headers.set(HttpHeaders.retryAfterHeader, '60');
        await _reply(request, '{}', status: 429);
      } else {
        await _reply(request, jsonEncode(_forecast(now)));
      }
    };
    await expectLater(loadRome(), throwsA(isA<WeatherHttpException>()));
    await expectLater(
      loadRome(),
      throwsA(
        isA<WeatherHttpException>().having(
          (error) => error.retryAfter,
          'retryAfter',
          const Duration(minutes: 1),
        ),
      ),
    );
    expect(requests, 1);
    now = now.add(const Duration(minutes: 1));
    expect((await loadRome()).temperature, 15);
    expect(requests, 2);
  });

  test(
    'un timestamp corrente assente non elimina la serie Unix valida',
    () async {
      final data = _forecast(now);
      (data['current'] as Map<String, dynamic>).remove('time');
      final future = now.add(const Duration(hours: 1));
      data['hourly'] = {
        'time': [_seconds(future)],
        'temperature_2m': [12],
        'precipitation_probability': [0],
        'weather_code': [0],
        'is_day': [1],
      };
      respond = (request) => _reply(request, jsonEncode(data));
      final weather = await loadRome();
      expect(weather.updatedAt, isNull);
      expect(weather.temperature, 15);
      expect(weather.hourlyForecast.single.instant, future);
    },
  );

  test('la previsione arriva prima di un timeout ambientale', () async {
    final airRequested = Completer<void>();
    respond = (request) async {
      if (request.uri.path == '/air') {
        airRequested.complete();
        return;
      }
      await _reply(request, jsonEncode(_forecast(now)));
    };
    final weather = await loadRome();
    expect(airRequested.isCompleted, isFalse);
    final ambient = service.getAirQualityForSavedLocation(
      weather.savedLocation,
    );
    await airRequested.future;
    expect(weather.temperature, 15);
    expect((await ambient).status, AirQualityStatus.timedOut);
  });

  for (final (status, body, expected) in [
    (200, '{"current":{"european_aqi":null}}', AirQualityStatus.unavailable),
    (
      200,
      '{"current":{"european_aqi":0,"grass_pollen":0}}',
      AirQualityStatus.available,
    ),
    (503, '{"error":true}', AirQualityStatus.failed),
  ]) {
    test('stato ambientale $expected con HTTP $status', () async {
      respond = (request) => request.uri.path == '/air'
          ? _reply(request, body, status: status)
          : _reply(request, jsonEncode(_forecast(now)));
      final weather = await loadRome();
      final air = await service.getAirQualityForSavedLocation(
        weather.savedLocation,
      );
      expect(air.status, expected);
      if (expected == AirQualityStatus.available) {
        expect(air.summary?.europeanAqi, 0);
        expect(air.summary?.grassPollen, 0);
      } else {
        expect(air.summary, isNull);
      }
    });
  }

  for (final (day, fixedOffset, expected) in [
    (DateTime.utc(2027, 3, 28), 3600, ['01:00', '03:00', '04:00']),
    (
      DateTime.utc(2027, 10, 31),
      7200,
      ['02:00 UTC+02:00', '02:00 UTC+01:00', '03:00'],
    ),
  ]) {
    test('previsione Unix e ora civile di Roma al cambio del $day', () async {
      now = day.subtract(const Duration(minutes: 30));
      final data = _forecast(now)..['utc_offset_seconds'] = fixedOffset;
      data['hourly'] = {
        'time': List.generate(
          3,
          (hour) => _seconds(day.add(Duration(hours: hour))),
        ),
        'temperature_2m': [12, 11, 10],
        'precipitation_probability': [0, 0, 0],
        'weather_code': [0, 0, 0],
        'is_day': [0, 0, 0],
      };
      respond = (request) async {
        expect(request.uri.queryParameters['timeformat'], 'unixtime');
        await _reply(request, jsonEncode(data));
      };
      final weather = await loadRome();
      expect(weather.hourlyForecast.map((hour) => hour.timeLabel), expected);
      expect(weather.hourlyForecast.first.instant, day);
      now = day.add(const Duration(minutes: 30));
      final refreshed = service.refreshLiveFields(weather);
      expect(
        refreshed.hourlyForecast.map((hour) => hour.timeLabel),
        expected.skip(1),
      );
      now = day.add(const Duration(minutes: 90));
      final afterTransition = service.refreshLiveFields(refreshed);
      expect(afterTransition.hourlyForecast.single.timeLabel, expected.last);
      expect(
        afterTransition.timezoneLabel,
        contains(fixedOffset == 3600 ? 'UTC+02:00' : 'UTC+01:00'),
      );
    });
  }

  for (final (utc, expected) in [
    (DateTime.utc(2027, 12, 31, 19), DateTime.utc(2028, 1, 1, 0, 45)),
    (DateTime.utc(2028, 2, 28, 19), DateTime.utc(2028, 2, 29, 0, 45)),
  ]) {
    test('Kathmandu attraversa la data civile $expected', () async {
      now = utc;
      final data = _forecast(now)
        ..['timezone'] = 'Asia/Kathmandu'
        ..['utc_offset_seconds'] = 20700;
      final dailyStart = DateTime.utc(
        expected.year,
        expected.month,
        expected.day,
      ).subtract(const Duration(hours: 5, minutes: 45));
      data['daily'] = {
        'time': [-1, 0, 1]
            .map((delta) => _seconds(dailyStart.add(Duration(days: delta))))
            .toList(),
        'temperature_2m_min': [4, 5, 6],
        'temperature_2m_max': [24, 25, 26],
        'temperature_2m_mean': [14, 15, 16],
        'precipitation_probability_max': [0, 0, 0],
        'weather_code': [0, 0, 0],
      };
      final tomorrow = dailyStart.add(const Duration(days: 1));
      data['hourly'] = {
        'time': [
          _seconds(tomorrow.subtract(const Duration(hours: 1))),
          _seconds(tomorrow),
        ],
        'temperature_2m': [14, 15],
        'precipitation_probability': [0, 0],
        'weather_code': [0, 0],
        'is_day': [0, 0],
      };
      respond = (request) => _reply(request, jsonEncode(data));
      final weather = await service.getWeatherForCoordinates(
        latitude: 27.72,
        longitude: 85.32,
        name: 'Kathmandu',
        countryCode: 'NP',
      );
      expect(weather.localNow, expected);
      expect(weather.timezoneLabel, contains('UTC+05:45'));
      expect(weather.yesterdayMeanTemperature, 14);
      expect(weather.todayMeanTemperature, 15);
      expect(weather.tomorrowMeanTemperature, 16);
      expect(
        weather.dailyForecast.single.date,
        DateTime.utc(expected.year, expected.month, expected.day + 1),
      );
      expect(
        weather.dailyForecast.single.hourlyForecast.single.instant,
        tomorrow,
      );
      expect(
        weather.dailyForecast.single.hourlyForecast.single.timeLabel,
        '00:00',
      );
    });
  }

  for (final (
        city,
        zone,
        lat,
        lon,
        country,
        date,
        first,
        offset,
        dayHours,
        labels,
      )
      in [
        (
          'Roma',
          'Europe/Rome',
          41.9,
          12.5,
          'IT',
          DateTime.utc(2027, 3, 28),
          DateTime.utc(2027, 3, 28),
          60,
          23,
          ['01:00', '03:00', '04:00'],
        ),
        (
          'Roma',
          'Europe/Rome',
          41.9,
          12.5,
          'IT',
          DateTime.utc(2027, 10, 31),
          DateTime.utc(2027, 10, 31),
          120,
          25,
          ['02:00 UTC+02:00', '02:00 UTC+01:00', '03:00'],
        ),
        (
          'New York',
          'America/New_York',
          40.71,
          -74.01,
          'US',
          DateTime.utc(2027, 3, 14),
          DateTime.utc(2027, 3, 14, 6),
          -300,
          23,
          ['01:00', '03:00', '04:00'],
        ),
        (
          'New York',
          'America/New_York',
          40.71,
          -74.01,
          'US',
          DateTime.utc(2027, 11, 7),
          DateTime.utc(2027, 11, 7, 5),
          -240,
          25,
          ['01:00 UTC−04:00', '01:00 UTC−05:00', '02:00'],
        ),
        (
          'Sydney',
          'Australia/Sydney',
          -33.87,
          151.21,
          'AU',
          DateTime.utc(2027, 4, 4),
          DateTime.utc(2027, 4, 3, 15),
          660,
          25,
          ['02:00 UTC+11:00', '02:00 UTC+10:00', '03:00'],
        ),
        (
          'Sydney',
          'Australia/Sydney',
          -33.87,
          151.21,
          'AU',
          DateTime.utc(2027, 10, 3),
          DateTime.utc(2027, 10, 2, 15),
          600,
          23,
          ['01:00', '03:00', '04:00'],
        ),
        (
          'Adelaide',
          'Australia/Adelaide',
          -34.93,
          138.60,
          'AU',
          DateTime.utc(2027, 4, 4),
          DateTime.utc(2027, 4, 3, 15, 30),
          630,
          25,
          ['02:00 UTC+10:30', '02:00 UTC+09:30', '03:00'],
        ),
        (
          'Adelaide',
          'Australia/Adelaide',
          -34.93,
          138.60,
          'AU',
          DateTime.utc(2027, 10, 3),
          DateTime.utc(2027, 10, 2, 15, 30),
          570,
          23,
          ['01:00', '03:00', '04:00'],
        ),
        (
          'Londra',
          'Europe/London',
          51.51,
          -.13,
          'GB',
          DateTime.utc(2027, 3, 28),
          DateTime.utc(2027, 3, 28),
          0,
          23,
          ['00:00', '02:00', '03:00'],
        ),
        (
          'Londra',
          'Europe/London',
          51.51,
          -.13,
          'GB',
          DateTime.utc(2027, 10, 31),
          DateTime.utc(2027, 10, 31),
          60,
          25,
          ['01:00 UTC+01:00', '01:00 UTC+00:00', '02:00'],
        ),
      ]) {
    test(
      '$city associa gli istanti al giorno civile DST di $dayHours ore ($date)',
      () async {
        final dayStart = date.subtract(Duration(minutes: offset));
        now = dayStart.subtract(const Duration(minutes: 30));
        final data = _forecast(now)
          ..['timezone'] = zone
          ..['utc_offset_seconds'] = offset * 60;
        data['daily'] = {
          'time': [
            -2,
            -1,
            0,
            1,
          ].map((day) => _seconds(dayStart.add(Duration(days: day)))).toList(),
          'temperature_2m_min': [4, 5, 6, 7],
          'temperature_2m_max': [24, 25, 26, 27],
          'temperature_2m_mean': [14, 15, 16, 17],
          'precipitation_probability_max': [0, 0, 0, 0],
          'weather_code': [0, 0, 0, 0],
        };
        const hours = 27;
        data['hourly'] = {
          'time': List.generate(
            hours,
            (index) => _seconds(dayStart.add(Duration(hours: index))),
          ),
          'temperature_2m': List.filled(hours, 15),
          'precipitation_probability': List.filled(hours, 0),
          'weather_code': List.filled(hours, 0),
          'is_day': List.filled(hours, 1),
        };
        respond = (request) => _reply(request, jsonEncode(data));
        final weather = await service.getWeatherForCoordinates(
          latitude: lat,
          longitude: lon,
          name: city,
          countryCode: country,
        );
        final tomorrow = date.add(const Duration(days: 1));
        expect(weather.savedLocation.timezoneId, zone);
        expect(weather.localNow, date.subtract(const Duration(minutes: 30)));
        expect(weather.updatedAt, weather.localNow);
        expect(weather.yesterdayMeanTemperature, 14);
        expect(weather.todayMeanTemperature, 15);
        expect(weather.tomorrowMeanTemperature, 16);
        expect(weather.dailyForecast.map((day) => day.date), [date, tomorrow]);
        final civilHours = weather.dailyForecast.first.hourlyForecast;
        expect(civilHours, hasLength(dayHours));
        expect(civilHours.first.instant, dayStart);
        expect(
          civilHours.last.instant,
          dayStart.add(Duration(hours: dayHours - 1)),
        );
        expect(
          civilHours
              .where((hour) => !hour.instant!.isBefore(first))
              .take(3)
              .map((hour) => hour.timeLabel),
          labels,
        );
        final nextMidnight = dayStart.add(Duration(hours: dayHours));
        expect(
          weather.dailyForecast.last.hourlyForecast.first.instant,
          nextMidnight,
        );
        expect(
          weather.dailyForecast.last.hourlyForecast.first.localDateTime,
          tomorrow,
        );
        now = first.add(const Duration(minutes: 30));
        final afterFirstHour = service.refreshLiveFields(weather);
        expect(afterFirstHour.hourlyForecast.first.timeLabel, labels[1]);
        now = nextMidnight;
        final afterMidnight = service.refreshLiveFields(afterFirstHour);
        expect(afterMidnight.localNow, tomorrow);
        expect(afterMidnight.dailyForecast, isEmpty);
      },
    );
  }
}

int _seconds(DateTime instant) => instant.millisecondsSinceEpoch ~/ 1000;

Map<String, dynamic> _forecast(DateTime time) => {
  'timezone': 'Europe/Rome',
  'utc_offset_seconds': 3600,
  'current': <String, dynamic>{
    'time': _seconds(time),
    'temperature_2m': 15,
    'relative_humidity_2m': 75,
    'cloud_cover': 80,
    'wind_speed_10m': 8,
    'weather_code': 3,
    'is_day': 1,
  },
};

Future<void> _reply(
  HttpRequest request,
  String body, {
  int status = 200,
}) async {
  request.response.statusCode = status;
  request.response.headers.contentType = ContentType.json;
  request.response.write(body);
  await request.response.close();
}
