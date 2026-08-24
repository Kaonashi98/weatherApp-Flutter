import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/weather_service.dart';

void main() {
  test(
    'migra una voce testuale e la traduce tramite il suo ID senza omonimi',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      String? searchLanguage;
      String? requestedId;
      String? requestedLanguage;

      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/v1/search') {
          searchLanguage = request.uri.queryParameters['language'];
          request.response.write('''
            {"results": [
              {"id": 3173435, "name": "Milano", "latitude": 45.4642,
               "longitude": 9.19, "country_code": "IT", "country": "Italia",
               "admin1": "Lombardia"},
              {"id": 4398730, "name": "Milan", "latitude": 40.2,
               "longitude": -93.12, "country_code": "US",
               "country": "Stati Uniti", "admin1": "Missouri"}
            ]}
          ''');
        } else if (request.uri.path == '/v1/get') {
          requestedId = request.uri.queryParameters['id'];
          requestedLanguage = request.uri.queryParameters['language'];
          request.response.write('''
            {"id": 3173435, "name": "Milan", "latitude": 45.4642,
             "longitude": 9.19, "country_code": "IT", "country": "Italy",
             "admin1": "Lombardy"}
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
      expect(requestedId, '3173435');
      expect(requestedLanguage, 'en');
      expect(localized.sourceId, 3173435);
      expect(localized.label, 'Milan, Lombardy, Italy');
      expect(localized.languageCode, 'en');
    },
  );

  test(
    'localizza in inglese le richieste e i nomi geografici di fallback',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      String? requestedLanguage;

      server.listen((request) async {
        requestedLanguage = request.uri.queryParameters['language'];
        request.response.headers.contentType = ContentType.json;
        request.response.write('''
          {"results": [{
            "id": 3169070,
            "name": "Rome",
            "latitude": 41.9,
            "longitude": 12.5,
            "country_code": "IT",
            "admin1": "Lazio"
          }]}
        ''');
        await request.response.close();
      });

      final service = WeatherService(
        geocodingUrl: 'http://127.0.0.1:${server.port}/v1/search',
      )..setLanguageCode('en');
      addTearDown(service.dispose);

      final suggestions = await service.searchCities('Rome');

      expect(requestedLanguage, 'en');
      expect(suggestions.single.country, 'Italy');
      expect(suggestions.single.label, 'Rome, Lazio, Italy');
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
           "admin1": "Puglia", "admin2": "Barletta - Andria - Trani"},
          {"id": 3182007, "name": "Bisceglie", "latitude": 41.24264,
           "longitude": 16.50104, "country_code": "IT", "country": "Italia",
           "admin1": "Puglia", "admin2": "Barletta - Andria - Trani"},
          {"id": 8964599, "name": "Bisceglie", "latitude": 40.87613,
           "longitude": 14.77798, "country_code": "IT", "country": "Italia",
           "admin1": "Campania", "admin2": "Provincia di Avellino"},
          {"id": 4398730, "name": "Milan", "latitude": 40.20,
           "longitude": -93.12, "country_code": "US", "country": "Stati Uniti",
           "admin1": "Missouri", "admin2": "Sullivan County"}
        ]}
      ''');
        await request.response.close();
      });

      final service = WeatherService(
        geocodingUrl: 'http://127.0.0.1:${server.port}/v1/search',
      );
      addTearDown(service.dispose);

      final suggestions = await service.searchCities('Bisceglie');

      expect(suggestions, hasLength(3));
      expect(suggestions[0].label, 'Bisceglie, Puglia, Italia');
      expect(suggestions[1].label, 'Bisceglie, Campania, Italia');
      expect(suggestions[2].label, 'Milan, Missouri, Stati Uniti');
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
             "admin1": "Puglia", "admin2": "Barletta - Andria - Trani"},
            {"id": 8964599, "name": "Bisceglie", "latitude": 40.87613,
             "longitude": 14.77798, "country_code": "IT", "country": "Italia",
             "admin1": "Campania", "admin2": "Provincia di Avellino"}
          ]}
        ''');
        } else if (request.uri.path == '/v1/forecast') {
          requestedLatitude = request.uri.queryParameters['latitude'];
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
        astronomyUrl: '$baseUrl/astronomy',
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

  test('interpreta 24 ore e 7 giorni di previsioni', () async {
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
                'name': 'Roma',
                'country': 'Italia',
                'admin1': 'Lazio',
                'country_code': 'IT',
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
      astronomyUrl: '$baseUrl/astronomy',
      now: () => now,
    );
    addTearDown(service.dispose);

    final weather = await service.getWeather('Roma');

    expect(forecastQuery?['forecast_days'], '8');
    expect(forecastQuery?['hourly'], contains('precipitation_probability'));
    expect(forecastQuery?['hourly'], contains('relative_humidity_2m'));
    expect(forecastQuery?['hourly'], contains('wind_gusts_10m'));
    expect(forecastQuery?['daily'], contains('temperature_2m_max'));
    expect(forecastQuery?['daily'], contains('precipitation_sum'));
    expect(forecastQuery?['daily'], contains('sunrise'));
    expect(weather.hourlyForecast.length, greaterThanOrEqualTo(24));
    expect(weather.hourlyForecast.first.timeLabel, '11:00');
    expect(weather.hourlyForecast.first.apparentTemperature, 22);
    expect(weather.hourlyForecast.first.humidity, 60);
    expect(weather.hourlyForecast.first.windGust, 22);
    expect(weather.hourlyForecast[23].localDateTime, DateTime(2026, 8, 19, 10));
    expect(weather.weatherCode, 0);
    expect(weather.description, 'Sereno');
    expect(weather.sunRise, '2026-08-18T06:20');
    expect(weather.sunSet, '2026-08-18T20:05');
    expect(weather.sunRiseLabel, '06:20');
    expect(weather.sunSetLabel, '20:05');
    expect(weather.dailyForecast, hasLength(7));
    expect(
      weather.dailyForecast.map((item) => item.dayLabel),
      isNot(contains('Oggi')),
    );
    expect(weather.dailyForecast.first.dayLabel, 'Mercoledì');
    expect(weather.dailyForecast.last.dayLabel, 'Martedì');

    final tomorrow = weather.dailyForecast.first;
    expect(tomorrow.precipitationProbability, 20);
    expect(tomorrow.description, 'Parzialmente nuvoloso');
    expect(tomorrow.iconUrl, contains('/116.png'));
    expect(tomorrow.eventDescription, 'Rovesci deboli');
    expect(tomorrow.eventProbability, 20);
    expect(tomorrow.morningForecast?.label, 'Mattina');
    expect(tomorrow.morningForecast?.timeRangeLabel, '06–12');
    expect(tomorrow.morningForecast?.description, 'Sereno');
    expect(tomorrow.morningForecast?.precipitationProbability, 20);
    expect(tomorrow.morningForecast?.eventDescription, 'Pioggia debole');
    expect(tomorrow.morningForecast?.eventProbability, 20);
    expect(
      tomorrow.morningForecast?.iconUrl,
      'assets/weather_icons/day/113.png',
    );
    expect(tomorrow.eveningForecast?.label, 'Sera');
    expect(tomorrow.eveningForecast?.timeRangeLabel, '18–24');
    expect(tomorrow.eveningForecast?.description, 'Parzialmente nuvoloso');
    expect(tomorrow.eveningForecast?.precipitationProbability, 0);
    expect(tomorrow.eveningForecast?.eventDescription, isNull);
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
        astronomyUrl: '$baseUrl/astronomy',
      );
      addTearDown(service.dispose);

      expect(
        service.getWeather('Roma'),
        throwsA(isA<WeatherInvalidResponseException>()),
      );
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
      astronomyUrl: '$baseUrl/astronomy',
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
}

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
