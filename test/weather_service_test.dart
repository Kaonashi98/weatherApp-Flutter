import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/services/weather_service.dart';

void main() {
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
}
