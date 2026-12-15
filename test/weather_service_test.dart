import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/weather_service.dart';

void main() {
  for (final field in <String, Object>{
    'id': 1.5,
    'name': 42,
    'latitude': 'invalid',
    'feature_code': 42,
    'country_code': 42,
    'timezone': 42,
    'admin1': 42,
    'population': 'invalid',
  }.entries) {
    test(
      'una località con ${field.key} invalido non nasconde i risultati validi',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(server.close);
        final valid = _autocompletePlace(
          id: 3169070,
          name: 'Roma',
          countryCode: 'IT',
          timezone: 'Europe/Rome',
        );
        server.listen((request) async {
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode({
              'results': [
                {...valid, 'id': 999, field.key: field.value},
                valid,
              ],
            }),
          );
          await request.response.close();
        });
        final service = WeatherService(
          geocodingUrl: 'http://127.0.0.1:${server.port}/search',
        );
        addTearDown(service.dispose);
        final suggestions = await service.searchCities('Roma');
        expect(suggestions.map((city) => city.sourceId), [3169070]);
      },
    );
  }
  test(
    'mantiene sette giorni futuri quando il provider parte da ieri',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((request) async {
        final count = int.parse(request.uri.queryParameters['forecast_days']!);
        final dates = List.generate(
          count,
          (index) => _isoDate(DateTime.utc(2026, 9, 11 + index)),
        );
        await _serveWeatherResponse(request, {
          'timezone': 'Asia/Kathmandu',
          'utc_offset_seconds': 20700,
          'current': {
            'time': '2026-09-12T00:30',
            'temperature_2m': 20,
            'relative_humidity_2m': 50,
            'cloud_cover': 10,
            'wind_speed_10m': 8,
            'weather_code': 0,
            'is_day': 0,
          },
          'daily': {
            'time': dates,
            'temperature_2m_min': List.filled(count, 18),
            'temperature_2m_max': List.filled(count, 25),
            'temperature_2m_mean': List.generate(
              count,
              (index) => 20.5 + index % 3,
            ),
            'precipitation_probability_max': List.filled(count, 30),
            'weather_code': List.filled(count, 2),
          },
        });
      });
      final service = WeatherService(
        forecastUrl: 'http://127.0.0.1:${server.port}/forecast',
        now: () => DateTime.utc(2026, 9, 11, 18, 46),
      );
      addTearDown(service.dispose);
      final weather = await service.getWeatherForCoordinates(
        latitude: 27.7,
        longitude: 85.3,
        name: 'Kathmandu',
        countryCode: 'NP',
      );
      expect(weather.dailyForecast.map((day) => day.date!.day), [
        13,
        14,
        15,
        16,
        17,
        18,
        19,
      ]);
      expect(weather.todayMaximumTemperature, 25);
      expect(weather.todayPrecipitationProbability, 30);
      expect(weather.yesterdayMeanTemperature, 20.5);
      expect(weather.todayMeanTemperature, 21.5);
      expect(weather.tomorrowMeanTemperature, 22.5);
    },
  );

  for (final city in ['Rho', 'Bra', 'Li']) {
    test('la ricerca diretta accetta il nome breve $city', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final requestedNames = <String>[];
      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/search') {
          requestedNames.add(request.uri.queryParameters['name']!);
          request.response.write(
            jsonEncode({
              'results': [
                {
                  'id': 123,
                  'name': city,
                  'country_code': 'IT',
                  'admin1': 'Regione',
                  'feature_code': 'PPL',
                  'latitude': 45.5,
                  'longitude': 9.0,
                  'timezone': 'Europe/Rome',
                },
              ],
            }),
          );
          await request.response.close();
        } else {
          await _serveWeatherResponse(request, {
            'timezone': 'Europe/Rome',
            'utc_offset_seconds': 7200,
            'current': {
              'time': '2026-09-11T12:00',
              'temperature_2m': 26,
              'relative_humidity_2m': 50,
              'cloud_cover': 10,
              'wind_speed_10m': 8,
              'weather_code': 0,
              'is_day': 1,
            },
          });
        }
      });
      final base = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        geocodingUrl: '$base/search',
        forecastUrl: '$base/forecast',
        now: () => DateTime.utc(2026, 9, 11, 10),
      );
      addTearDown(service.dispose);
      final weather = await service.getWeather(city);
      expect(requestedNames, contains(city));
      expect(weather.city, city);
      expect(weather.temperature, 26);
      expect(weather.updatedAt, DateTime.utc(2026, 9, 11, 12));
    });
  }

  test(
    'un cambio unità durante la previsione non rietichetta i vecchi valori',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final forecastRequest = Completer<HttpRequest>();
      server.listen(forecastRequest.complete);
      final base = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        forecastUrl: '$base/forecast',
        now: () => DateTime.utc(2026, 9, 6, 10),
      );
      addTearDown(service.dispose);
      final result = service.getWeatherForCoordinates(
        latitude: 41.9,
        longitude: 12.5,
        name: 'Roma',
        countryCode: 'IT',
      );
      final assertion = expectLater(
        result,
        throwsA(isA<WeatherInvalidResponseException>()),
      );
      final pendingForecast = await forecastRequest.future;
      service.setUnitSystem(WeatherUnitSystem.imperial);
      await _serveWeatherResponse(pendingForecast, {
        'timezone': 'Europe/Rome',
        'utc_offset_seconds': 7200,
        'current': {
          'time': '2026-09-06T12:00',
          'temperature_2m': 26,
          'relative_humidity_2m': 50,
          'cloud_cover': 10,
          'wind_speed_10m': 8,
          'weather_code': 0,
          'is_day': 1,
        },
      });
      await assertion;
    },
  );

  for (final timestamp in [
    '2026-13-18T10:00',
    '2026-02-31T10:00',
    '2026-08-18T25:00',
  ]) {
    test(
      'timestamp malformato $timestamp non causa crash né inventa una data',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(server.close);
        server.listen(
          (request) => _serveWeatherResponse(request, {
            'timezone': 'Europe/Rome',
            'utc_offset_seconds': 7200,
            'current': {
              'time': timestamp,
              'temperature_2m': 20,
              'relative_humidity_2m': 55,
              'cloud_cover': 10,
              'wind_speed_10m': 8,
              'weather_code': 0,
              'is_day': 1,
            },
          }),
        );
        final base = 'http://127.0.0.1:${server.port}';
        final service = WeatherService(
          geocodingUrl: '$base/search',
          forecastUrl: '$base/forecast',
          now: () => DateTime.utc(2026, 8, 18, 8),
        );
        addTearDown(service.dispose);
        final weather = await service.getWeather('Roma');
        expect(weather.updatedAtLabel, 'Non disponibile');
      },
    );
  }

  for (final scenario in [
    (
      hourlyCount: 24,
      expectedDescription: 'Coperto',
      expectedIcon: '/122.png',
      label: 'usa la condizione oraria prevalente con copertura completa',
    ),
    (
      hourlyCount: 12,
      expectedDescription: 'Pioggia debole',
      expectedIcon: '/302.png',
      label: 'usa il riepilogo ufficiale se i dati orari sono incompleti',
    ),
  ]) {
    test(scenario.label, () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final start = DateTime.utc(2026, 8, 19);
      final times = List.generate(
        scenario.hourlyCount,
        (index) => _isoHour(start.add(Duration(hours: index))),
      );
      final codes = List.generate(
        scenario.hourlyCount,
        (index) => index == 14 || index == 15 ? 61 : 3,
      );
      server.listen(
        (request) => _serveWeatherResponse(request, {
          'timezone': 'Europe/Rome',
          'utc_offset_seconds': 7200,
          'current': {
            'time': '2026-08-18T10:00',
            'temperature_2m': 26,
            'relative_humidity_2m': 55,
            'cloud_cover': 80,
            'wind_speed_10m': 12,
            'weather_code': 3,
            'is_day': 1,
          },
          'hourly': {
            'time': times,
            'temperature_2m': List.filled(scenario.hourlyCount, 25),
            'precipitation_probability': List.generate(
              scenario.hourlyCount,
              (index) => index == 14 || index == 15 ? 30 : 0,
            ),
            'weather_code': codes,
            'is_day': List.generate(
              scenario.hourlyCount,
              (index) => index >= 6 && index < 20 ? 1 : 0,
            ),
          },
          'daily': {
            'time': ['2026-08-19'],
            'temperature_2m_min': [24],
            'temperature_2m_max': [31],
            'precipitation_probability_max': [30],
            // Il provider mantiene correttamente l'evento più severo.
            'weather_code': [61],
          },
        }),
      );
      final base = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        geocodingUrl: '$base/search',
        forecastUrl: '$base/forecast',
        airQualityUrl: '$base/air',
        now: () => DateTime.utc(2026, 8, 18, 8),
      );
      addTearDown(service.dispose);

      final weather = await service.getWeather('Roma');

      expect(weather.dailyForecast, hasLength(1));
      expect(
        weather.dailyForecast.single.description,
        scenario.expectedDescription,
      );
      expect(
        weather.dailyForecast.single.iconUrl,
        contains(scenario.expectedIcon),
      );
      expect(weather.dailyForecast.single.precipitationProbability, 30);
    });
  }

  test(
    'localizzare una posizione del dispositivo conserva coordinate e identità',
    () async {
      final service = WeatherService(geocodingUrl: 'http://127.0.0.1:1/search');
      addTearDown(service.dispose);
      const original = SavedLocation(
        name: 'Roma',
        country: 'Italia',
        countryCode: 'IT',
        latitude: 41.75,
        longitude: 12.6,
        timezoneId: 'Europe/Rome',
        label: 'Roma, Italia',
        languageCode: 'it',
      );
      service.setLanguageCode('en');
      final localized = await service.localizeSavedLocation(original);
      expect(localized.latitude, original.latitude);
      expect(localized.longitude, original.longitude);
      expect(localized.stableKey, original.stableKey);
      expect(localized.sourceId, isNull);
      expect(localized.country, 'Italy');
    },
  );

  for (final invalid in <({String section, String key, Object value})>[
    (section: 'hourly', key: 'relative_humidity_2m', value: [101]),
    (section: 'hourly', key: 'relative_humidity_2m', value: [-1]),
    (section: 'hourly', key: 'cloud_cover', value: [140]),
    (section: 'hourly', key: 'wind_speed_10m', value: [-1]),
    (section: 'hourly', key: 'wind_gusts_10m', value: [-1]),
    (section: 'hourly', key: 'precipitation', value: [-3]),
    (section: 'hourly', key: 'temperature_2m', value: ['NaN']),
    (section: 'hourly', key: 'apparent_temperature', value: 'invalid-list'),
    (section: 'daily', key: 'temperature_2m_min', value: [35]),
    (section: 'daily', key: 'apparent_temperature_min', value: [40]),
    (section: 'daily', key: 'precipitation_sum', value: [-1]),
    (section: 'daily', key: 'rain_sum', value: [-1]),
    (section: 'daily', key: 'showers_sum', value: [-1]),
    (section: 'daily', key: 'snowfall_sum', value: [-1]),
    (section: 'daily', key: 'wind_speed_10m_max', value: [-1]),
    (section: 'daily', key: 'wind_gusts_10m_max', value: [-1]),
    (section: 'daily', key: 'uv_index_max', value: [-1]),
  ]) {
    test('isola ${invalid.section}.${invalid.key}: ${invalid.value}', () async {
      final response = <String, dynamic>{
        'timezone': 'Europe/Rome',
        'utc_offset_seconds': 7200,
        'current': {
          'time': '2026-08-18T10:00',
          'temperature_2m': 20,
          'relative_humidity_2m': 55,
          'cloud_cover': 10,
          'wind_speed_10m': 8,
          'weather_code': 0,
          'is_day': 1,
        },
        'hourly': {
          'time': ['2026-08-19T11:00'],
          'temperature_2m': [22],
          'precipitation_probability': [0],
          'weather_code': [0],
          'is_day': [1],
        },
        'daily': {
          'time': ['2026-08-19'],
          'temperature_2m_min': [20],
          'temperature_2m_max': [30],
          'apparent_temperature_min': [21],
          'apparent_temperature_max': [31],
          'precipitation_probability_max': [0],
          'weather_code': [0],
        },
      };
      response[invalid.section] = <String, dynamic>{
        ...response[invalid.section] as Map<String, dynamic>,
        invalid.key: invalid.value,
      };
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((request) => _serveWeatherResponse(request, response));
      final base = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        geocodingUrl: '$base/search',
        forecastUrl: '$base/forecast',
        now: () => DateTime.utc(2026, 8, 18, 8),
      );
      addTearDown(service.dispose);
      final weather = await service.getWeather('Roma');
      expect(weather.temperature, 20);
      if (invalid.key == 'temperature_2m') {
        expect(weather.hourlyForecast, isEmpty);
        expect(weather.dailyForecast.single.maximumTemperature, 30);
      } else if (invalid.key == 'temperature_2m_min') {
        expect(weather.dailyForecast, isEmpty);
        expect(weather.hourlyForecast.single.temperature, 22);
      } else if (invalid.section == 'hourly') {
        final hour = weather.hourlyForecast.single;
        expect(hour.temperature, 22);
        expect(switch (invalid.key) {
          'relative_humidity_2m' => hour.humidity,
          'cloud_cover' => hour.cloudCover,
          'wind_speed_10m' => hour.windSpeed,
          'wind_gusts_10m' => hour.windGust,
          'precipitation' => hour.precipitationAmount,
          'apparent_temperature' => hour.apparentTemperature,
          _ => fail('Fixture oraria non coperta: ${invalid.key}'),
        }, isNull);
      } else {
        final day = weather.dailyForecast.single;
        expect(day.maximumTemperature, 30);
        expect(switch (invalid.key) {
          'apparent_temperature_min' => day.minimumApparentTemperature,
          'precipitation_sum' => day.precipitationAmount,
          'rain_sum' => day.rainAmount,
          'showers_sum' => day.showersAmount,
          'snowfall_sum' => day.snowfallAmount,
          'wind_speed_10m_max' => day.maximumWindSpeed,
          'wind_gusts_10m_max' => day.maximumWindGust,
          'uv_index_max' => day.uvIndex,
          _ => fail('Fixture giornaliera non coperta: ${invalid.key}'),
        }, isNull);
      }
    });
  }
  test(
    'non ripropone ore passate se il provider non restituisce ore future',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen(
        (request) => _serveWeatherResponse(request, {
          'timezone': 'Europe/Rome',
          'utc_offset_seconds': 7200,
          'current': {
            'time': '2026-08-18T23:45',
            'temperature_2m': 20,
            'relative_humidity_2m': 55,
            'cloud_cover': 10,
            'wind_speed_10m': 8,
            'weather_code': 0,
            'is_day': 0,
          },
          'hourly': {
            'time': ['2026-08-18T22:00', '2026-08-18T23:00'],
            'temperature_2m': [22, 21],
            'precipitation_probability': [0, 0],
            'weather_code': [0, 0],
            'is_day': [0, 0],
          },
        }),
      );
      final base = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        geocodingUrl: '$base/search',
        forecastUrl: '$base/forecast',
        now: () => DateTime.utc(2026, 8, 18, 21, 59),
      );
      addTearDown(service.dispose);
      final weather = await service.getWeather('Roma');
      expect(
        weather.hourlyForecast,
        isEmpty,
        reason: 'Alle 23:59 non devono essere riproposte le ore 22:00 e 23:00.',
      );
    },
  );
  test(
    'non espone umidità impossibile e precipitazioni negative nelle previsioni',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen(
        (request) => _serveWeatherResponse(request, {
          'timezone': 'Europe/Rome',
          'utc_offset_seconds': 7200,
          'current': {
            'time': '2026-08-18T10:00',
            'temperature_2m': 20,
            'relative_humidity_2m': 55,
            'cloud_cover': 10,
            'wind_speed_10m': 8,
            'weather_code': 0,
            'is_day': 1,
          },
          'hourly': {
            'time': ['2026-08-18T11:00'],
            'temperature_2m': [22],
            'relative_humidity_2m': [140],
            'precipitation': [-3],
            'precipitation_probability': [0],
            'weather_code': [0],
            'is_day': [1],
          },
        }),
      );
      final base = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        geocodingUrl: '$base/search',
        forecastUrl: '$base/forecast',
        now: () => DateTime.utc(2026, 8, 18, 8),
      );
      addTearDown(service.dispose);
      WeatherViewModel? weather;
      try {
        weather = await service.getWeather('Roma');
      } on WeatherInvalidResponseException {
        return;
      }
      expect(
        weather.hourlyForecast.every(
          (h) =>
              (h.humidity == null ||
                  (h.humidity! >= 0 && h.humidity! <= 100)) &&
              (h.precipitationAmount == null || h.precipitationAmount! >= 0),
        ),
        isTrue,
        reason: 'Il servizio ha accettato umidità 140% e precipitazioni -3 mm.',
      );
    },
  );
  test('mantiene il fuso IANA nella persistenza della località', () {
    const location = SavedLocation(
      sourceId: 4379545,
      name: 'California',
      country: 'Stati Uniti',
      admin1: 'Missouri',
      countryCode: 'US',
      timezoneId: 'America/Chicago',
      latitude: 38.62753,
      longitude: -92.56658,
      label: 'California, Missouri, Stati Uniti',
      languageCode: 'it',
    );

    final restored = SavedLocation.fromStorage(location.toStorage());

    expect(restored.timezoneId, 'America/Chicago');
    expect(restored.stableKey, location.stableKey);
  });

  test(
    'migra una voce testuale e la traduce tramite il suo ID senza omonimi',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      String? searchLanguage;
      String? searchName;
      String? requestedId;
      String? requestedLanguage;

      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/v1/search') {
          searchLanguage = request.uri.queryParameters['language'];
          searchName = request.uri.queryParameters['name'];
          request.response.write('''
            {"results": [
              {"id": 3173435, "name": "Milano", "latitude": 45.4642,
               "longitude": 9.19, "country_code": "IT", "country": "Italia",
               "admin1": "Lombardia", "feature_code": "PPLA2",
               "timezone": "Europe/Rome"},
              {"id": 4398730, "name": "Milan", "latitude": 40.2,
               "longitude": -93.12, "country_code": "US",
               "country": "Stati Uniti", "admin1": "Missouri",
               "feature_code": "PPL", "timezone": "America/Chicago"}
            ]}
          ''');
        } else if (request.uri.path == '/v1/get') {
          requestedId = request.uri.queryParameters['id'];
          requestedLanguage = request.uri.queryParameters['language'];
          request.response.write('''
            {"id": 3173435, "name": "Milan", "latitude": 45.4642,
             "longitude": 9.19, "country_code": "IT", "country": "Italy",
             "admin1": "Lombardy", "timezone": "Europe/Rome"}
          ''');
        }
        await request.response.close();
      });

      final base = 'http://127.0.0.1:${server.port}/v1';
      final service = WeatherService(
        geocodingUrl: '$base/search',
        geocodingGetUrl: '$base/get',
      )..setLanguageCode('en');
      addTearDown(service.dispose);

      final localized = await service.localizeSavedLocation(
        SavedLocation.legacy('Milano, Lombardia, Italia'),
      );

      expect(searchLanguage, 'it');
      expect(searchName, 'Milano, Lombardia');
      expect(requestedId, '3173435');
      expect(requestedLanguage, 'en');
      expect(localized.sourceId, 3173435);
      expect(localized.label, 'Milan, Lombardy, Italy');
      expect(localized.timezoneId, 'Europe/Rome');
      expect(localized.languageCode, 'en');
    },
  );

  test(
    'localizza in inglese le richieste e i nomi geografici di fallback',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final requestedLanguages = <String?>[];

      server.listen((request) async {
        requestedLanguages.add(request.uri.queryParameters['language']);
        request.response.headers.contentType = ContentType.json;
        request.response.write('''
          {"results": [{
            "id": 3169070,
            "name": "Rome",
            "latitude": 41.9,
            "longitude": 12.5,
            "country_code": "IT",
            "admin1": "Lazio",
            "feature_code": "PPLC",
            "timezone": "Europe/Rome"
          }]}
        ''');
        await request.response.close();
      });

      final service = WeatherService(
        geocodingUrl: 'http://127.0.0.1:${server.port}/v1/search',
      )..setLanguageCode('en');
      addTearDown(service.dispose);

      final suggestions = await service.searchCities('Rome');

      expect(requestedLanguages, ['en', 'it']);
      expect(suggestions.single.country, 'Italy');
      expect(suggestions.single.label, 'Rome, Lazio, Italy');
    },
  );

  test('mostra regione e nome italiano coerenti per Seul', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      request.response.write('''
          {"results": [{
            "id": 1835848,
            "name": "Seul",
            "latitude": 37.566,
            "longitude": 126.9784,
            "country_code": "KR",
            "country": "Corea del Sud",
            "admin1": "Seul",
            "feature_code": "PPLC",
            "timezone": "Asia/Seoul"
          }]}
        ''');
      await request.response.close();
    });

    final service = WeatherService(
      geocodingUrl: 'http://127.0.0.1:${server.port}/search',
    );
    addTearDown(service.dispose);

    final suggestions = await service.searchCities('Seoul');

    expect(suggestions, hasLength(1));
    expect(suggestions.single.name, 'Seul');
    expect(suggestions.single.label, 'Seul, Corea del Sud');
    expect(suggestions.single.timezoneId, 'Asia/Seoul');
  });

  test(
    'aggiunge sempre Groenlandia a Nuuk anche quando il provider omette country',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/search') {
          request.response.write('''
            {"results": [{
              "id": 3421320,
              "name": "Nuuk",
              "latitude": 60.24017,
              "longitude": -44.15815,
              "country_code": "GL",
              "admin1": "Kujalleq",
              "feature_code": "PPL",
              "timezone": "America/Nuuk"
            }]}
          ''');
        } else if (request.uri.path == '/forecast') {
          request.response.headers.set(
            HttpHeaders.dateHeader,
            HttpDate.format(DateTime.utc(2026, 8, 27, 10, 30)),
          );
          request.response.write('''
            {
              "utc_offset_seconds": -3600,
              "timezone": "America/Nuuk",
              "current": {
                "time": "2026-08-27T09:15",
                "temperature_2m": 7,
                "relative_humidity_2m": 89,
                "cloud_cover": 100,
                "wind_speed_10m": 16,
                "weather_code": 53,
                "is_day": 1
              }
            }
          ''');
        } else {
          request.response.write('{"properties": {}}');
        }
        await request.response.close();
      });

      final baseUrl = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        geocodingUrl: '$baseUrl/search',
        forecastUrl: '$baseUrl/forecast',
      );
      addTearDown(service.dispose);

      final suggestions = await service.searchCities('Nuuk');

      expect(suggestions, hasLength(1));
      expect(suggestions.single.country, 'Groenlandia');
      expect(suggestions.single.label, 'Nuuk, Kujalleq, Groenlandia');

      final weather = await service.getWeatherForSuggestion(suggestions.single);
      expect(weather.country, 'Groenlandia');
      expect(weather.locationLabel, 'Nuuk, Kujalleq, Groenlandia');
      expect(weather.savedLocation.country, 'Groenlandia');

      const legacySaved = SavedLocation(
        sourceId: 3421320,
        name: 'Nuuk',
        country: 'Kujalleq',
        admin1: 'Kujalleq',
        countryCode: 'GL',
        timezoneId: 'America/Nuuk',
        latitude: 60.24017,
        longitude: -44.15815,
        label: 'Nuuk, Kujalleq',
        languageCode: 'it',
      );
      final reopened = await service.getWeatherForSavedLocation(legacySaved);
      expect(reopened.locationLabel, 'Nuuk, Kujalleq, Groenlandia');

      service.setLanguageCode('en');
      final englishSuggestions = await service.searchCities('Nuuk');
      expect(englishSuggestions.single.country, 'Greenland');
      expect(englishSuggestions.single.label, 'Nuuk, Kujalleq, Greenland');
    },
  );

  test('non propone località prive di una nazione verificabile', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      request.response.write('''
        {"results": [{
          "id": 999,
          "name": "Località senza nazione",
          "latitude": 10,
          "longitude": 10,
          "country_code": "ZZ",
          "country": "Paese inventato",
          "admin1": "Regione di prova",
          "feature_code": "PPL",
          "timezone": "Etc/UTC"
        }]}
      ''');
      await request.response.close();
    });

    final service = WeatherService(
      geocodingUrl: 'http://127.0.0.1:${server.port}/search',
    );
    addTearDown(service.dispose);

    expect(await service.searchCities('Località'), isEmpty);
  });

  test(
    'autocomplete mondiale completa mil e recupera anche risultati più profondi',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final requestedNames = <String>[];
      final requestedCounts = <String?>[];
      final requestedCountryCodes = <String?>[];

      server.listen((request) async {
        final name = request.uri.queryParameters['name'] ?? '';
        final countryCode = request.uri.queryParameters['countryCode'];
        requestedNames.add(name);
        requestedCounts.add(request.uri.queryParameters['count']);
        requestedCountryCodes.add(countryCode);
        request.response.headers.contentType = ContentType.json;
        final results = countryCode == 'IT'
            ? [
                {
                  'id': 2524155,
                  'name': 'Milazzo',
                  'latitude': 38.2201,
                  'longitude': 15.2402,
                  'country_code': 'IT',
                  'country': 'Italia',
                  'admin1': 'Sicilia',
                  'feature_code': 'PPLA3',
                  'timezone': 'Europe/Rome',
                  'population': 31771,
                },
              ]
            : name == 'mil'
            ? [
                {
                  'id': 1,
                  'name': 'Mil',
                  'latitude': 1.0,
                  'longitude': 1.0,
                  'country_code': 'TR',
                  'country': 'Turchia',
                  'admin1': 'Regione',
                  'feature_code': 'PPL',
                  'timezone': 'Europe/Istanbul',
                },
                {
                  'id': 3173435,
                  'name': 'Milano',
                  'latitude': 45.4642,
                  'longitude': 9.19,
                  'country_code': 'IT',
                  'country': 'Italia',
                  'admin1': 'Lombardia',
                  'feature_code': 'PPLA',
                  'timezone': 'Europe/Rome',
                  'population': 1371498,
                },
                {
                  'id': 5263045,
                  'name': 'Milwaukee',
                  'latitude': 43.0389,
                  'longitude': -87.9065,
                  'country_code': 'US',
                  'country': 'Stati Uniti',
                  'admin1': 'Wisconsin',
                  'feature_code': 'PPLA2',
                  'timezone': 'America/Chicago',
                  'population': 563531,
                },
                {
                  'id': 2642465,
                  'name': 'Milton Keynes',
                  'latitude': 52.0417,
                  'longitude': -0.7558,
                  'country_code': 'GB',
                  'country': 'Regno Unito',
                  'admin1': 'Inghilterra',
                  'feature_code': 'PPLA2',
                  'timezone': 'Europe/London',
                  'population': 256385,
                },
                {
                  'id': 999,
                  'name': 'Newark',
                  'latitude': 40.7357,
                  'longitude': -74.1724,
                  'country_code': 'US',
                  'country': 'Stati Uniti',
                  'admin1': 'New Jersey',
                  'feature_code': 'PPLA2',
                  'timezone': 'America/New_York',
                  'population': 281944,
                },
              ]
            : <Map<String, Object>>[];
        request.response.write(jsonEncode({'results': results}));
        await request.response.close();
      });

      final service = WeatherService(
        geocodingUrl: 'http://127.0.0.1:${server.port}/search',
      )..setSearchCountryCode('IT');
      addTearDown(service.dispose);

      final suggestions = await service.searchCities('mil');
      final names = suggestions.map((suggestion) => suggestion.name).toList();

      expect(requestedNames, everyElement('mil'));
      // Due ricerche iniziali e verifica dei nomi tradotti per i risultati
      // che non corrispondono al prefisso (Newark resta esclusa).
      expect(requestedNames, hasLength(3));
      expect(requestedCountryCodes, contains('IT'));
      expect(requestedCountryCodes, contains(null));
      expect(requestedCounts, everyElement('100'));
      expect(names, containsAll(['Milano', 'Milazzo', 'Milwaukee']));
      expect(names, isNot(contains('Newark')));
      expect(names.indexOf('Milano'), lessThan(names.indexOf('Mil')));
      expect(names.indexOf('Milazzo'), lessThan(names.indexOf('Mil')));
    },
  );

  test(
    'autocomplete mondiale mostra Tirana, ordina per rilevanza e non tronca a cinque',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      server.listen((request) async {
        final name = request.uri.queryParameters['name'];
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'results': name == 'tir'
                ? [
                    _autocompletePlace(
                      id: 365959,
                      name: 'Tir',
                      countryCode: 'SS',
                      timezone: 'Africa/Juba',
                    ),
                    _autocompletePlace(
                      id: 3183875,
                      name: 'Tirana',
                      countryCode: 'AL',
                      timezone: 'Europe/Tirane',
                      featureCode: 'PPLC',
                      population: 600000,
                    ),
                    _autocompletePlace(
                      id: 1254360,
                      name: 'Tirupati',
                      countryCode: 'IN',
                      timezone: 'Asia/Kolkata',
                      population: 250000,
                    ),
                    _autocompletePlace(
                      id: 1254361,
                      name: 'Tirunelveli',
                      countryCode: 'IN',
                      timezone: 'Asia/Kolkata',
                      featureCode: 'PPLA2',
                      population: 400000,
                    ),
                    _autocompletePlace(
                      id: 1215957,
                      name: 'Tirmiz',
                      countryCode: 'UZ',
                      timezone: 'Asia/Samarkand',
                      featureCode: 'PPLA',
                      population: 140000,
                    ),
                    _autocompletePlace(
                      id: 617239,
                      name: 'Tiraspol',
                      countryCode: 'MD',
                      timezone: 'Europe/Chisinau',
                      featureCode: 'PPLA',
                      population: 130000,
                    ),
                    _autocompletePlace(
                      id: 267008,
                      name: 'Tiro',
                      countryCode: 'LB',
                      timezone: 'Asia/Beirut',
                      featureCode: 'PPLA2',
                      population: 60000,
                    ),
                    _autocompletePlace(
                      id: 999999,
                      name: 'Altro nome',
                      countryCode: 'IT',
                      timezone: 'Europe/Rome',
                      population: 900000,
                    ),
                  ]
                : <Map<String, Object?>>[],
          }),
        );
        await request.response.close();
      });

      final service = WeatherService(
        geocodingUrl: 'http://127.0.0.1:${server.port}/search',
      );
      addTearDown(service.dispose);

      final suggestions = await service.searchCities('tir');
      final names = suggestions.map((suggestion) => suggestion.name).toList();

      expect(suggestions.length, greaterThan(5));
      expect(names.first, 'Tirana');
      expect(names, contains('Tir'));
      expect(names, isNot(contains('Altro nome')));
      expect(names.indexOf('Tir'), greaterThan(names.indexOf('Tiro')));
    },
  );

  test(
    'limita a quindici risultati rilevanti e affina le località specifiche',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      server.listen((request) async {
        final name = request.uri.queryParameters['name'];
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'results': name == 'mila'
                ? List.generate(
                    20,
                    (index) => _autocompletePlace(
                      id: 20000 + index,
                      name: 'Milacity ${index + 1}',
                      countryCode: 'IT',
                      timezone: 'Europe/Rome',
                      population: (20 - index) * 1000,
                    ),
                  )
                : name == 'milaz'
                ? [
                    _autocompletePlace(
                      id: 2524155,
                      name: 'Milazzo',
                      countryCode: 'IT',
                      timezone: 'Europe/Rome',
                      featureCode: 'PPLA3',
                      population: 31771,
                    ),
                  ]
                : <Map<String, Object?>>[],
          }),
        );
        await request.response.close();
      });

      final service = WeatherService(
        geocodingUrl: 'http://127.0.0.1:${server.port}/search',
      );
      addTearDown(service.dispose);

      final broadSuggestions = await service.searchCities('mila');
      final refinedSuggestions = await service.searchCities('milaz');

      expect(broadSuggestions, hasLength(15));
      expect(broadSuggestions.first.name, 'Milacity 1');
      expect(broadSuggestions.last.name, 'Milacity 15');
      expect(
        broadSuggestions.map((suggestion) => suggestion.name),
        isNot(contains('Milacity 16')),
      );
      expect(refinedSuggestions.single.name, 'Milazzo');
    },
  );

  test(
    'per Alaska mostra solo località abitate attive con nome pertinente',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        request.response.write('''
          {"results": [
            {"id": 5762321, "name": "Akaska", "latitude": 45.33249,
             "longitude": -100.12068, "country_code": "US",
             "country": "Stati Uniti", "admin1": "Dakota del Sud",
             "feature_code": "PPL", "timezone": "America/Chicago"},
            {"id": 13118056, "name": "Alaska", "latitude": 16.38134,
             "longitude": 120.33676, "country_code": "PH",
             "country": "Filippine", "admin1": "Ilocos",
             "feature_code": "PPL", "timezone": "Asia/Manila"},
            {"id": 8914800, "name": "Alaska", "latitude": 16.55889,
             "longitude": -93.97306, "country_code": "MX",
             "country": "Messico", "admin1": "Chiapas",
             "feature_code": "PPL", "timezone": "America/Mexico_City"},
            {"id": 3925302, "name": "Alasca", "latitude": -13.29722,
             "longitude": -60.37083, "country_code": "BR",
             "country": "Brasile", "admin1": "Rondônia",
             "feature_code": "PPL", "timezone": "America/Porto_Velho"},
            {"id": 5322838, "name": "Alaska", "latitude": 39.4485,
             "longitude": -121.00551, "country_code": "US",
             "country": "Stati Uniti", "admin1": "California",
             "feature_code": "MT", "timezone": "America/Los_Angeles"},
            {"id": 999, "name": "Alaska", "latitude": 60.0,
             "longitude": -150.0, "country_code": "US",
             "country": "Stati Uniti", "admin1": "Alaska",
             "feature_code": "PPLQ", "timezone": "America/Anchorage"}
          ]}
        ''');
        await request.response.close();
      });

      final service = WeatherService(
        geocodingUrl: 'http://127.0.0.1:${server.port}/search',
      );
      addTearDown(service.dispose);

      final suggestions = await service.searchCities('Alaska');

      expect(suggestions, hasLength(2));
      expect(suggestions.map((item) => item.name), everyElement('Alaska'));
      expect(
        suggestions.map((item) => item.label),
        containsAll(['Alaska, Ilocos, Filippine', 'Alaska, Chiapas, Messico']),
      );
    },
  );

  test(
    'disambigua gli omonimi Nayarit senza ripetere righe identiche',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        request.response.write('''
          {"results": [
            {"id": 1, "name": "Nayarit", "latitude": 15.89139,
             "longitude": -92.94889, "country_code": "MX",
             "country": "Messico", "admin1": "Chiapas",
             "admin2": "La Concordia", "feature_code": "PPL",
             "timezone": "America/Mexico_City"},
            {"id": 99, "name": "Nayarit", "latitude": 15.89139,
             "longitude": -92.94889, "country_code": "MX",
             "country": "Messico", "admin1": "Chiapas",
             "admin2": "La Concordia", "feature_code": "PPL",
             "timezone": "America/Mexico_City"},
            {"id": 2, "name": "Nayarit", "latitude": 17.19389,
             "longitude": -92.35833, "country_code": "MX",
             "country": "Messico", "admin1": "Chiapas",
             "admin2": "Yajalón", "feature_code": "PPL",
             "timezone": "America/Mexico_City"},
            {"id": 3, "name": "Nayarit", "latitude": 30.82528,
             "longitude": -112.85139, "country_code": "MX",
             "country": "Messico", "admin1": "Sonora",
             "admin2": "Caborca", "feature_code": "PPL",
             "timezone": "America/Hermosillo"},
            {"id": 4, "name": "Nayarit", "latitude": 16.34139,
             "longitude": -93.38917, "country_code": "MX",
             "country": "Messico", "admin1": "Chiapas",
             "admin2": "Villaflores", "feature_code": "PPL",
             "timezone": "America/Mexico_City"},
            {"id": 5, "name": "Nayarit", "latitude": 31.67795,
             "longitude": -113.30387, "country_code": "MX",
             "country": "Messico", "admin1": "Sonora",
             "admin2": "Puerto Peñasco", "feature_code": "PPL",
             "timezone": "America/Hermosillo"}
          ]}
        ''');
        await request.response.close();
      });

      final service = WeatherService(
        geocodingUrl: 'http://127.0.0.1:${server.port}/search',
      );
      addTearDown(service.dispose);

      final suggestions = await service.searchCities('Nayarit');
      final labels = suggestions.map((item) => item.label).toList();

      expect(suggestions, hasLength(5));
      expect(labels.toSet(), hasLength(labels.length));
      expect(labels.first, 'Nayarit, La Concordia, Chiapas, Messico');
      expect(labels, contains('Nayarit, Caborca, Sonora, Messico'));
    },
  );

  test(
    'usa il fuso IANA di California Missouri e calcola le 23:55 locali',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      String? searchedName;
      String? forecastTimezone;

      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/search') {
          searchedName = request.uri.queryParameters['name'];
          request.response.write('''
            {"results": [{
              "id": 4379545,
              "name": "California",
              "latitude": 38.62753,
              "longitude": -92.56658,
              "country_code": "US",
              "country": "Stati Uniti",
              "admin1": "Missouri",
              "admin2": "Contea di Moniteau",
              "feature_code": "PPL",
              "timezone": "America/Chicago"
            }]}
          ''');
        } else if (request.uri.path == '/forecast') {
          forecastTimezone = request.uri.queryParameters['timezone'];
          request.response.headers.set(
            HttpHeaders.dateHeader,
            HttpDate.format(DateTime.utc(2026, 8, 27, 4, 55)),
          );
          request.response.write('''
            {
              "utc_offset_seconds": -18000,
              "timezone": "America/Chicago",
              "current": {
                "time": "2026-08-26T23:45",
                "temperature_2m": 20.2,
                "relative_humidity_2m": 82,
                "cloud_cover": 5,
                "wind_speed_10m": 7.4,
                "weather_code": 0,
                "is_day": 0
              }
            }
          ''');
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }
        await request.response.close();
      });

      final baseUrl = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        geocodingUrl: '$baseUrl/search',
        forecastUrl: '$baseUrl/forecast',
        // Simula lo stesso errore osservato sul dispositivo: l'istante UTC
        // locale è due ore avanti rispetto all'orario reale del server.
        now: () => DateTime.utc(2026, 8, 27, 6, 55),
        synchronizeClockWithForecast: true,
      );
      addTearDown(service.dispose);

      final weather = await service.getWeather(
        'California, Missouri, Stati Uniti',
      );

      expect(searchedName, 'California, Missouri');
      expect(forecastTimezone, 'America/Chicago');
      expect(weather.savedLocation.timezoneId, 'America/Chicago');
      expect(weather.locationLabel, 'California, Missouri, Stati Uniti');
      expect(weather.utcOffsetSeconds, -18000);
      expect(weather.timezoneLabel, 'America/Chicago · UTC−05:00');
      expect(weather.localDateTime, '26 agosto 2026, 23:55:00');
    },
  );

  test(
    'Buenos Aires usa l’ora UTC del server anche con dispositivo avanti di due ore',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/search') {
          request.response.write('''
            {"results": [{
              "id": 3435910,
              "name": "Buenos Aires",
              "latitude": -34.61315,
              "longitude": -58.37723,
              "country_code": "AR",
              "country": "Argentina",
              "admin1": "Ciudad Autónoma de Buenos Aires",
              "feature_code": "PPLC",
              "timezone": "America/Argentina/Buenos_Aires"
            }]}
          ''');
        } else if (request.uri.path == '/forecast') {
          request.response.headers.set(
            HttpHeaders.dateHeader,
            HttpDate.format(DateTime.utc(2026, 8, 27, 9, 29)),
          );
          request.response.write('''
            {
              "utc_offset_seconds": -10800,
              "timezone": "America/Argentina/Buenos_Aires",
              "current": {
                "time": "2026-08-27T06:15",
                "temperature_2m": 12,
                "relative_humidity_2m": 94,
                "cloud_cover": 100,
                "wind_speed_10m": 13,
                "weather_code": 51,
                "is_day": 1
              }
            }
          ''');
        } else {
          request.response.write('{"properties": {}}');
        }
        await request.response.close();
      });

      final baseUrl = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        geocodingUrl: '$baseUrl/search',
        forecastUrl: '$baseUrl/forecast',
        now: () => DateTime.utc(2026, 8, 27, 11, 29),
        synchronizeClockWithForecast: true,
      );
      addTearDown(service.dispose);

      final weather = await service.getWeather('Buenos Aires');

      expect(
        weather.savedLocation.timezoneId,
        'America/Argentina/Buenos_Aires',
      );
      expect(weather.utcOffsetSeconds, -10800);
      expect(
        weather.timezoneLabel,
        'America/Argentina/Buenos_Aires · UTC−03:00',
      );
      expect(
        (weather.localNow.day, weather.localNow.hour, weather.localNow.minute),
        (27, 6, 29),
      );
      expect(weather.localDateTime, startsWith('27 agosto 2026, 06:29:'));
    },
  );

  test(
    'rifiuta un orario server non valido invece di mostrare un’ora falsa',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        request.response.headers.set(HttpHeaders.dateHeader, 'not-a-date');
        request.response.write('''
        {
          "utc_offset_seconds": -10800,
          "timezone": "America/Argentina/Buenos_Aires",
          "current": {
            "time": "2026-08-27T06:15",
            "temperature_2m": 12,
            "relative_humidity_2m": 94,
            "cloud_cover": 100,
            "wind_speed_10m": 13,
            "weather_code": 51,
            "is_day": 1
          }
        }
      ''');
        await request.response.close();
      });

      final service = WeatherService(
        forecastUrl: 'http://127.0.0.1:${server.port}/forecast',
        now: () => DateTime.utc(2026, 8, 27, 11, 29),
        synchronizeClockWithForecast: true,
      );
      addTearDown(service.dispose);

      await expectLater(
        service.getWeatherForSuggestion(
          const CitySuggestion(
            id: 'buenos-aires',
            name: 'Buenos Aires',
            country: 'Argentina',
            countryCode: 'AR',
            timezoneId: 'America/Argentina/Buenos_Aires',
            latitude: -34.61315,
            longitude: -58.37723,
            label: 'Buenos Aires, Argentina',
          ),
        ),
        throwsA(isA<WeatherInvalidResponseException>()),
      );
    },
  );

  test(
    'supporta fusi globali con mezzora, 45 minuti e linea della data',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      const zones =
          <
            String,
            ({String timezone, int offset, String countryCode, String country})
          >{
            'Kathmandu': (
              timezone: 'Asia/Kathmandu',
              offset: 20700,
              countryCode: 'NP',
              country: 'Nepal',
            ),
            'Chatham': (
              timezone: 'Pacific/Chatham',
              offset: 49500,
              countryCode: 'NZ',
              country: 'Nuova Zelanda',
            ),
            'Kiritimati': (
              timezone: 'Pacific/Kiritimati',
              offset: 50400,
              countryCode: 'KI',
              country: 'Kiribati',
            ),
            'St Johns': (
              timezone: 'America/St_Johns',
              offset: -12600,
              countryCode: 'CA',
              country: 'Canada',
            ),
            'Adelaide': (
              timezone: 'Australia/Adelaide',
              offset: 37800,
              countryCode: 'AU',
              country: 'Australia',
            ),
          };
      final requestedTimezones = <String>[];

      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/search') {
          final name = request.uri.queryParameters['name']!;
          final zone = zones[name]!;
          request.response.write(
            jsonEncode({
              'results': [
                {
                  'id': name.hashCode,
                  'name': name,
                  'latitude': 1.0,
                  'longitude': 1.0,
                  'country_code': zone.countryCode,
                  'country': zone.country,
                  'admin1': 'Regione',
                  'feature_code': 'PPL',
                  'timezone': zone.timezone,
                },
              ],
            }),
          );
        } else if (request.uri.path == '/forecast') {
          final timezone = request.uri.queryParameters['timezone']!;
          requestedTimezones.add(timezone);
          final zone = zones.values.singleWhere(
            (candidate) => candidate.timezone == timezone,
          );
          request.response.headers.set(
            HttpHeaders.dateHeader,
            HttpDate.format(DateTime.utc(2026, 1, 15, 12)),
          );
          request.response.write(
            jsonEncode({
              'utc_offset_seconds': zone.offset,
              'timezone': zone.timezone,
              'current': {
                'time': '2026-01-15T12:00',
                'temperature_2m': 20,
                'relative_humidity_2m': 50,
                'cloud_cover': 0,
                'wind_speed_10m': 5,
                'weather_code': 0,
                'is_day': 1,
              },
            }),
          );
        } else {
          request.response.write('{"properties": {}}');
        }
        await request.response.close();
      });

      final baseUrl = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        geocodingUrl: '$baseUrl/search',
        forecastUrl: '$baseUrl/forecast',
        now: () => DateTime.utc(2026, 1, 15, 14),
        synchronizeClockWithForecast: true,
      );
      addTearDown(service.dispose);

      final kathmandu = await service.getWeather('Kathmandu');
      final chatham = await service.getWeather('Chatham');
      final kiritimati = await service.getWeather('Kiritimati');
      final stJohns = await service.getWeather('St Johns');
      final adelaide = await service.getWeather('Adelaide');

      expect(
        (
          kathmandu.localNow.day,
          kathmandu.localNow.hour,
          kathmandu.localNow.minute,
        ),
        (15, 17, 45),
      );
      expect(
        (chatham.localNow.day, chatham.localNow.hour, chatham.localNow.minute),
        (16, 1, 45),
      );
      expect(
        (
          kiritimati.localNow.day,
          kiritimati.localNow.hour,
          kiritimati.localNow.minute,
        ),
        (16, 2, 0),
      );
      expect(
        (stJohns.localNow.day, stJohns.localNow.hour, stJohns.localNow.minute),
        (15, 8, 30),
      );
      expect(
        (
          adelaide.localNow.day,
          adelaide.localNow.hour,
          adelaide.localNow.minute,
        ),
        (15, 22, 30),
      );
      expect(
        requestedTimezones,
        containsAll(zones.values.map((zone) => zone.timezone)),
      );
    },
  );

  test('distingue la connessione assente', () async {
    final reservedSocket = await ServerSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final port = reservedSocket.port;
    await reservedSocket.close();

    final service = WeatherService(
      geocodingUrl: 'http://127.0.0.1:$port/v1/search',
    );

    await expectLater(
      service.searchCities('Roma'),
      throwsA(isA<WeatherConnectionException>()),
    );
  });

  test('distingue una città non trovata', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      request.response.write('{"results": []}');
      await request.response.close();
    });

    final service = WeatherService(
      geocodingUrl: 'http://127.0.0.1:${server.port}/v1/search',
    );

    await expectLater(
      service.getWeather('Roma'),
      throwsA(isA<WeatherNotFoundException>()),
    );
  });

  test(
    'elimina i duplicati tecnici e distingue località omonime reali',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        request.response.write('''
        {"results": [
          {"id": 3182007, "name": "Bisceglie", "latitude": 41.24264,
           "longitude": 16.50104, "country_code": "IT", "country": "Italia",
           "admin1": "Puglia", "admin2": "Barletta - Andria - Trani",
           "feature_code": "PPL", "timezone": "Europe/Rome"},
          {"id": 3182007, "name": "Bisceglie", "latitude": 41.24264,
           "longitude": 16.50104, "country_code": "IT", "country": "Italia",
           "admin1": "Puglia", "admin2": "Barletta - Andria - Trani",
           "feature_code": "PPL", "timezone": "Europe/Rome"},
          {"id": 8964599, "name": "Bisceglie", "latitude": 40.87613,
           "longitude": 14.77798, "country_code": "IT", "country": "Italia",
           "admin1": "Campania", "admin2": "Provincia di Avellino",
           "feature_code": "PPL", "timezone": "Europe/Rome"},
          {"id": 4398730, "name": "Milan", "latitude": 40.20,
           "longitude": -93.12, "country_code": "US", "country": "Stati Uniti",
           "admin1": "Missouri", "admin2": "Sullivan County",
           "feature_code": "PPL", "timezone": "America/Chicago"}
        ]}
      ''');
        await request.response.close();
      });

      final service = WeatherService(
        geocodingUrl: 'http://127.0.0.1:${server.port}/v1/search',
      );
      addTearDown(service.dispose);

      final suggestions = await service.searchCities('Bisceglie');

      expect(suggestions, hasLength(2));
      expect(suggestions[0].label, 'Bisceglie, Puglia, Italia');
      expect(suggestions[1].label, 'Bisceglie, Campania, Italia');
    },
  );

  test(
    'riapre una località recente completa senza confonderla con un omonimo',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      String? requestedLatitude;

      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;

        if (request.uri.path == '/v1/search') {
          request.response.write('''
          {"results": [
            {"id": 3182007, "name": "Bisceglie", "latitude": 41.24264,
             "longitude": 16.50104, "country_code": "IT", "country": "Italia",
             "admin1": "Puglia", "admin2": "Barletta - Andria - Trani",
             "feature_code": "PPL", "timezone": "Europe/Rome"},
            {"id": 8964599, "name": "Bisceglie", "latitude": 40.87613,
             "longitude": 14.77798, "country_code": "IT", "country": "Italia",
             "admin1": "Campania", "admin2": "Provincia di Avellino",
             "feature_code": "PPL", "timezone": "Europe/Rome"}
          ]}
        ''');
        } else if (request.uri.path == '/v1/forecast') {
          requestedLatitude = request.uri.queryParameters['latitude'];
          request.response.headers.set(
            HttpHeaders.dateHeader,
            HttpDate.format(DateTime.utc(2026, 8, 27, 10)),
          );
          request.response.write('''
          {
            "utc_offset_seconds": 7200,
            "current": {
              "temperature_2m": 24,
              "relative_humidity_2m": 60,
              "cloud_cover": 20,
              "wind_speed_10m": 8,
              "weather_code": 1,
              "is_day": 1
            }
          }
        ''');
        } else {
          request.response.write('{"properties": {}}');
        }
        await request.response.close();
      });

      final baseUrl = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        geocodingUrl: '$baseUrl/v1/search',
        forecastUrl: '$baseUrl/v1/forecast',
      );
      addTearDown(service.dispose);

      final weather = await service.getWeather('Bisceglie, Campania, Italia');

      expect(requestedLatitude, '40.87613');
      expect(weather.locationLabel, 'Bisceglie, Campania, Italia');
    },
  );

  test('distingue un servizio meteo non disponibile', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);

    server.listen((request) async {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await request.response.close();
    });

    final service = WeatherService(
      geocodingUrl: 'http://127.0.0.1:${server.port}/v1/search',
    );

    await expectLater(
      service.searchCities('Roma'),
      throwsA(isA<WeatherServiceException>()),
    );
  });

  test('interpreta le ore future e 7 giorni di previsioni', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    Map<String, String>? forecastQuery;

    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/search') {
        request.response.write(
          jsonEncode({
            'results': [
              {
                'id': 3169070,
                'name': 'Roma',
                'country': 'Italia',
                'admin1': 'Lazio',
                'country_code': 'IT',
                'feature_code': 'PPLC',
                'timezone': 'Europe/Rome',
                'latitude': 41.9,
                'longitude': 12.5,
              },
            ],
          }),
        );
      } else if (request.uri.path == '/forecast') {
        forecastQuery = request.uri.queryParameters;
        final start = DateTime(2026, 8, 18);
        const hourCount = 8 * 24;
        final hours = List.generate(
          hourCount,
          (index) => _isoHour(start.add(Duration(hours: index))),
        );
        final days = List.generate(
          8,
          (index) => _isoDate(start.add(Duration(days: index))),
        );
        request.response.write(
          jsonEncode({
            'utc_offset_seconds': 7200,
            'current': {
              'time': '2026-08-18T10:20',
              'temperature_2m': 28,
              'relative_humidity_2m': 55,
              // Il codice ufficiale deve restare sereno anche se la copertura
              // nuvolosa usata dallo sfondo è elevata.
              'cloud_cover': 90,
              'wind_speed_10m': 8,
              'weather_code': 0,
              'is_day': 1,
            },
            'hourly': {
              'time': hours,
              'temperature_2m': List.generate(
                hourCount,
                (index) => 20 + index / 10,
              ),
              'apparent_temperature': List.generate(
                hourCount,
                (index) => 21 + index / 10,
              ),
              'relative_humidity_2m': List.generate(hourCount, (index) => 60),
              'precipitation_probability': List.generate(
                hourCount,
                (index) => index >= 168
                    ? 70
                    : index == 30
                    ? 20
                    : 0,
              ),
              'precipitation': List.generate(
                hourCount,
                (index) => index >= 168
                    ? 2
                    : index == 30
                    ? 0.4
                    : 0,
              ),
              // Domani c'è un solo possibile rovescio mattutino al 20%,
              // seguito da un pomeriggio prevalentemente poco nuvoloso.
              'weather_code': List.generate(
                hourCount,
                (index) => index >= 168
                    ? 95
                    : index == 30
                    ? 61
                    : index >= 36 && index < 48
                    ? 2
                    : 0,
              ),
              'is_day': List.generate(hourCount, (index) {
                final hour = start.add(Duration(hours: index)).hour;
                return hour >= 6 && hour < 20 ? 1 : 0;
              }),
              'cloud_cover': List.generate(hourCount, (index) => 25),
              'wind_speed_10m': List.generate(hourCount, (index) => 12),
              'wind_gusts_10m': List.generate(hourCount, (index) => 22),
            },
            'daily': {
              'time': days,
              'temperature_2m_min': List.generate(8, (index) => 16 + index),
              'temperature_2m_max': List.generate(8, (index) => 27 + index),
              'temperature_2m_mean': List.generate(8, (index) => 20.5 + index),
              'apparent_temperature_min': List.generate(
                8,
                (index) => 15 + index,
              ),
              'apparent_temperature_max': List.generate(
                8,
                (index) => 29 + index,
              ),
              'precipitation_probability_max': [0, 20, 0, 0, 0, 0, 0, 70],
              'precipitation_sum': [0, 0.4, 0, 0, 0, 0, 0, 48],
              'rain_sum': [0, 0.4, 0, 0, 0, 0, 0, 48],
              'showers_sum': List.filled(8, 0),
              'snowfall_sum': List.filled(8, 0),
              'wind_speed_10m_max': List.generate(8, (index) => 18 + index),
              'wind_gusts_10m_max': List.generate(8, (index) => 28 + index),
              'uv_index_max': List.generate(8, (index) => 6.5),
              'sunrise': List.generate(8, (index) => '${days[index]}T06:20'),
              'sunset': List.generate(8, (index) => '${days[index]}T20:05'),
              // Il codice giornaliero ufficiale conserva l'evento più severo;
              // il riepilogo visivo resta invece la condizione prevalente.
              'weather_code': [61, 80, 2, 3, 61, 80, 2, 95],
            },
          }),
        );
      } else {
        request.response.write('{"properties": {}}');
      }
      await request.response.close();
    });

    final baseUrl = 'http://127.0.0.1:${server.port}';
    var now = DateTime.utc(2026, 8, 18, 8, 20);
    final service = WeatherService(
      geocodingUrl: '$baseUrl/search',
      forecastUrl: '$baseUrl/forecast',
      now: () => now,
    );
    addTearDown(service.dispose);

    final weather = await service.getWeather('Roma');

    expect(forecastQuery?['forecast_days'], '9');
    expect(forecastQuery?['past_days'], '1');
    expect(forecastQuery?['hourly'], contains('precipitation_probability'));
    expect(forecastQuery?['hourly'], contains('relative_humidity_2m'));
    expect(forecastQuery?['hourly'], contains('wind_gusts_10m'));
    expect(forecastQuery?['daily'], contains('temperature_2m_max'));
    expect(forecastQuery?['daily'], contains('temperature_2m_mean'));
    expect(forecastQuery?['daily'], contains('precipitation_sum'));
    expect(forecastQuery?['daily'], contains('sunrise'));
    expect(weather.hourlyForecast.length, greaterThanOrEqualTo(24));
    expect(weather.hourlyForecast.first.timeLabel, '11:00');
    expect(weather.hourlyForecast.first.apparentTemperature, 22);
    expect(weather.hourlyForecast.first.humidity, 60);
    expect(weather.hourlyForecast.first.windGust, 22);
    expect(
      weather.hourlyForecast[23].localDateTime,
      DateTime.utc(2026, 8, 19, 10),
    );
    expect(weather.weatherCode, 0);
    expect(weather.description, 'Sereno');
    expect(weather.sunRise, '2026-08-18T06:20');
    expect(weather.sunSet, '2026-08-18T20:05');
    expect(weather.sunRiseLabel, '06:20');
    expect(weather.sunSetLabel, '20:05');
    expect(weather.dailyForecast, hasLength(7));
    expect(weather.yesterdayMeanTemperature, isNull);
    expect(weather.todayMeanTemperature, 20.5);
    expect(weather.tomorrowMeanTemperature, 21.5);
    expect(
      weather.dailyForecast.map((item) => item.dayLabel),
      isNot(contains('Oggi')),
    );
    expect(weather.dailyForecast.first.dayLabel, 'Mercoledì');
    expect(weather.dailyForecast.last.dayLabel, 'Martedì');

    final tomorrow = weather.dailyForecast.first;
    expect(tomorrow.precipitationProbability, 20);
    // L'evento giornaliero più severo è un rovescio isolato, mentre il
    // riepilogo mostra la condizione realmente più frequente nelle 24 ore.
    expect(tomorrow.description, 'Parzialmente nuvoloso');
    expect(tomorrow.iconUrl, contains('/116.png'));
    expect(tomorrow.morningForecast?.label, 'Mattina');
    expect(tomorrow.morningForecast?.timeRangeLabel, '06–12');
    expect(tomorrow.morningForecast?.description, 'Sereno');
    expect(tomorrow.morningForecast?.precipitationProbability, 20);
    expect(
      tomorrow.morningForecast?.iconUrl,
      'assets/weather_icons/day/113.png',
    );
    expect(tomorrow.eveningForecast?.label, 'Sera');
    expect(tomorrow.eveningForecast?.timeRangeLabel, '18–24');
    expect(tomorrow.eveningForecast?.description, 'Parzialmente nuvoloso');
    expect(tomorrow.eveningForecast?.precipitationProbability, 0);
    expect(
      tomorrow.eveningForecast?.iconUrl,
      'assets/weather_icons/night/116.png',
    );
    expect(tomorrow.minimumApparentTemperature, 16);
    expect(tomorrow.maximumApparentTemperature, 30);
    expect(tomorrow.precipitationAmount, 0.4);
    expect(tomorrow.maximumWindSpeed, 19);
    expect(tomorrow.maximumWindGust, 29);
    expect(tomorrow.uvIndex, 6.5);
    expect(tomorrow.sunriseLabel, '06:20');
    expect(tomorrow.sunsetLabel, '20:05');
    expect(tomorrow.hourlyForecast, hasLength(24));
    expect(weather.dailyForecast.last.description, 'Temporale');

    now = DateTime.utc(2026, 8, 18, 9);
    final atNextHour = service.refreshLiveFields(weather);
    expect(atNextHour.hourlyForecast.first.timeLabel, '12:00');
    expect(atNextHour.hourlyForecast[23].timeLabel, '11:00');
  });

  test(
    'il refresh leggero aggiorna correnti e nuovo offset del fuso',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final forecastQueries = <Map<String, String>>[];

      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/search') {
          request.response.write(
            jsonEncode({
              'results': [
                {
                  'id': 3169070,
                  'name': 'Roma',
                  'country': 'Italia',
                  'country_code': 'IT',
                  'admin1': 'Lazio',
                  'feature_code': 'PPLC',
                  'timezone': 'Europe/Rome',
                  'latitude': 41.9,
                  'longitude': 12.5,
                },
              ],
            }),
          );
        } else if (request.uri.path == '/forecast') {
          forecastQueries.add(request.uri.queryParameters);
          final isLightweight = !request.uri.queryParameters.containsKey(
            'hourly',
          );
          request.response.write(
            jsonEncode({
              'utc_offset_seconds': isLightweight ? 3600 : 7200,
              'timezone': 'Europe/Rome',
              'current': {
                'time': isLightweight ? '2026-08-25T18:15' : '2026-08-25T18:00',
                'temperature_2m': isLightweight ? 19.6 : 24.2,
                'relative_humidity_2m': isLightweight ? 77 : 55,
                'cloud_cover': isLightweight ? 86 : 10,
                'wind_speed_10m': isLightweight ? 13.8 : 8.2,
                'weather_code': isLightweight ? 61 : 0,
                'is_day': 1,
              },
              if (!isLightweight)
                'hourly': {
                  'time': ['2026-08-25T19:00'],
                  'temperature_2m': [23],
                  'precipitation_probability': [0],
                  'weather_code': [0],
                  'is_day': [1],
                },
            }),
          );
        } else {
          request.response.write('{"properties": {}}');
        }
        await request.response.close();
      });

      final baseUrl = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        geocodingUrl: '$baseUrl/search',
        forecastUrl: '$baseUrl/forecast',
        now: () => DateTime.utc(2026, 8, 25, 16, 20),
      );
      addTearDown(service.dispose);

      final initial = await service.getWeather('Roma');
      final updated = await service.getCurrentWeatherForSavedLocation(
        initial.savedLocation,
        initial,
      );

      expect(forecastQueries, hasLength(2));
      expect(forecastQueries.last['forecast_days'], '1');
      expect(
        forecastQueries,
        everyElement(containsPair('timezone', 'Europe/Rome')),
      );
      expect(forecastQueries.last, isNot(contains('hourly')));
      expect(forecastQueries.last, isNot(contains('daily')));
      expect(
        forecastQueries,
        everyElement(containsPair('temperature_unit', 'celsius')),
      );
      expect(
        forecastQueries,
        everyElement(containsPair('wind_speed_unit', 'kmh')),
      );
      expect(
        forecastQueries,
        everyElement(containsPair('precipitation_unit', 'mm')),
      );
      expect(forecastQueries.last['current'], contains('apparent_temperature'));
      expect(
        forecastQueries.last['current'],
        contains('precipitation_probability'),
      );
      expect(forecastQueries.last['current'], contains('pressure_msl'));
      expect(forecastQueries.last['current'], contains('visibility'));
      expect(updated.temperature, 20);
      expect(updated.humidity, 77);
      expect(updated.cloudCover, 86);
      expect(updated.windSpeed, 14);
      expect(updated.weatherCode, 61);
      expect(updated.description, 'Pioggia debole');
      expect(updated.utcOffsetSeconds, 3600);
      expect(updated.localDateTime, '25 agosto 2026, 17:20:00');
      expect(updated.hourlyForecast, hasLength(1));
      expect(updated.dailyForecast, same(initial.dailyForecast));
      expect(updated.updatedAtLabel, contains('18:15'));
    },
  );

  test(
    'il refresh leggero cancella i valori facoltativi non più disponibili',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      var requestCount = 0;
      server.listen((request) async {
        requestCount++;
        final initial = requestCount == 1;
        await _serveWeatherResponse(request, {
          'timezone': 'Europe/Rome',
          'utc_offset_seconds': 7200,
          'current': {
            'time': initial ? '2026-09-08T09:00' : '2026-09-08T09:15',
            'temperature_2m': initial ? 25 : 26,
            'wind_speed_10m': 8,
            'relative_humidity_2m': 50,
            'cloud_cover': 10,
            'weather_code': 0,
            'is_day': 1,
            'apparent_temperature': initial ? 28 : null,
            'precipitation_probability': initial ? 65 : null,
            'precipitation': initial ? 2.4 : null,
            'rain': initial ? 1.4 : null,
            'showers': initial ? 1.0 : null,
            'snowfall': initial ? 0.2 : null,
            'pressure_msl': initial ? 1012 : null,
            'wind_gusts_10m': initial ? 20 : null,
            'wind_direction_10m': initial ? 180 : null,
            'visibility': initial ? 12000 : null,
          },
        });
      });
      final service = WeatherService(
        forecastUrl: 'http://127.0.0.1:${server.port}/forecast',
        now: () => DateTime.utc(2026, 9, 8, 7, 15),
      );
      addTearDown(service.dispose);

      final initial = await service.getWeatherForCoordinates(
        latitude: 41.9,
        longitude: 12.5,
        name: 'Roma',
        countryCode: 'IT',
      );
      final refreshed = await service.getCurrentWeatherForSavedLocation(
        initial.savedLocation,
        initial,
      );

      expect(refreshed.temperature, 26);
      expect(refreshed.updatedAtLabel, contains('09:15'));
      expect(refreshed.apparentTemperature, isNull);
      expect(refreshed.precipitationProbability, isNull);
      expect(refreshed.precipitationAmount, isNull);
      expect(refreshed.rainAmount, isNull);
      expect(refreshed.showersAmount, isNull);
      expect(refreshed.snowfallAmount, isNull);
      expect(refreshed.pressure, isNull);
      expect(refreshed.windGust, isNull);
      expect(refreshed.windDirection, isNull);
      expect(refreshed.visibility, isNull);
      expect(refreshed.hourlyForecast, initial.hourlyForecast);
      expect(refreshed.dailyForecast, initial.dailyForecast);
    },
  );

  test(
    'interpreta gli orari civili del provider senza il fuso del dispositivo',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen(
        (request) => _serveWeatherResponse(request, {
          'timezone': 'Asia/Tokyo',
          'utc_offset_seconds': 32400,
          'current': {
            'time': '2027-03-27T23:00',
            'temperature_2m': 12,
            'wind_speed_10m': 8,
            'relative_humidity_2m': 50,
            'cloud_cover': 10,
            'weather_code': 0,
            'is_day': 0,
          },
          'hourly': {
            'time': [
              '2027-03-28T01:00',
              '2027-03-28T02:00',
              '2027-03-28T03:00',
            ],
            'temperature_2m': [12, 11, 10],
            'precipitation_probability': [0, 0, 0],
            'weather_code': [0, 0, 0],
            'is_day': [0, 0, 0],
          },
        }),
      );
      final service = WeatherService(
        forecastUrl: 'http://127.0.0.1:${server.port}/forecast',
        now: () => DateTime.utc(2027, 3, 27, 14),
      );
      addTearDown(service.dispose);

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
      expect(
        weather.hourlyForecast,
        everyElement(
          isA<HourlyForecast>().having(
            (hour) => hour.localDateTime.isUtc,
            'civil time uses a timezone-independent representation',
            isTrue,
          ),
        ),
      );
    },
  );

  test(
    'rifiuta dati correnti obbligatori mancanti invece di mostrare zero',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen(
        (request) => _serveWeatherResponse(request, {
          'utc_offset_seconds': 0,
          'current': {
            'time': '2026-08-18T08:00',
            'temperature_2m': null,
            'relative_humidity_2m': 55,
            'cloud_cover': 10,
            'wind_speed_10m': 8,
            'weather_code': 0,
            'is_day': 1,
          },
        }),
      );
      final baseUrl = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        geocodingUrl: '$baseUrl/search',
        forecastUrl: '$baseUrl/forecast',
      );
      addTearDown(service.dispose);

      await expectLater(
        service.getWeather('Roma'),
        throwsA(isA<WeatherInvalidResponseException>()),
      );
    },
  );

  test(
    'rifiuta percentuali fuori intervallo invece di inventare un limite',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen(
        (request) => _serveWeatherResponse(request, {
          'utc_offset_seconds': 0,
          'current': {
            'time': '2026-08-18T08:00',
            'temperature_2m': 20,
            'relative_humidity_2m': 55,
            'cloud_cover': 10,
            'wind_speed_10m': 8,
            'weather_code': 0,
            'is_day': 1,
          },
          'hourly': {
            'time': ['2026-08-18T09:00'],
            'temperature_2m': [20],
            'precipitation_probability': [103],
            'weather_code': [0],
            'is_day': [1],
          },
        }),
      );
      final baseUrl = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        geocodingUrl: '$baseUrl/search',
        forecastUrl: '$baseUrl/forecast',
        now: () => DateTime.utc(2026, 8, 18, 8),
      );
      addTearDown(service.dispose);

      final weather = await service.getWeather('Roma');
      expect(weather.temperature, 20);
      expect(weather.hourlyForecast, isEmpty);
    },
  );

  test('mantiene allineate le serie orarie quando un valore è null', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen(
      (request) => _serveWeatherResponse(request, {
        'utc_offset_seconds': 0,
        'current': {
          'time': '2026-08-18T08:00',
          'temperature_2m': 20,
          'relative_humidity_2m': 55,
          'cloud_cover': 10,
          'wind_speed_10m': 8,
          'weather_code': 0,
          'is_day': 1,
        },
        'hourly': {
          'time': ['2026-08-18T09:00', '2026-08-18T10:00', '2026-08-18T11:00'],
          'temperature_2m': [10, null, 30],
          'precipitation_probability': [0, 50, 100],
          'weather_code': [0, 61, 95],
          'is_day': [1, 1, 1],
        },
      }),
    );
    final baseUrl = 'http://127.0.0.1:${server.port}';
    final service = WeatherService(
      geocodingUrl: '$baseUrl/search',
      forecastUrl: '$baseUrl/forecast',
      now: () => DateTime.utc(2026, 8, 18, 8),
    );
    addTearDown(service.dispose);

    final weather = await service.getWeather('Roma');

    expect(weather.hourlyForecast.map((item) => item.temperature), [10, 30]);
    expect(
      weather.hourlyForecast.map((item) => item.precipitationProbability),
      [0, 100],
    );
    expect(weather.hourlyForecast.last.description, 'Temporale');
  });

  test('richiede e conserva unità imperiali esplicite', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    Map<String, String>? forecastQuery;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      forecastQuery = request.uri.queryParameters;
      request.response.write(
        jsonEncode({
          'utc_offset_seconds': 7200,
          'timezone': 'Europe/Rome',
          'current_units': {
            'temperature_2m': '°F',
            'wind_speed_10m': 'mph',
            'precipitation': 'inch',
            'visibility': 'ft',
          },
          'current': {
            'time': '2026-08-29T12:00',
            'temperature_2m': 78.8,
            'relative_humidity_2m': 55,
            'cloud_cover': 10,
            'wind_speed_10m': 6.2,
            'visibility': 39370.079,
            'weather_code': 0,
            'is_day': 1,
          },
        }),
      );
      await request.response.close();
    });
    final service = WeatherService(
      forecastUrl: 'http://127.0.0.1:${server.port}/forecast',
      now: () => DateTime.utc(2026, 8, 29, 10),
    )..setUnitSystem(WeatherUnitSystem.imperial);
    addTearDown(service.dispose);

    final weather = await service.getWeatherForCoordinates(
      latitude: 41.9,
      longitude: 12.5,
      name: 'Roma',
      country: 'Italia',
      countryCode: 'IT',
      admin1: 'Lazio',
    );

    expect(forecastQuery?['temperature_unit'], 'fahrenheit');
    expect(forecastQuery?['wind_speed_unit'], 'mph');
    expect(forecastQuery?['precipitation_unit'], 'inch');
    expect(weather.temperature, 79);
    expect(weather.temperatureUnit, '°F');
    expect(weather.windSpeedUnit, 'mph');
    expect(weather.precipitationUnit, 'in');
    expect(weather.visibility, 12000);
    expect(weather.visibilityUnit, 'm');
    expect(weather.savedLocation.timezoneId, 'Europe/Rome');
  });

  test('rifiuta un aggiornamento parziale con unità non omogenee', () async {
    final service = WeatherService()..setUnitSystem(WeatherUnitSystem.imperial);
    addTearDown(service.dispose);
    final metricWeather = WeatherViewModel(
      city: 'Roma',
      country: 'Italia',
      locationLabel: 'Roma, Italia',
      savedLocation: const SavedLocation(
        name: 'Roma',
        country: 'Italia',
        latitude: 41.9,
        longitude: 12.5,
        label: 'Roma, Italia',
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
      localNow: DateTime(2026, 8, 29, 12),
      localDateTime: '29 agosto 2026, 12:00',
      updatedAtLabel: '29 agosto 2026, alle 12:00',
    );

    await expectLater(
      service.getCurrentWeatherForSavedLocation(
        metricWeather.savedLocation,
        metricWeather,
      ),
      throwsA(isA<WeatherInvalidResponseException>()),
    );
  });

  test(
    'aggiunge qualità dell aria e pollini senza alterare il meteo',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      Map<String, String>? airQuery;
      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/search') {
          request.response.write(
            jsonEncode({
              'results': [
                {
                  'id': 3169070,
                  'name': 'Roma',
                  'latitude': 41.9,
                  'longitude': 12.5,
                  'country_code': 'IT',
                  'admin1': 'Lazio',
                  'feature_code': 'PPLC',
                  'timezone': 'Europe/Rome',
                },
              ],
            }),
          );
        } else if (request.uri.path == '/forecast') {
          request.response.write(
            jsonEncode({
              'utc_offset_seconds': 7200,
              'timezone': 'Europe/Rome',
              'current': {
                'time': '2026-08-29T12:00',
                'temperature_2m': 26,
                'relative_humidity_2m': 55,
                'cloud_cover': 10,
                'wind_speed_10m': 8,
                'weather_code': 0,
                'is_day': 1,
              },
            }),
          );
        } else {
          airQuery = request.uri.queryParameters;
          request.response.write(
            jsonEncode({
              'current': {
                'time': '2026-08-29T12:00',
                'european_aqi': 32,
                'us_aqi': 41,
                'pm2_5': 7.4,
                'pm10': 15.2,
                'uv_index': 5.1,
                'grass_pollen': 12.5,
                'olive_pollen': 3,
              },
            }),
          );
        }
        await request.response.close();
      });
      final baseUrl = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        geocodingUrl: '$baseUrl/search',
        forecastUrl: '$baseUrl/forecast',
        airQualityUrl: '$baseUrl/air-quality',
        now: () => DateTime.utc(2026, 8, 29, 10),
      );
      addTearDown(service.dispose);

      final weather = await service.getWeather('Roma');
      final air = await service.getAirQualityForSavedLocation(
        weather.savedLocation,
      );

      expect(airQuery?['current'], contains('european_aqi'));
      expect(airQuery?['current'], contains('grass_pollen'));
      expect(air.status, AirQualityStatus.available);
      expect(air.summary?.europeanAqi, 32);
      expect(air.summary?.pm25, 7.4);
      expect(air.summary?.grassPollen, 12.5);
      expect(air.summary?.hasPollenData, isTrue);
    },
  );

  test('non mostra valori ambientali fisicamente impossibili', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/search') {
        request.response.write(
          jsonEncode({
            'results': [
              {
                'id': 3169070,
                'name': 'Roma',
                'latitude': 41.9,
                'longitude': 12.5,
                'country_code': 'IT',
                'admin1': 'Lazio',
                'feature_code': 'PPLC',
                'timezone': 'Europe/Rome',
              },
            ],
          }),
        );
      } else if (request.uri.path == '/forecast') {
        request.response.write(
          jsonEncode({
            'utc_offset_seconds': 7200,
            'timezone': 'Europe/Rome',
            'current': {
              'time': '2026-08-31T12:00',
              'temperature_2m': 26,
              'relative_humidity_2m': 55,
              'cloud_cover': 10,
              'wind_speed_10m': 8,
              'weather_code': 0,
              'is_day': 1,
            },
          }),
        );
      } else {
        request.response.write(
          jsonEncode({
            'current': {
              'time': '2026-08-31T12:00',
              'european_aqi': 32,
              'pm2_5': -4,
              'grass_pollen': 12.5,
            },
          }),
        );
      }
      await request.response.close();
    });
    final baseUrl = 'http://127.0.0.1:${server.port}';
    final service = WeatherService(
      geocodingUrl: '$baseUrl/search',
      forecastUrl: '$baseUrl/forecast',
      airQualityUrl: '$baseUrl/air-quality',
      now: () => DateTime.utc(2026, 8, 31, 10),
    );
    addTearDown(service.dispose);

    final weather = await service.getWeather('Roma');
    final air = await service.getAirQualityForSavedLocation(
      weather.savedLocation,
    );

    expect(weather.temperature, 26);
    expect(air.status, AirQualityStatus.available);
    expect(air.summary?.europeanAqi, 32);
    expect(air.summary?.pm25, isNull);
    expect(air.summary?.grassPollen, 12.5);
  });
}

Map<String, Object?> _autocompletePlace({
  required int id,
  required String name,
  required String countryCode,
  required String timezone,
  String featureCode = 'PPL',
  int? population,
}) => {
  'id': id,
  'name': name,
  'latitude': (id % 80).toDouble(),
  'longitude': (id % 170).toDouble(),
  'country_code': countryCode,
  'admin1': 'Regione',
  'feature_code': featureCode,
  'timezone': timezone,
  if (population != null) 'population': population,
};

Future<void> _serveWeatherResponse(
  HttpRequest request,
  Map<String, dynamic> forecast,
) async {
  request.response.headers.contentType = ContentType.json;
  if (request.uri.path == '/search') {
    request.response.write(
      jsonEncode({
        'results': [
          {
            'id': 3169070,
            'name': 'Roma',
            'latitude': 41.9,
            'longitude': 12.5,
            'country': 'Italia',
            'country_code': 'IT',
            'admin1': 'Lazio',
            'feature_code': 'PPLC',
            'timezone': 'Europe/Rome',
          },
        ],
      }),
    );
  } else if (request.uri.path == '/forecast') {
    request.response.write(jsonEncode(forecast));
  } else {
    request.response.write('{"properties": {}}');
  }
  await request.response.close();
}

String _isoHour(DateTime value) =>
    '${value.year}-${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}T'
    '${value.hour.toString().padLeft(2, '0')}:00';

String _isoDate(DateTime value) =>
    '${value.year}-${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
