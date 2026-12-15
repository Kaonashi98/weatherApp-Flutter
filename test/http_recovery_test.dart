import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/services/weather_service.dart';

void main() {
  for (final phase in ['headers', 'body']) {
    test('il timeout $phase chiude la richiesta e permette il retry', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var calls = 0;
      server.listen((request) async {
        calls++;
        if (calls == 1) {
          if (phase == 'body') {
            request.response.write('{');
            await request.response.flush();
          }
          return;
        }
        request.response.write('{"results":[]}');
        await request.response.close();
      });
      final service = WeatherService(
        client: HttpClient()..maxConnectionsPerHost = 1,
        geocodingUrl: 'http://127.0.0.1:${server.port}/search',
      );
      addTearDown(service.dispose);
      await expectLater(
        service.searchCities('Roma'),
        throwsA(isA<WeatherTimeoutException>()),
      );
      expect(
        await service
            .searchCities('Milano')
            .timeout(const Duration(seconds: 2)),
        isEmpty,
      );
    });
  }

  for (final status in [429, 500, 503]) {
    test(
      'una risposta HTTP $status libera la connessione per riprovare',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        var calls = 0;
        server.listen((request) async {
          calls++;
          request.response.statusCode = calls == 1 ? status : 200;
          request.response.write(
            calls == 1 ? '{"error":true}' : '{"results":[]}',
          );
          await request.response.close();
        });
        final client = HttpClient()..maxConnectionsPerHost = 1;
        final service = WeatherService(
          client: client,
          geocodingUrl: 'http://127.0.0.1:${server.port}/search',
        );
        addTearDown(service.dispose);
        await expectLater(
          service.searchCities('Roma'),
          throwsA(isA<WeatherHttpException>()),
        );
        expect(
          await service
              .searchCities('Milano')
              .timeout(const Duration(seconds: 2)),
          isEmpty,
        );
        expect(calls, greaterThanOrEqualTo(2));
      },
    );
  }
}
