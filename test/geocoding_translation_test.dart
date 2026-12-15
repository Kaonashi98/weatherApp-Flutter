import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/services/weather_service.dart';

void main() {
  late HttpServer server;
  late WeatherService service;
  late List<String?> languages;
  String? failedLanguage;
  bool mismatchedCoordinates = false;
  bool omitEnglishCapital = false;
  String? forecastLatitude;

  setUp(() async {
    languages = [];
    failedLanguage = null;
    mismatchedCoordinates = false;
    omitEnglishCapital = false;
    forecastLatitude = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/search') {
        final language = request.uri.queryParameters['language'];
        languages.add(language);
        if (language == failedLanguage) {
          request.response.statusCode = HttpStatus.serviceUnavailable;
        } else {
          request.response.write(
            jsonEncode({
              'results': [
                if (!(language == 'en' && omitEnglishCapital))
                  {
                    'id': 1185241,
                    'name': language == 'it' ? 'Dacca' : 'Dhaka',
                    'country_code': 'BD',
                    'latitude': language == 'en' && mismatchedCoordinates
                        ? 22.0
                        : 23.7104,
                    'longitude': 90.40744,
                    'timezone': 'Asia/Dhaka',
                    'feature_code': 'PPLC',
                    'population': 10356500,
                  },
                {
                  'id': 1273043,
                  'name': 'Dhaka',
                  'country_code': 'IN',
                  'latitude': 26.6748,
                  'longitude': 85.16698,
                  'timezone': 'Asia/Kolkata',
                  'feature_code': 'PPL',
                  'population': 42063,
                },
                {
                  'id': 9,
                  'name': 'Dhaka Airport',
                  'country_code': 'BD',
                  'latitude': 23.85,
                  'longitude': 90.4,
                  'timezone': 'Asia/Dhaka',
                  'feature_code': 'AIRP',
                },
                {
                  'id': 10,
                  'name': 'Akaska',
                  'country_code': 'US',
                  'latitude': 45.33,
                  'longitude': -100.12,
                  'timezone': 'America/Chicago',
                  'feature_code': 'PPL',
                },
              ],
            }),
          );
        }
      } else if (request.uri.path == '/get') {
        request.response.write(
          jsonEncode({
            'id': 1185241,
            'name': request.uri.queryParameters['language'] == 'it'
                ? 'Dacca'
                : 'Dhaka',
            'country_code': 'BD',
            'latitude': 23.7104,
            'longitude': 90.40744,
            'timezone': 'Asia/Dhaka',
            'feature_code': 'PPLC',
            'population': 10356500,
          }),
        );
      } else {
        forecastLatitude = request.uri.queryParameters['latitude'];
        request.response.write(
          jsonEncode({
            'timezone': 'Asia/Dhaka',
            'utc_offset_seconds': 21600,
            'current': {
              'time': '2026-09-07T23:00',
              'temperature_2m': 27,
              'relative_humidity_2m': 90,
              'cloud_cover': 80,
              'wind_speed_10m': 8,
              'weather_code': 3,
              'is_day': 0,
            },
          }),
        );
      }
      await request.response.close();
    });
    final base = 'http://127.0.0.1:${server.port}';
    service = WeatherService(
      geocodingUrl: '$base/search',
      geocodingGetUrl: '$base/get',
      forecastUrl: '$base/forecast',
      now: () => DateTime.utc(2026, 9, 7, 17),
    );
  });

  tearDown(() async {
    service.dispose();
    await server.close(force: true);
  });

  test(
    'Dhaka trova Dacca in italiano senza includere aeroporti o nomi estranei',
    () async {
      final suggestions = await service.searchCities('Dhaka');
      expect(suggestions.map((item) => item.sourceId), [1185241, 1273043]);
      expect(suggestions.first.name, 'Dacca');
      expect(suggestions.first.country, 'Bangladesh');
      expect(languages, ['it', 'en']);
    },
  );

  test('Dacca trova Dhaka anche con interfaccia inglese', () async {
    service.setLanguageCode('en');
    omitEnglishCapital = true;
    final suggestions = await service.searchCities('Dacca');
    expect(suggestions.single.sourceId, 1185241);
    expect(suggestions.single.name, 'Dhaka');
    expect(languages, ['en', 'it']);
  });

  test(
    'invio di Dacca in inglese recupera la capitale assente dalla ricerca primaria',
    () async {
      service.setLanguageCode('en');
      omitEnglishCapital = true;
      final weather = await service.getWeather('Dacca');
      expect(weather.city, 'Dhaka');
      expect(forecastLatitude, '23.7104');
    },
  );

  test(
    'invio diretto di Dhaka usa le coordinate della capitale tradotta',
    () async {
      final weather = await service.getWeather('Dhaka');
      expect(weather.city, 'Dacca');
      expect(weather.savedLocation.sourceId, 1185241);
      expect(forecastLatitude, '23.7104');
    },
  );

  test(
    'una traduzione con coordinate differenti non cambia la pertinenza',
    () async {
      mismatchedCoordinates = true;
      final suggestions = await service.searchCities('Dhaka');
      expect(suggestions.single.sourceId, 1273043);
    },
  );

  test(
    'errore della ricerca tradotta conserva i suggerimenti già validi',
    () async {
      failedLanguage = 'en';
      final suggestions = await service.searchCities('Dhaka');
      expect(suggestions.single.sourceId, 1273043);
    },
  );
}
