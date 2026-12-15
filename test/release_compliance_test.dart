import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/weather_service.dart';

void main() {
  test('usa una sola sorgente per meteo, fuso ed eventi astronomici', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final forecastRequests = <Uri>[];
    final userAgents = <String?>[];
    addTearDown(server.close);

    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;

      if (request.uri.path == '/geocoding') {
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
                'latitude': 41.89193,
                'longitude': 12.51133,
              },
            ],
          }),
        );
      } else if (request.uri.path == '/forecast') {
        forecastRequests.add(request.uri);
        userAgents.add(request.headers.value(HttpHeaders.userAgentHeader));
        request.response.write(
          jsonEncode({
            'timezone': 'Europe/Rome',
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
            'daily': {
              'time': ['2026-07-28', '2026-07-29'],
              'sunrise': ['2026-07-28T05:58', '2026-07-29T05:59'],
              'sunset': ['2026-07-28T20:31', '2026-07-29T20:30'],
              'moonrise': ['2026-07-28T19:20', '2026-07-29T20:10'],
              'moonset': ['2026-07-28T03:45', '2026-07-29T04:40'],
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
      now: () => DateTime.utc(2026, 7, 28, 10),
    );
    addTearDown(service.dispose);

    final first = await service.getWeather('Roma');
    final second = await service.getWeather('Roma');

    expect(first.city, 'Roma');
    expect(first.iconUrl, endsWith('/day/113.png'));
    expect(second.sunRiseLabel, isNot('Non disponibile'));
    expect(second.solarNoon, contains('13:14'));
    expect(second.moonRiseLabel, '19:20');
    expect(second.moonSetLabel, '03:45');
    expect(second.moonHigh, contains('23:32'));
    expect(forecastRequests, hasLength(2));
    for (var index = 0; index < forecastRequests.length; index++) {
      final request = forecastRequests[index];
      expect(request.queryParameters['latitude'], '41.89193');
      expect(request.queryParameters['longitude'], '12.51133');
      expect(request.queryParameters['timezone'], 'Europe/Rome');
      expect(request.queryParameters['daily'], contains('moonrise'));
      expect(request.queryParameters['daily'], contains('moonset'));
      expect(
        userAgents[index],
        'WeatherAppFlutter/1.4 (https://github.com/Kaonashi98/weatherApp-Flutter)',
      );
    }
  });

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
    expect(manifest, contains('android.permission.ACCESS_COARSE_LOCATION'));
    expect(
      manifest,
      isNot(contains('android.permission.ACCESS_FINE_LOCATION')),
    );
    expect(manifest, contains('android:enableOnBackInvokedCallback="true"'));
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
    WeatherViewModel sampleWeather({
      int code = 0,
      int cloudCover = 5,
      String? moonRise,
      String? moonHigh,
      String? moonSet,
    }) {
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
        moonRise: moonRise,
        moonSet: moonSet,
        sunRiseLabel: '06:00',
        sunSetLabel: '20:00',
        moonRiseLabel: 'Non disponibile',
        moonSetLabel: 'Non disponibile',
        localNow: DateTime(2026, 7, 28, 12),
        localDateTime: '',
        updatedAtLabel: '',
        solarNoon: '2026-07-28T13:00:00+00:00',
        moonHigh: moonHigh,
      );
    }

    WeatherViewModel weatherAt(
      int hour,
      int minute, {
      int code = 0,
      int cloudCover = 5,
    }) {
      final service = WeatherService(
        now: () => DateTime.utc(2026, 7, 28, hour, minute),
      );
      addTearDown(service.dispose);
      return service.refreshLiveFields(
        sampleWeather(code: code, cloudCover: cloudCover),
      );
    }

    WeatherTheme themeAt(
      int hour,
      int minute, {
      int code = 0,
      int cloudCover = 5,
    }) => weatherAt(hour, minute, code: code, cloudCover: cloudCover).theme;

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

    test('il crepuscolo civile sfuma gradualmente dopo il tramonto', () {
      final atSunset = weatherAt(20, 0, code: 3, cloudCover: 90);
      final tenMinutesLater = weatherAt(20, 10, code: 3, cloudCover: 90);
      final fullNight = weatherAt(21, 0, code: 3, cloudCover: 90);

      expect(atSunset.twilightAmount, closeTo(1, .001));
      expect(tenMinutesLater.twilightAmount, inExclusiveRange(0, 1));
      expect(tenMinutesLater.twilightAmount, lessThan(atSunset.twilightAmount));
      expect(fullNight.twilightAmount, 0);
      expect(tenMinutesLater.theme, WeatherTheme.cloudyNight);
    });

    test('alba e tramonto colorano anche pioggia e nuvole', () {
      final dawnStart = weatherAt(5, 30, code: 61, cloudCover: 90);
      final dawnPeak = weatherAt(6, 0, code: 61, cloudCover: 90);
      final dawnFade = weatherAt(6, 10, code: 61, cloudCover: 90);
      final dawnLastMinute = weatherAt(6, 29, code: 61, cloudCover: 90);
      final dawnEnd = weatherAt(6, 30, code: 61, cloudCover: 90);
      final sunsetBuild = weatherAt(19, 45, code: 3, cloudCover: 90);
      final sunsetPeak = weatherAt(20, 0, code: 3, cloudCover: 90);

      expect(dawnStart.dawnAmount, 0);
      expect(dawnPeak.dawnAmount, closeTo(1, .001));
      expect(dawnFade.dawnAmount, inExclusiveRange(0, 1));
      expect(dawnLastMinute.dawnAmount, inExclusiveRange(0, .04));
      expect(dawnEnd.dawnAmount, 0);
      expect(dawnPeak.theme, WeatherTheme.rainy);
      expect(sunsetBuild.sunsetAmount, closeTo(.5, .02));
      expect(sunsetPeak.sunsetAmount, closeTo(1, .001));
      expect(sunsetPeak.theme, WeatherTheme.cloudyNight);
    });

    test('Sole e Luna salgono e scendono senza salti laterali', () {
      WeatherService serviceAt(int day, int hour, int minute) =>
          WeatherService(now: () => DateTime.utc(2026, 7, day, hour, minute));

      final morningService = serviceAt(28, 6, 0);
      final noonService = serviceAt(28, 13, 0);
      final beforeNoonService = serviceAt(28, 12, 59);
      final afterNoonService = serviceAt(28, 13, 1);
      final eveningService = serviceAt(28, 19, 59);
      final moonService = serviceAt(29, 1, 0);
      final moonBelowService = serviceAt(28, 20, 30);
      final moonAfterSetService = serviceAt(29, 5, 1);
      final moonDescendingService = serviceAt(28, 20, 13);
      final moonDescendingLaterService = serviceAt(28, 20, 14);
      addTearDown(morningService.dispose);
      addTearDown(noonService.dispose);
      addTearDown(beforeNoonService.dispose);
      addTearDown(afterNoonService.dispose);
      addTearDown(eveningService.dispose);
      addTearDown(moonService.dispose);
      addTearDown(moonBelowService.dispose);
      addTearDown(moonAfterSetService.dispose);
      addTearDown(moonDescendingService.dispose);
      addTearDown(moonDescendingLaterService.dispose);

      final sunWeather = sampleWeather();
      final moonWeather = sampleWeather(
        moonRise: '2026-07-28T22:00:00+00:00',
        moonHigh: '2026-07-29T01:00:00+00:00',
        moonSet: '2026-07-29T05:00:00+00:00',
      );
      final morning = morningService.refreshLiveFields(sunWeather);
      final noon = noonService.refreshLiveFields(sunWeather);
      final beforeNoon = beforeNoonService.refreshLiveFields(sunWeather);
      final afterNoon = afterNoonService.refreshLiveFields(sunWeather);
      final evening = eveningService.refreshLiveFields(sunWeather);
      final highMoon = moonService.refreshLiveFields(moonWeather);
      final moonBelow = moonBelowService.refreshLiveFields(moonWeather);
      final moonAfterSet = moonAfterSetService.refreshLiveFields(moonWeather);
      final moonWithoutEvents = moonService.refreshLiveFields(sampleWeather());
      final moonDescendingWeather = sampleWeather(
        moonRise: '2026-07-28T11:14:00',
        moonHigh: '2026-07-28T16:01:00',
        moonSet: '2026-07-28T20:49:00',
      );
      final moonDescending = moonDescendingService.refreshLiveFields(
        moonDescendingWeather,
      );
      final moonDescendingLater = moonDescendingLaterService.refreshLiveFields(
        moonDescendingWeather,
      );

      expect(morningService.celestialOrbTop(morning), closeTo(.88, .01));
      expect(noonService.celestialOrbTop(noon), closeTo(.08, .01));
      expect(eveningService.celestialOrbTop(evening), closeTo(.88, .01));
      expect(
        (beforeNoonService.celestialOrbTop(beforeNoon) -
                noonService.celestialOrbTop(noon))
            .abs(),
        lessThan(.001),
      );
      expect(
        (afterNoonService.celestialOrbTop(afterNoon) -
                noonService.celestialOrbTop(noon))
            .abs(),
        lessThan(.001),
      );
      expect(moonService.celestialOrbTop(highMoon), closeTo(.08, .01));
      expect(moonService.celestialOrbVisible(highMoon), isTrue);
      expect(moonBelowService.celestialOrbVisible(moonBelow), isFalse);
      expect(moonAfterSetService.celestialOrbVisible(moonAfterSet), isFalse);
      expect(
        moonDescendingLaterService.celestialOrbTop(moonDescendingLater),
        greaterThan(moonDescendingService.celestialOrbTop(moonDescending)),
        reason:
            'dopo la massima altezza la coordinata top deve aumentare, quindi la Luna deve scendere',
      );
      expect(
        moonService.celestialOrbVisible(moonWithoutEvents),
        isFalse,
        reason: 'senza levata e tramonto lunari la Luna non va inventata',
      );
    });

    test('tutti i codici WMO hanno descrizione e icona locale', () {
      const codes = [
        0,
        1,
        2,
        3,
        45,
        48,
        51,
        53,
        55,
        56,
        57,
        61,
        63,
        65,
        66,
        67,
        71,
        73,
        75,
        77,
        80,
        81,
        82,
        85,
        86,
        95,
        96,
        99,
      ];
      final service = WeatherService(now: () => DateTime.utc(2026, 7, 28, 12));
      addTearDown(service.dispose);

      for (final code in codes) {
        final weather = service.refreshLiveFields(sampleWeather(code: code));
        expect(
          weather.description,
          isNot('Condizioni variabili'),
          reason: '$code',
        );
        expect(
          File(weather.iconUrl).existsSync(),
          isTrue,
          reason: weather.iconUrl,
        );
      }
    });
  });
}
