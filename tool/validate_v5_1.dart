import 'dart:convert';
import 'dart:io';
import 'dart:math' show min, max;

import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/weather_service.dart';

const _cities = [
  ('Auckland', 'NZ', -36.85, 174.76),
  ('Tabwakea', 'KI', 2.02, -157.49),
  ('McMurdo', 'AQ', -77.85, 166.67),
  ('Winnipeg', 'CA', 49.90, -97.14),
  ('Dubai', 'AE', 25.20, 55.27),
  ('Dhaka', 'BD', 23.81, 90.41),
  ('Bisceglie', 'IT', 41.24, 16.50),
  ('Roma', 'IT', 41.90, 12.50),
  ('London', 'GB', 51.51, -0.13),
  ('New York', 'US', 40.71, -74.01),
  ('Los Angeles', 'US', 34.05, -118.24),
  ('Anchorage', 'US', 61.22, -149.90),
  ('Honolulu', 'US', 21.31, -157.86),
  ('Reykjavík', 'IS', 64.15, -21.94),
  ('Tromsø', 'NO', 69.65, 18.96),
  ('Kathmandu', 'NP', 27.72, 85.32),
  ('Tokyo', 'JP', 35.68, 139.69),
  ('Sydney', 'AU', -33.87, 151.21),
  ('Adelaide', 'AU', -34.93, 138.60),
  ('Singapore', 'SG', 1.29, 103.85),
  ('Nairobi', 'KE', -1.29, 36.82),
  ('Cape Town', 'ZA', -33.92, 18.42),
  ('São Paulo', 'BR', -23.55, -46.63),
  ('Santiago', 'CL', -33.45, -70.67),
];

const _origins = {
  '/search': 'geocoding-api.open-meteo.com',
  '/get': 'geocoding-api.open-meteo.com',
  '/forecast': 'api.open-meteo.com',
  '/air-quality': 'air-quality-api.open-meteo.com',
};

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln('Usage: dart run tool/validate_v5_1.dart <report.json>');
    exitCode = 64;
    return;
  }
  tz_data.initializeTimeZones();
  final startedAt = DateTime.now();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final upstream = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  final calls = <Map<String, Object?>>[];
  Map<String, dynamic>? lastForecast;
  Map<String, dynamic>? lastAir;
  server.listen((incoming) async {
    final host = _origins[incoming.uri.path];
    if (host == null) {
      incoming.response.statusCode = 404;
      await incoming.response.close();
      return;
    }
    final uri = Uri.https(
      host,
      '/v1${incoming.uri.path}',
      incoming.uri.queryParameters,
    );
    final call = <String, Object?>{
      'url': uri.toString(),
      'at': DateTime.now().toIso8601String(),
    };
    calls.add(call);
    try {
      final request = await upstream.getUrl(uri);
      final userAgent = incoming.headers.value(HttpHeaders.userAgentHeader);
      if (userAgent != null)
        request.headers.set(HttpHeaders.userAgentHeader, userAgent);
      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 10));
      call['http'] = response.statusCode;
      incoming.response.statusCode = response.statusCode;
      incoming.response.headers.contentType = ContentType.json;
      for (final header in ['date', 'age', 'retry-after']) {
        final value = response.headers.value(header);
        if (value != null) incoming.response.headers.set(header, value);
      }
      if (response.statusCode == 200 && incoming.uri.path == '/forecast') {
        lastForecast = jsonDecode(body) as Map<String, dynamic>;
      }
      if (response.statusCode == 200 && incoming.uri.path == '/air-quality') {
        lastAir = jsonDecode(body) as Map<String, dynamic>;
      }
      incoming.response.write(body);
    } catch (error) {
      call['error'] = error.toString();
      incoming.response.statusCode = 502;
    } finally {
      await incoming.response.close();
    }
  });
  final base = 'http://127.0.0.1:${server.port}';
  final service = WeatherService(
    geocodingUrl: '$base/search',
    geocodingGetUrl: '$base/get',
    forecastUrl: '$base/forecast',
    airQualityUrl: '$base/air-quality',
  )..setSearchCountryCode('IT');
  final results = <Map<String, Object?>>[];
  try {
    for (final (name, country, latitude, longitude) in _cities) {
      final result = <String, Object?>{'query': name, 'countryCode': country};
      results.add(result);
      final beginning = calls.length;
      try {
        final suggestions = country == 'AQ'
            ? [
                CitySuggestion(
                  id: 'mcmurdo',
                  name: name,
                  label: name,
                  country: 'Antarctica',
                  countryCode: country,
                  latitude: latitude,
                  longitude: longitude,
                  timezoneId: 'Antarctica/McMurdo',
                ),
              ]
            : await service.searchCities(name);
        final location = suggestions.firstWhere(
          (city) =>
              city.countryCode == country &&
              (city.latitude - latitude).abs() < .7 &&
              (city.longitude - longitude).abs() < .7,
        );
        result['location'] = {
          'id': location.sourceId,
          'label': location.label,
          'region': location.admin1,
          'latitude': location.latitude,
          'longitude': location.longitude,
          'timezone': location.timezoneId,
        };
        final weatherResults = <String, Object?>{};
        result['weather'] = weatherResults;
        for (final units in WeatherUnitSystem.values) {
          lastForecast = null;
          service.setUnitSystem(units);
          try {
            final clock = Stopwatch()..start();
            final weather = await service.getWeatherForSuggestion(location);
            weatherResults[units.name] = {
              'forecastMs': clock.elapsedMilliseconds,
              ..._compare(weather, lastForecast!),
            };
            if (units == WeatherUnitSystem.metric) {
              lastAir = null;
              clock.reset();
              final air = await service.getAirQualityForSavedLocation(
                weather.savedLocation,
              );
              result['air'] = {
                'elapsedMs': clock.elapsedMilliseconds,
                'status': air.status.name,
                'aqi': air.summary?.europeanAqi,
                'uv': air.summary?.uvIndex,
                'pollen': air.summary?.hasPollenData,
                'provider': lastAir?['current'],
                'units': lastAir?['current_units'],
              };
            }
          } catch (error) {
            weatherResults[units.name] = {'error': _describe(error)};
          }
        }
        stdout.writeln(
          '$name ${weatherResults.entries.map((entry) {
            final data = entry.value as Map;
            return '${entry.key}=${data['error'] ?? (data['differences'] as List).length}';
          }).join(' ')}',
        );
      } catch (error) {
        result['error'] = _describe(error);
        stdout.writeln('$name ${result['error']}');
      }
      result['requests'] = calls.sublist(beginning);
    }
  } finally {
    service.dispose();
    upstream.close(force: true);
    await server.close(force: true);
  }
  await File(args.single).writeAsString(
    const JsonEncoder.withIndent('  ').convert({
      'startedAt': startedAt.toIso8601String(),
      'endedAt': DateTime.now().toIso8601String(),
      'requestCount': calls.length,
      'results': results,
    }),
  );
  if (results.any((result) {
    final weather = result['weather'];
    return result.containsKey('error') ||
        weather is! Map ||
        weather.values.any(
          (entry) =>
              entry is! Map ||
              entry.containsKey('error') ||
              (entry['differences'] as List).isNotEmpty,
        );
  })) {
    exitCode = 1;
  }
}

String _describe(Object error) => error is WeatherHttpException
    ? 'HTTP ${error.statusCode}'
    : error.toString();

Map<String, Object?> _compare(
  WeatherViewModel weather,
  Map<String, dynamic> raw,
) {
  final current = raw['current'] as Map<String, dynamic>;
  final units = raw['current_units'] as Map<String, dynamic>;
  final zone = tz.getLocation(raw['timezone'] as String);
  DateTime civil(int value) {
    final date = tz.TZDateTime.fromMillisecondsSinceEpoch(zone, value * 1000);
    return DateTime.utc(
      date.year,
      date.month,
      date.day,
      date.hour,
      date.minute,
      date.second,
    );
  }

  final differences = <String>[];
  final sourceDeltas = <String>[];
  void compare(String field, Object? actual, Object? expected) {
    if (actual != expected) differences.add('$field: $actual vs $expected');
  }

  final rawVisibility = current['visibility'] as num?;
  final expectedMeters = switch (units['visibility']) {
    'm' => rawVisibility?.round(),
    'ft' => rawVisibility == null ? null : (rawVisibility * .3048).round(),
    _ => null,
  };
  compare('visibility', weather.visibility, expectedMeters);
  compare('updatedAt', weather.updatedAt, civil(current['time'] as int));
  compare('timezone', weather.savedLocation.timezoneId, raw['timezone']);
  compare('temperature unit', weather.temperatureUnit, units['temperature_2m']);
  compare('weather code', weather.weatherCode, current['weather_code']);
  compare('is_day', weather.isDaylight, current['is_day'] == 1);
  for (final (field, value) in [
    ('temperature_2m', weather.temperature),
    ('apparent_temperature', weather.apparentTemperature),
    ('relative_humidity_2m', weather.humidity),
    ('cloud_cover', weather.cloudCover),
    ('wind_speed_10m', weather.windSpeed),
    ('wind_gusts_10m', weather.windGust),
    ('wind_direction_10m', weather.windDirection),
    ('pressure_msl', weather.pressure),
    ('precipitation_probability', weather.precipitationProbability),
  ]) {
    compare(field, value, (current[field] as num?)?.round());
  }
  for (final (field, value) in [
    ('precipitation', weather.precipitationAmount),
    ('rain', weather.rainAmount),
    ('showers', weather.showersAmount),
    ('snowfall', weather.snowfallAmount),
  ]) {
    compare(field, value, current[field]);
  }
  final hourly = raw['hourly'] as Map<String, dynamic>;
  final hourIndices = {
    for (final (index, time) in (hourly['time'] as List).indexed) time: index,
  };
  final hours = weather.hourlyForecast;
  if (hours.length < 72) differences.add('Fewer than 72 future hours');
  compare('future days', weather.dailyForecast.length, 7);
  final byInstant = {for (final h in hours) h.instant: h};
  DateTime? previous;
  for (final hour in hours) {
    final instant = hour.instant;
    final index = hourIndices[(instant?.millisecondsSinceEpoch ?? 0) ~/ 1000];
    if (instant == null || index == null) {
      differences.add('hourly instant $instant missing from provider');
      continue;
    }
    compare(
      'hour ${hour.timeLabel}',
      hour.localDateTime,
      civil(instant.millisecondsSinceEpoch ~/ 1000),
    );
    if (previous != null)
      compare(
        'hour spacing',
        instant.difference(previous),
        const Duration(hours: 1),
      );
    previous = instant;
    for (final (key, actual) in [
      ('apparent_temperature', hour.apparentTemperature),
      ('wind_gusts_10m', hour.windGust),
      ('wind_speed_10m', hour.windSpeed),
      ('relative_humidity_2m', hour.humidity),
      ('cloud_cover', hour.cloudCover),
    ]) {
      compare('hour $key', actual, (hourly[key][index] as num?)?.round());
    }
    compare(
      'hour accumulation',
      hour.precipitationAmount,
      hourly['precipitation'][index],
    );
    compare(
      'hour unit',
      hour.precipitationUnit,
      raw['hourly_units']['precipitation'] == 'inch'
          ? 'in'
          : raw['hourly_units']['precipitation'],
    );
    compare(
      'hour wind unit',
      hour.windSpeedUnit,
      raw['hourly_units']['wind_speed_10m'] == 'mp/h'
          ? 'mph'
          : raw['hourly_units']['wind_speed_10m'],
    );
    compare(
      'hour temperature',
      hour.temperature,
      (hourly['temperature_2m'][index] as num).round(),
    );
    compare(
      'hour probability',
      hour.precipitationProbability,
      (hourly['precipitation_probability'][index] as num).round(),
    );
  }
  final daily = raw['daily'] as Map<String, dynamic>;
  final offset = Duration(seconds: raw['utc_offset_seconds'] as int);
  final dayIndices = {
    for (final (index, time) in (daily['time'] as List).indexed)
      DateTime.fromMillisecondsSinceEpoch(
        (time as int) * 1000,
        isUtc: true,
      ).add(offset): index,
  };
  for (final day in weather.dailyForecast) {
    final index = dayIndices[day.date];
    if (index == null) {
      differences.add('day ${day.date} missing from provider');
      continue;
    }
    final date = day.date!;
    final midnight = daily['time'][index];
    final end = daily['sunset'][index];
    if (daily['sunrise'][index] == midnight &&
        (end == midnight || end == midnight + 86400)) {
      compare('polar sunrise label', day.sunriseLabel, null);
      compare('polar sunset label', day.sunsetLabel, null);
    }
    compare(
      'calendar date',
      date,
      DateTime.utc(
        weather.localNow.year,
        weather.localNow.month,
        weather.localNow.day + 1 + weather.dailyForecast.indexOf(day),
      ),
    );
    final expectedHours = tz.TZDateTime(
      zone,
      date.year,
      date.month,
      date.day + 1,
    ).difference(tz.TZDateTime(zone, date.year, date.month, date.day)).inHours;
    compare('day $date hours', day.hourlyForecast.length, expectedHours);
    for (final h in day.hourlyForecast) {
      compare('nested hour', byInstant[h.instant], h);
    }
    for (final (start, summary) in [
      (6, day.morningForecast),
      (18, day.eveningForecast),
    ]) {
      final group = day.hourlyForecast.where(
        (h) =>
            h.localDateTime.hour >= start && h.localDateTime.hour < start + 6,
      );
      if (group.isEmpty) {
        differences.add('Empty period $date at $start');
        continue;
      }
      compare(
        'period min',
        summary?.minimumTemperature,
        group.map((h) => h.temperature).reduce(min),
      );
      compare(
        'period max',
        summary?.maximumTemperature,
        group.map((h) => h.temperature).reduce(max),
      );
      compare(
        'period chance',
        summary?.precipitationProbability,
        group.map((h) => h.precipitationProbability).reduce(max),
      );
    }
    // A provider's daily extrema may differ from samples at whole hours.
    // Log these separately from app-to-provider discrepancies.
    final samples = day.hourlyForecast;
    if (samples.isNotEmpty) {
      void checkSource(
        String key,
        num? daily,
        num? hourly, [
        double tolerance = 0,
      ]) {
        if (daily != null &&
            hourly != null &&
            (daily - hourly).abs() > tolerance) {
          sourceDeltas.add('${day.dateLabel} $key $daily vs $hourly');
        }
      }

      checkSource(
        'min',
        (daily['temperature_2m_min'][index] as num).round(),
        samples.map((h) => h.temperature).reduce(min),
      );
      checkSource(
        'max',
        (daily['temperature_2m_max'][index] as num).round(),
        samples.map((h) => h.temperature).reduce(max),
      );
      checkSource(
        'chance',
        day.precipitationProbability,
        samples.map((h) => h.precipitationProbability).reduce(max),
      );
      if (samples.every((h) => h.precipitationAmount != null)) {
        checkSource(
          'accumulation',
          day.precipitationAmount,
          samples.fold<double>(0, (total, h) => total + h.precipitationAmount!),
          weather.precipitationUnit == 'mm' ? 0.005 : 0.0005,
        );
      }
    }
    compare(
      'day accumulation',
      day.precipitationAmount,
      daily['precipitation_sum'][index],
    );
    compare(
      'day wind',
      day.maximumWindSpeed,
      (daily['wind_speed_10m_max'][index] as num?)?.round(),
    );
    compare(
      'day gust',
      day.maximumWindGust,
      (daily['wind_gusts_10m_max'][index] as num?)?.round(),
    );
    compare(
      'day min',
      day.minimumTemperature,
      samples.fold<int>(
        (daily['temperature_2m_min'][index] as num).round(),
        (v, h) => min(v, h.temperature),
      ),
    );
    compare(
      'day max',
      day.maximumTemperature,
      samples.fold<int>(
        (daily['temperature_2m_max'][index] as num).round(),
        (v, h) => max(v, h.temperature),
      ),
    );
    compare(
      'day probability',
      day.precipitationProbability,
      (daily['precipitation_probability_max'][index] as num).round(),
    );
  }
  final today = weather.localNow;
  final clockDelta = today.difference(civil(current['time'] as int)).inMinutes;
  if (clockDelta < -1 || clockDelta > 30)
    differences.add('Local update age: $clockDelta min');
  if (hours.isNotEmpty) {
    final first = hours.first.localDateTime.difference(today).inMinutes;
    if (first < 0 || first > 60)
      differences.add('First forecast in $first min');
  }
  final todayIndex =
      dayIndices[DateTime.utc(today.year, today.month, today.day)];
  final rawEvents = <String, Object?>{};
  for (final (key, actual) in [
    ('sunrise', weather.sunRise),
    ('sunset', weather.sunSet),
    ('moonrise', weather.moonRise),
    ('moonset', weather.moonSet),
  ]) {
    final times = daily[key];
    int? eventAt(int? index) =>
        times is List &&
            index != null &&
            index < times.length &&
            times[index] is int
        ? times[index] as int
        : null;
    final event =
        eventAt(todayIndex) ??
        (key.startsWith('moon') && todayIndex != null
            ? eventAt(todayIndex + 1)
            : null);
    rawEvents[key] = event;
    if (todayIndex != null && key.startsWith('sun')) {
      final start = daily['time'][todayIndex];
      final sunset = daily['sunset'][todayIndex];
      if (daily['sunrise'][todayIndex] == start &&
          (sunset == start || sunset == start + 86400)) {
        compare('polar $key', actual, null);
        continue;
      }
    }
    compare(
      key,
      actual == null ? null : DateTime.tryParse('${actual}Z'),
      event == null ? null : civil(event),
    );
  }
  for (final (delta, mean) in [
    (-1, weather.yesterdayMeanTemperature),
    (0, weather.todayMeanTemperature),
    (1, weather.tomorrowMeanTemperature),
  ]) {
    final day = DateTime.utc(today.year, today.month, today.day + delta);
    final index = dayIndices[day];
    if (index != null && mean != null)
      compare('mean $day', mean, daily['temperature_2m_mean'][index]);
  }
  if (weather.hourlyForecast.isEmpty || weather.dailyForecast.isEmpty) {
    differences.add('Forecast series empty');
  }
  return {
    'differences': differences,
    'sourceDeltas': sourceDeltas,
    'condition': weather.description,
    'current': current,
    'units': units,
    'hourlyUnits': raw['hourly_units'],
    'dailyUnits': raw['daily_units'],
    'visibilityMeters': weather.visibility,
    'local': today.toIso8601String(),
    'timezone': weather.timezoneLabel,
    'updatedAt': weather.updatedAt?.toIso8601String(),
    'hourly': weather.hourlyForecast.length,
    'daily': weather.dailyForecast.length,
    'dates': weather.dailyForecast
        .map((day) => day.date?.toIso8601String())
        .toList(),
    'means': [
      weather.yesterdayMeanTemperature,
      weather.todayMeanTemperature,
      weather.tomorrowMeanTemperature,
    ],
    'events': [
      weather.sunRise,
      weather.sunSet,
      weather.moonRise,
      weather.moonSet,
    ],
    'providerEventsUnix': rawEvents,
  };
}
