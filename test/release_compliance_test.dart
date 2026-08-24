import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/weather_service.dart';

void main() {
  test(
    'arrotonda le coordinate, identifica il client e usa la cache MET',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final astronomyRequests = <HttpRequest>[];
      addTearDown(server.close);

      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;

        if (request.uri.path == '/geocoding') {
          request.response.write(
            jsonEncode({
              'results': [
                {
                  'name': 'Roma',
                  'country': 'Italia',
                  'latitude': 41.89193,
                  'longitude': 12.51133,
                },
              ],
            }),
          );
        } else if (request.uri.path == '/forecast') {
          request.response.write(
            jsonEncode({
              'utc_offset_seconds': 7200,
              'current': {
                'temperature_2m': 28,
                'relative_humidity_2m': 48,
                'cloud_cover': 10,
                'wind_speed_10m': 7,
                'weather_code': 0,
                'is_day': 1,
                'time': '2026-07-28T12:00',
              },
            }),
          );
        } else if (request.uri.path.startsWith('/astronomy/')) {
          astronomyRequests.add(request);
          final isSun = request.uri.path.endsWith('/sun');
          request.response.write(
            jsonEncode({
              'properties': isSun
                  ? {
                      'sunrise': {'time': '2026-07-28T05:58:00+02:00'},
                      'sunset': {'time': '2026-07-28T20:31:00+02:00'},
                    }
                  : {
                      'moonrise': {'time': '2026-07-28T19:20:00+02:00'},
                      'moonset': {'time': '2026-07-28T03:45:00+02:00'},
                    },
            }),
          );
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }

        await request.response.close();
      });

      final baseUrl = 'http://127.0.0.1:${server.port}';
      final service = WeatherService(
        geocodingUrl: '$baseUrl/geocoding',
        forecastUrl: '$baseUrl/forecast',
        astronomyUrl: '$baseUrl/astronomy',
        now: () => DateTime.utc(2026, 7, 28, 10),
      );
      addTearDown(service.dispose);

      final first = await service.getWeather('Roma');
      final second = await service.getWeather('Roma');

      expect(first.city, 'Roma');
      expect(first.iconUrl, endsWith('/day/113.png'));
      expect(second.sunRiseLabel, isNot('Non disponibile'));
      expect(astronomyRequests, hasLength(4));
      for (final request in astronomyRequests) {
        expect(request.uri.queryParameters['lat'], '41.8919');
        expect(request.uri.queryParameters['lon'], '12.5113');
        expect(
          request.headers.value(HttpHeaders.userAgentHeader),
          'WeatherAppFlutter/1.2 (https://github.com/Kaonashi98/weatherApp-Flutter)',
        );
      }
    },
  );

  test('la release esclude backup e trasferimento dei dati locali', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    final extractionRules = File(
      'android/app/src/main/res/xml/data_extraction_rules.xml',
    ).readAsStringSync();
    final legacyRules = File(
      'android/app/src/main/res/xml/backup_rules.xml',
    ).readAsStringSync();

    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
    expect(extractionRules, contains('<cloud-backup>'));
    expect(extractionRules, contains('<device-transfer>'));
    expect(extractionRules, contains('domain="sharedpref" path="."'));
    expect(extractionRules, contains('domain="device_sharedpref" path="."'));
    expect(legacyRules, contains('domain="sharedpref" path="."'));
  });

  group('sfondo basato sul meteo e sugli eventi solari locali', () {
    WeatherViewModel sampleWeather({int code = 0, int cloudCover = 5}) {
      return WeatherViewModel(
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
        temperature: 25,
        windSpeed: 8,
        humidity: 45,
        cloudCover: cloudCover,
        description: 'Sereno',
        iconUrl: 'assets/weather_icons/day/113.png',
        theme: WeatherTheme.standard,
        weatherCode: code,
        utcOffsetSeconds: 0,
        isDaylight: true,
        sunRise: '2026-07-28T06:00:00+00:00',
        sunSet: '2026-07-28T20:00:00+00:00',
        moonRise: null,
        moonSet: null,
        sunRiseLabel: '06:00',
        sunSetLabel: '20:00',
        moonRiseLabel: 'Non disponibile',
        moonSetLabel: 'Non disponibile',
        localDateTime: '',
        updatedAtLabel: '',
      );
    }

    WeatherTheme themeAt(
      int hour,
      int minute, {
      int code = 0,
      int cloudCover = 5,
    }) {
      final service = WeatherService(
        now: () => DateTime.utc(2026, 7, 28, hour, minute),
      );
      addTearDown(service.dispose);
      return service
          .refreshLiveFields(sampleWeather(code: code, cloudCover: cloudCover))
          .theme;
    }

    test('usa alba, giorno, tramonto, bagliore e notte alle ore corrette', () {
      expect(themeAt(5, 45), WeatherTheme.sunrise);
      expect(themeAt(12, 0), WeatherTheme.sunny);
      expect(themeAt(19, 30), WeatherTheme.sunset);
      expect(themeAt(20, 10), WeatherTheme.sunsetGlow);
      expect(themeAt(23, 0), WeatherTheme.night);
    });

    test('le condizioni meteo hanno priorità su alba e tramonto', () {
      expect(themeAt(5, 45, code: 61), WeatherTheme.rainy);
      expect(themeAt(5, 45, code: 95), WeatherTheme.stormy);
      expect(themeAt(5, 45, code: 2), WeatherTheme.partlyCloudyNight);
      expect(themeAt(6, 15, code: 3), WeatherTheme.cloudy);
      expect(themeAt(19, 30, code: 2), WeatherTheme.partlyCloudy);
      expect(themeAt(20, 10, code: 3), WeatherTheme.cloudyNight);
    });

    test('anche la copertura nuvolosa ha priorità sugli eventi solari', () {
      expect(themeAt(6, 15, cloudCover: 45), WeatherTheme.partlyCloudy);
      expect(themeAt(6, 15, cloudCover: 90), WeatherTheme.cloudy);
      expect(themeAt(20, 10, cloudCover: 45), WeatherTheme.partlyCloudyNight);
      expect(themeAt(20, 10, cloudCover: 90), WeatherTheme.cloudyNight);
    });
  });
}
