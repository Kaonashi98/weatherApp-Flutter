import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../models/weather_models.dart';

class WeatherConnectionException implements Exception {
  const WeatherConnectionException();
}

class WeatherTimeoutException extends WeatherConnectionException {
  const WeatherTimeoutException();
}

class WeatherServiceException implements Exception {
  const WeatherServiceException();
}

class WeatherHttpException extends WeatherServiceException {
  const WeatherHttpException(this.statusCode);

  final int statusCode;
}

class WeatherInvalidResponseException extends WeatherServiceException {
  const WeatherInvalidResponseException();
}

class WeatherNotFoundException implements Exception {
  const WeatherNotFoundException();
}

class _PeriodSummary {
  const _PeriodSummary({
    required this.code,
    required this.precipitationProbability,
    required this.minimumTemperature,
    required this.maximumTemperature,
    this.eventCode,
    this.eventProbability,
  });

  final int code;
  final int precipitationProbability;
  final int minimumTemperature;
  final int maximumTemperature;
  final int? eventCode;
  final int? eventProbability;
}

class WeatherService {
  static const _defaultGeocodingUrl =
      'https://geocoding-api.open-meteo.com/v1/search';
  static const _defaultGeocodingGetUrl =
      'https://geocoding-api.open-meteo.com/v1/get';
  static const _defaultForecastUrl = 'https://api.open-meteo.com/v1/forecast';
  static const _defaultAstronomyUrl =
      'https://api.met.no/weatherapi/sunrise/3.0';
  static const _userAgent =
      'WeatherAppFlutter/1.2 (https://github.com/Kaonashi98/weatherApp-Flutter)';

  WeatherService({
    String? geocodingUrl,
    String? geocodingGetUrl,
    String? forecastUrl,
    String? astronomyUrl,
    HttpClient? client,
    DateTime Function()? now,
  }) : _geocodingUrl = geocodingUrl ?? _defaultGeocodingUrl,
       _geocodingGetUrl = geocodingGetUrl ?? _defaultGeocodingGetUrl,
       _forecastUrl = forecastUrl ?? _defaultForecastUrl,
       _astronomyUrl = astronomyUrl ?? _defaultAstronomyUrl,
       _client = client ?? HttpClient(),
       _now = now ?? DateTime.now {
    _client.connectionTimeout = const Duration(seconds: 12);
  }

  final String _geocodingUrl;
  final String _geocodingGetUrl;
  final String _forecastUrl;
  final String _astronomyUrl;
  final HttpClient _client;
  final DateTime Function() _now;
  final Map<String, Map<String, String?>> _astronomyCache = {};
  String _languageCode = 'it';

  void setLanguageCode(String languageCode) {
    _languageCode = languageCode.toLowerCase() == 'en' ? 'en' : 'it';
  }

  bool get _isEnglish => _languageCode == 'en';
  String _localized(String italian, String english) =>
      _isEnglish ? english : italian;

  final Map<String, List<String>> _cityAliases = const {
    'seoul': ['seul'],
    'seul': ['seoul'],
    'beijing': ['pechino'],
    'pechino': ['beijing'],
    'new york': ['new york city'],
    'citta del messico': ['mexico city'],
    'rio de janeiro': ['rio'],
  };

  Map<String, String> get _countryNamesByCode => _isEnglish
      ? const {
          'AR': 'Argentina',
          'AT': 'Austria',
          'BE': 'Belgium',
          'BR': 'Brazil',
          'CA': 'Canada',
          'CH': 'Switzerland',
          'CN': 'China',
          'CZ': 'Czechia',
          'DE': 'Germany',
          'DK': 'Denmark',
          'ES': 'Spain',
          'FI': 'Finland',
          'FR': 'France',
          'GB': 'United Kingdom',
          'GR': 'Greece',
          'HK': 'China',
          'IE': 'Ireland',
          'IT': 'Italy',
          'JP': 'Japan',
          'KR': 'South Korea',
          'MX': 'Mexico',
          'NL': 'Netherlands',
          'NO': 'Norway',
          'PL': 'Poland',
          'PT': 'Portugal',
          'SE': 'Sweden',
          'SG': 'Singapore',
          'TH': 'Thailand',
          'US': 'United States',
        }
      : const {
          'AR': 'Argentina',
          'AT': 'Austria',
          'BE': 'Belgio',
          'BR': 'Brasile',
          'CA': 'Canada',
          'CH': 'Svizzera',
          'CN': 'Cina',
          'CZ': 'Repubblica Ceca',
          'DE': 'Germania',
          'DK': 'Danimarca',
          'ES': 'Spagna',
          'FI': 'Finlandia',
          'FR': 'Francia',
          'GB': 'Regno Unito',
          'GR': 'Grecia',
          'HK': 'Cina',
          'IE': 'Irlanda',
          'IT': 'Italia',
          'JP': 'Giappone',
          'KR': 'Corea del Sud',
          'MX': 'Messico',
          'NL': 'Paesi Bassi',
          'NO': 'Norvegia',
          'PL': 'Polonia',
          'PT': 'Portogallo',
          'SE': 'Svezia',
          'SG': 'Singapore',
          'TH': 'Thailandia',
          'US': 'Stati Uniti',
        };

  void dispose() {
    _client.close(force: true);
  }

  List<String> get _months => _isEnglish
      ? const [
          'January',
          'February',
          'March',
          'April',
          'May',
          'June',
          'July',
          'August',
          'September',
          'October',
          'November',
          'December',
        ]
      : const [
          'gennaio',
          'febbraio',
          'marzo',
          'aprile',
          'maggio',
          'giugno',
          'luglio',
          'agosto',
          'settembre',
          'ottobre',
          'novembre',
          'dicembre',
        ];

  Future<List<CitySuggestion>> searchCities(String query) async {
    final searchName = _getSearchName(query);
    if (searchName.length < 2) return [];

    final results = await _searchPlaces(
      searchName,
      languageCode: _languageCode,
      count: 8,
    );
    return _toCitySuggestions(results);
  }

  Future<WeatherViewModel> getWeatherForSuggestion(CitySuggestion suggestion) {
    return _getWeatherForPlace({
      'id': suggestion.sourceId,
      'name': suggestion.name,
      'country': suggestion.country,
      'country_code': suggestion.countryCode,
      'admin1': suggestion.admin1,
      'admin2': suggestion.admin2,
      'latitude': suggestion.latitude,
      'longitude': suggestion.longitude,
    });
  }

  Future<SavedLocation> localizeSavedLocation(SavedLocation location) async {
    var sourceId = location.sourceId;
    if (sourceId == null) {
      final legacyPlaces = await _searchPlaces(
        _getSearchName(location.label),
        languageCode: 'it',
        count: 20,
      );
      final legacyPlace = _findLegacyPlace(location, legacyPlaces);
      sourceId = (legacyPlace?['id'] as num?)?.round();
      if (sourceId == null) throw const WeatherNotFoundException();
    }

    final place = await _getJson(
      Uri.parse(_geocodingGetUrl).replace(
        queryParameters: {
          'id': '$sourceId',
          'language': _languageCode,
          'format': 'json',
        },
      ),
    );
    return _savedLocationFromPlace(place);
  }

  Future<WeatherViewModel> getWeatherForSavedLocation(
    SavedLocation location,
  ) async {
    final localized =
        location.languageCode == _languageCode &&
            location.latitude != null &&
            location.longitude != null
        ? location
        : await localizeSavedLocation(location);
    return _getWeatherForPlace(_placeFromSavedLocation(localized));
  }

  Future<WeatherViewModel> getWeather(String city) async {
    final requestedLocation = city.trim();
    final searchName = _getSearchName(requestedLocation);
    if (searchName.length < 4) {
      throw Exception(
        _localized('Nome città troppo breve.', 'City name too short.'),
      );
    }

    final places = await _searchPlaces(
      searchName,
      languageCode: _languageCode,
      count: 8,
    );
    final place = _findBestPlace(requestedLocation, places);
    if (place == null) {
      throw const WeatherNotFoundException();
    }

    return _getWeatherForPlace(place);
  }

  WeatherViewModel refreshLiveFields(WeatherViewModel weather) {
    final localNow = _getLocalNow(weather.utcOffsetSeconds);
    final localIso = _toLocalIso(localNow);
    final isDaylight = weather.sunRise == null || weather.sunSet == null
        ? weather.isDaylight
        : _isDaylight(localIso, weather.sunRise, weather.sunSet);

    return weather.copyWith(
      localDateTime: _formatCurrentDateTime(weather.utcOffsetSeconds),
      iconUrl: _getWeatherIconUrl(weather.weatherCode, isDaylight),
      isDaylight: isDaylight,
      theme: _getWeatherTheme(
        weather.weatherCode,
        weather.cloudCover,
        isDaylight,
        localIso,
        weather.sunRise,
        weather.sunSet,
      ),
      hourlyForecast: _futureHourlyForecast(weather.hourlyForecast, localNow),
    );
  }

  double solarOrbTop(WeatherViewModel weather) {
    if (weather.sunRise == null || weather.sunSet == null) return 0.07;
    final localIso = _toLocalIso(_getLocalNow(weather.utcOffsetSeconds));
    final sunrise = _normalizeEventIso(weather.sunRise!);
    final sunset = _normalizeEventIso(weather.sunSet!);

    if (weather.theme == WeatherTheme.sunrise) {
      final progress = _progress(
        localIso,
        _addMinutes(sunrise, -30),
        _addMinutes(sunrise, 60),
      );
      return _lerp(0.72, 0.42, _easeOut(progress));
    }

    if (weather.theme == WeatherTheme.sunset) {
      final progress = _progress(localIso, _addMinutes(sunset, -60), sunset);
      return _lerp(0.42, 0.72, _easeIn(progress));
    }

    if (weather.theme == WeatherTheme.sunny ||
        weather.theme == WeatherTheme.partlyCloudy) {
      final progress = _progress(localIso, sunrise, sunset);
      return 0.68 - sin(pi * progress) * 0.54;
    }

    return _isNightTheme(weather.theme) ? 0.07 : 0.18;
  }

  Future<WeatherViewModel> _getWeatherForPlace(
    Map<String, dynamic> place,
  ) async {
    final forecast = await _getJson(
      Uri.parse(_forecastUrl).replace(
        queryParameters: {
          'latitude': '${place['latitude']}',
          'longitude': '${place['longitude']}',
          'current':
              'temperature_2m,relative_humidity_2m,cloud_cover,wind_speed_10m,weather_code,is_day',
          'hourly':
              'temperature_2m,apparent_temperature,relative_humidity_2m,'
              'precipitation_probability,precipitation,weather_code,'
              'cloud_cover,wind_speed_10m,wind_gusts_10m,is_day',
          'daily':
              'weather_code,temperature_2m_max,temperature_2m_min,'
              'apparent_temperature_max,apparent_temperature_min,'
              'precipitation_probability_max,precipitation_sum,rain_sum,'
              'showers_sum,snowfall_sum,wind_speed_10m_max,'
              'wind_gusts_10m_max,uv_index_max,sunrise,sunset',
          // Oggi è già coperto dal meteo attuale e dalle prossime 24 ore.
          // Richiediamo otto date per mostrare i sette giorni successivi.
          'forecast_days': '8',
          'timezone': 'auto',
        },
      ),
    );

    final offsetValue = forecast['utc_offset_seconds'];
    if (offsetValue is! num) throw const WeatherInvalidResponseException();
    final offsetSeconds = offsetValue.round();
    final localDate = _formatDate(_getLocalNow(offsetSeconds));
    final offset = _formatOffset(offsetSeconds);
    Map<String, String?> astronomy = const {};
    try {
      astronomy = await _getAstronomy(place, localDate, offset);
    } on WeatherConnectionException {
      // The core forecast remains useful when astronomical data is unavailable.
    } on WeatherServiceException {
      // The core forecast remains useful when astronomical data is unavailable.
    }

    return _toViewModel(place, forecast, astronomy);
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    try {
      final request = await _client.getUrl(uri);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      final response = await request.close().timeout(
        const Duration(seconds: 12),
      );
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 12));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw WeatherHttpException(response.statusCode);
      }

      return jsonDecode(body) as Map<String, dynamic>;
    } on WeatherServiceException {
      rethrow;
    } on SocketException {
      throw const WeatherConnectionException();
    } on HandshakeException {
      throw const WeatherConnectionException();
    } on TimeoutException {
      throw const WeatherTimeoutException();
    } on HttpException {
      throw const WeatherServiceException();
    } on FormatException {
      throw const WeatherInvalidResponseException();
    } on TypeError {
      throw const WeatherInvalidResponseException();
    }
  }

  List<CitySuggestion> _toCitySuggestions(List<Map<String, dynamic>> places) {
    final seen = <String>{};
    final suggestions = <CitySuggestion>[];

    for (final place in places) {
      final country = _getCountryName(place);
      final admin1 = (place['admin1'] as String?)?.trim();
      final admin2 = (place['admin2'] as String?)?.trim();
      final countryCode = (place['country_code'] as String?)
          ?.trim()
          .toUpperCase();
      final name = place['name'] as String? ?? '';
      final latitude = (place['latitude'] as num?)?.toDouble();
      final longitude = (place['longitude'] as num?)?.toDouble();
      if (name.isEmpty || latitude == null || longitude == null) continue;

      final sourceId = place['id'];
      final key = sourceId == null
          ? '${_normalizeText(name)}-${_normalizeText(country)}-'
                '${latitude.toStringAsFixed(5)}-${longitude.toStringAsFixed(5)}'
          : 'geonames-$sourceId';
      if (!seen.add(key)) continue;

      suggestions.add(
        CitySuggestion(
          id: '$key-$latitude-$longitude',
          sourceId: (sourceId as num?)?.round(),
          name: name,
          country: country,
          admin1: admin1,
          admin2: admin2,
          countryCode: countryCode,
          latitude: latitude,
          longitude: longitude,
          label: _getPlaceLabel(place, country),
        ),
      );

      if (suggestions.length == 5) break;
    }

    return suggestions;
  }

  Future<List<Map<String, dynamic>>> _searchPlaces(
    String name, {
    required String languageCode,
    required int count,
  }) async {
    final json = await _getJson(
      Uri.parse(_geocodingUrl).replace(
        queryParameters: {
          'name': name,
          'count': '$count',
          'language': languageCode,
          'format': 'json',
        },
      ),
    );
    final results = json['results'];
    if (results is! List<dynamic>) return const [];
    return results.whereType<Map<String, dynamic>>().toList(growable: false);
  }

  SavedLocation _savedLocationFromPlace(Map<String, dynamic> place) {
    final country = _getCountryName(place);
    return SavedLocation(
      sourceId: (place['id'] as num?)?.round(),
      name: (place['name'] as String? ?? '').trim(),
      country: country,
      admin1: (place['admin1'] as String?)?.trim(),
      admin2: (place['admin2'] as String?)?.trim(),
      countryCode: (place['country_code'] as String?)?.trim().toUpperCase(),
      latitude: (place['latitude'] as num?)?.toDouble(),
      longitude: (place['longitude'] as num?)?.toDouble(),
      label: _getPlaceLabel(place, country),
      languageCode: _languageCode,
    );
  }

  Map<String, dynamic> _placeFromSavedLocation(SavedLocation location) => {
    'id': location.sourceId,
    'name': location.name,
    'country': location.country,
    'country_code': location.countryCode,
    'admin1': location.admin1,
    'admin2': location.admin2,
    'latitude': location.latitude,
    'longitude': location.longitude,
  };

  Map<String, dynamic>? _findLegacyPlace(
    SavedLocation location,
    List<Map<String, dynamic>> places,
  ) {
    final normalizedLabel = _normalizeText(location.label);
    for (final place in places) {
      final label = _getPlaceLabel(place, _getCountryName(place));
      if (_normalizeText(label) == normalizedLabel) return place;
    }

    final legacyParts = location.label
        .split(',')
        .map(_normalizeText)
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    if (legacyParts.length < 2) return null;
    for (final place in places) {
      final placeParts = _getPlaceLabel(place, _getCountryName(place))
          .split(',')
          .map(_normalizeText)
          .where((part) => part.isNotEmpty)
          .toList(growable: false);
      if (placeParts.length >= 2 &&
          placeParts.first == legacyParts.first &&
          placeParts.last == legacyParts.last &&
          legacyParts.skip(1).every(placeParts.contains)) {
        return place;
      }
    }
    return null;
  }

  Future<Map<String, String?>> _getAstronomy(
    Map<String, dynamic> place,
    String date,
    String offset,
  ) async {
    final latitude = _formatCoordinate(place['latitude']);
    final longitude = _formatCoordinate(place['longitude']);
    final cacheKey = '$latitude,$longitude,$date,$offset';
    final cached = _astronomyCache[cacheKey];
    if (cached != null) return cached;

    final tomorrow = _addDaysToDate(date, 1);
    final requests = await Future.wait([
      _safeAstronomyPart(latitude, longitude, date, offset, 'sun'),
      _safeAstronomyPart(latitude, longitude, tomorrow, offset, 'sun'),
      _safeAstronomyPart(latitude, longitude, date, offset, 'moon'),
      _safeAstronomyPart(latitude, longitude, tomorrow, offset, 'moon'),
    ]);

    final astronomy = <String, String?>{
      'sunRise':
          _getEventTime(requests[0], 'sunrise') ??
          _getEventTime(requests[1], 'sunrise'),
      'sunSet':
          _getEventTime(requests[0], 'sunset') ??
          _getEventTime(requests[1], 'sunset'),
      'moonRise':
          _getEventTime(requests[2], 'moonrise') ??
          _getEventTime(requests[3], 'moonrise'),
      'moonSet':
          _getEventTime(requests[2], 'moonset') ??
          _getEventTime(requests[3], 'moonset'),
    };
    if (astronomy.values.any((value) => value != null)) {
      _astronomyCache[cacheKey] = astronomy;
    }
    return astronomy;
  }

  Future<Map<String, dynamic>?> _safeAstronomyPart(
    String latitude,
    String longitude,
    String date,
    String offset,
    String type,
  ) async {
    try {
      return await _getAstronomyPart(latitude, longitude, date, offset, type);
    } on WeatherConnectionException {
      return null;
    } on WeatherServiceException {
      return null;
    }
  }

  Future<Map<String, dynamic>> _getAstronomyPart(
    String latitude,
    String longitude,
    String date,
    String offset,
    String type,
  ) {
    return _getJson(
      Uri.parse('$_astronomyUrl/$type').replace(
        queryParameters: {
          'lat': latitude,
          'lon': longitude,
          'date': date,
          'offset': offset,
        },
      ),
    );
  }

  WeatherViewModel _toViewModel(
    Map<String, dynamic> place,
    Map<String, dynamic> forecast,
    Map<String, String?> astronomy,
  ) {
    final currentValue = forecast['current'];
    final offsetValue = forecast['utc_offset_seconds'];
    if (currentValue is! Map<String, dynamic> || offsetValue is! num) {
      throw const WeatherInvalidResponseException();
    }
    final current = currentValue;
    final temperature = _requiredNum(current, 'temperature_2m');
    final windSpeed = _requiredNum(current, 'wind_speed_10m');
    final humidity = _requiredNum(current, 'relative_humidity_2m');
    final cloudCover = _requiredNum(current, 'cloud_cover').round();
    final weatherCode = _requiredNum(current, 'weather_code').round();
    final isDayValue = _requiredNum(current, 'is_day').round();
    final updatedAt = current['time'] is String
        ? current['time'] as String
        : '';
    final offsetSeconds = offsetValue.round();
    final resolvedAstronomy = _withForecastSunFallback(
      astronomy,
      forecast,
      offsetSeconds,
    );
    final localIso = _toLocalIso(_getLocalNow(offsetSeconds));
    final isDaylight =
        resolvedAstronomy['sunRise'] == null ||
            resolvedAstronomy['sunSet'] == null
        ? isDayValue == 1
        : _isDaylight(
            localIso,
            resolvedAstronomy['sunRise'],
            resolvedAstronomy['sunSet'],
          );
    final referenceDate = _formatDate(_getLocalNow(offsetSeconds));

    final hourlyForecast = _toHourlyForecast(forecast, offsetSeconds);
    return WeatherViewModel(
      city: place['name'] as String? ?? _localized('Località', 'Location'),
      country: _getCountryName(place),
      locationLabel: _getPlaceLabel(place, _getCountryName(place)),
      savedLocation: _savedLocationFromPlace(place),
      temperature: temperature.round(),
      windSpeed: windSpeed.round(),
      humidity: humidity.round(),
      cloudCover: cloudCover,
      description: _getWeatherDescription(weatherCode),
      iconUrl: _getWeatherIconUrl(weatherCode, isDaylight),
      theme: _getWeatherTheme(
        weatherCode,
        cloudCover,
        isDaylight,
        localIso,
        resolvedAstronomy['sunRise'],
        resolvedAstronomy['sunSet'],
      ),
      weatherCode: weatherCode,
      utcOffsetSeconds: offsetSeconds,
      isDaylight: isDaylight,
      sunRise: resolvedAstronomy['sunRise'],
      sunSet: resolvedAstronomy['sunSet'],
      moonRise: resolvedAstronomy['moonRise'],
      moonSet: resolvedAstronomy['moonSet'],
      sunRiseLabel: _formatEventTime(
        resolvedAstronomy['sunRise'],
        referenceDate,
      ),
      sunSetLabel: _formatEventTime(resolvedAstronomy['sunSet'], referenceDate),
      moonRiseLabel: _formatEventTime(
        resolvedAstronomy['moonRise'],
        referenceDate,
      ),
      moonSetLabel: _formatEventTime(
        resolvedAstronomy['moonSet'],
        referenceDate,
      ),
      localDateTime: _formatCurrentDateTime(offsetSeconds),
      updatedAtLabel: _formatApiDateTime(updatedAt),
      hourlyForecast: hourlyForecast,
      dailyForecast: _toDailyForecast(forecast, offsetSeconds, hourlyForecast),
    );
  }

  num _requiredNum(Map<String, dynamic> source, String key) {
    final value = source[key];
    if (value is! num || !value.isFinite) {
      throw const WeatherInvalidResponseException();
    }
    return value;
  }

  Map<String, String?> _withForecastSunFallback(
    Map<String, String?> astronomy,
    Map<String, dynamic> forecast,
    int offsetSeconds,
  ) {
    final resolved = <String, String?>{...astronomy};
    if (resolved['sunRise'] != null && resolved['sunSet'] != null) {
      return resolved;
    }
    final daily = forecast['daily'];
    if (daily is! Map<String, dynamic>) return resolved;
    final dates = _optionalStringList(daily['time']);
    final sunrises = _optionalStringList(daily['sunrise']);
    final sunsets = _optionalStringList(daily['sunset']);
    final today = _formatDate(_getLocalNow(offsetSeconds));
    final index = dates.indexOf(today);
    if (index < 0) return resolved;
    if (resolved['sunRise'] == null && index < sunrises.length) {
      resolved['sunRise'] = sunrises[index];
    }
    if (resolved['sunSet'] == null && index < sunsets.length) {
      resolved['sunSet'] = sunsets[index];
    }
    return resolved;
  }

  List<HourlyForecast> _toHourlyForecast(
    Map<String, dynamic> forecast,
    int offsetSeconds,
  ) {
    final hourlyValue = forecast['hourly'];
    if (hourlyValue is! Map<String, dynamic>) return const [];
    final hourly = hourlyValue;
    final times = _optionalStringList(hourly['time']);
    final temperatures = _optionalNumList(hourly['temperature_2m']);
    final precipitation = _optionalNumList(hourly['precipitation_probability']);
    final codes = _optionalNumList(hourly['weather_code']);
    final daylight = _optionalNumList(hourly['is_day']);
    final apparentTemperatures = _optionalNumList(
      hourly['apparent_temperature'],
    );
    final humidity = _optionalNumList(hourly['relative_humidity_2m']);
    final cloudCover = _optionalNumList(hourly['cloud_cover']);
    final windSpeed = _optionalNumList(hourly['wind_speed_10m']);
    final windGust = _optionalNumList(hourly['wind_gusts_10m']);
    final precipitationAmount = _optionalNumList(hourly['precipitation']);
    final length = times.length;
    if (length == 0) return const [];

    final currentTime = _getLocalNow(offsetSeconds);
    var startIndex = 0;
    final currentHour = DateTime(
      currentTime.year,
      currentTime.month,
      currentTime.day,
      currentTime.hour,
    );
    // "Prossime 24 ore" indica le prossime 24 fasce orarie complete.
    // Alle 17:41, ad esempio, mostriamo 18:00 -> 17:00 del giorno dopo.
    final firstForecastHour = currentHour.add(const Duration(hours: 1));
    final found = times.indexWhere((value) {
      if (value == null) return false;
      final time = DateTime.tryParse(value);
      return time != null && !time.isBefore(firstForecastHour);
    });
    if (found >= 0) startIndex = found;

    final result = <HourlyForecast>[];
    for (var index = startIndex; index < length; index++) {
      final timeValue = times[index];
      final temperature = index < temperatures.length
          ? temperatures[index]
          : null;
      final probability = index < precipitation.length
          ? precipitation[index]
          : null;
      final codeValue = index < codes.length ? codes[index] : null;
      final daylightValue = index < daylight.length ? daylight[index] : null;
      if (timeValue == null ||
          temperature == null ||
          probability == null ||
          codeValue == null ||
          daylightValue == null) {
        continue;
      }
      final time = DateTime.tryParse(timeValue);
      if (time == null) continue;
      final code = codeValue.round();
      final isDaylight = daylightValue.round() == 1;
      result.add(
        HourlyForecast(
          localDateTime: time,
          timeLabel: '${_two(time.hour)}:00',
          temperature: temperature.round(),
          precipitationProbability: probability.round().clamp(0, 100),
          description: _getWeatherDescription(code),
          iconUrl: _getWeatherIconUrl(code, isDaylight),
          apparentTemperature: _roundedAt(apparentTemperatures, index),
          humidity: _roundedAt(humidity, index),
          cloudCover: _roundedAt(cloudCover, index),
          windSpeed: _roundedAt(windSpeed, index),
          windGust: _roundedAt(windGust, index),
          precipitationAmount: _doubleAt(precipitationAmount, index),
        ),
      );
    }
    return result;
  }

  List<HourlyForecast> _futureHourlyForecast(
    List<HourlyForecast> forecast,
    DateTime localNow,
  ) {
    final currentHour = DateTime(
      localNow.year,
      localNow.month,
      localNow.day,
      localNow.hour,
    );
    final firstForecastHour = currentHour.add(const Duration(hours: 1));
    return forecast
        .where((item) => !item.localDateTime.isBefore(firstForecastHour))
        .toList(growable: false);
  }

  List<DailyForecast> _toDailyForecast(
    Map<String, dynamic> forecast,
    int offsetSeconds,
    List<HourlyForecast> hourlyForecast,
  ) {
    final dailyValue = forecast['daily'];
    if (dailyValue is! Map<String, dynamic>) return const [];
    final daily = dailyValue;
    final dates = _optionalStringList(daily['time']);
    final minimums = _optionalNumList(daily['temperature_2m_min']);
    final maximums = _optionalNumList(daily['temperature_2m_max']);
    final precipitation = _optionalNumList(
      daily['precipitation_probability_max'],
    );
    final codes = _optionalNumList(daily['weather_code']);
    final apparentMinimums = _optionalNumList(
      daily['apparent_temperature_min'],
    );
    final apparentMaximums = _optionalNumList(
      daily['apparent_temperature_max'],
    );
    final precipitationAmounts = _optionalNumList(daily['precipitation_sum']);
    final rainAmounts = _optionalNumList(daily['rain_sum']);
    final showersAmounts = _optionalNumList(daily['showers_sum']);
    final snowfallAmounts = _optionalNumList(daily['snowfall_sum']);
    final maximumWindSpeeds = _optionalNumList(daily['wind_speed_10m_max']);
    final maximumWindGusts = _optionalNumList(daily['wind_gusts_10m_max']);
    final uvIndices = _optionalNumList(daily['uv_index_max']);
    final sunrises = _optionalStringList(daily['sunrise']);
    final sunsets = _optionalStringList(daily['sunset']);
    final length = dates.length;

    final localNow = _getLocalNow(offsetSeconds);
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    final result = <DailyForecast>[];
    for (var index = 0; index < length && result.length < 7; index++) {
      final dateValue = dates[index];
      final minimum = index < minimums.length ? minimums[index] : null;
      final maximum = index < maximums.length ? maximums[index] : null;
      final probability = index < precipitation.length
          ? precipitation[index]
          : null;
      final codeValue = index < codes.length ? codes[index] : null;
      if (dateValue == null ||
          minimum == null ||
          maximum == null ||
          probability == null ||
          codeValue == null) {
        continue;
      }
      final date = DateTime.tryParse(dateValue);
      if (date == null || !date.isAfter(today)) continue;
      final code = codeValue.round();
      final precipitationProbability = probability.round().clamp(0, 100);
      final morningSummary = _hourlySummaryForRange(
        forecast,
        date,
        startHour: 6,
        endHour: 12,
        localNow: localNow,
      );
      final eveningSummary = _hourlySummaryForRange(
        forecast,
        date,
        startHour: 18,
        endHour: 24,
        localNow: localNow,
      );
      final dailySummary = _hourlySummaryForRange(
        forecast,
        date,
        startHour: 0,
        endHour: 24,
        localNow: localNow,
      );
      final prevalentCode = dailySummary?.code ?? code;
      final officialCategory = _weatherCategory(code);
      final prevalentCategory = _weatherCategory(prevalentCode);
      final hasSeparateOfficialEvent =
          officialCategory >= 3 &&
          officialCategory <= 7 &&
          officialCategory != prevalentCategory &&
          _categorySeverity(officialCategory) >
              _categorySeverity(prevalentCategory);
      result.add(
        DailyForecast(
          dayLabel: _weekdayLabel(date.weekday),
          dateLabel: '${date.day} ${_months[date.month - 1]}',
          minimumTemperature: minimum.round(),
          maximumTemperature: maximum.round(),
          precipitationProbability: precipitationProbability,
          description: _getWeatherDescription(prevalentCode),
          iconUrl: _getWeatherIconUrl(prevalentCode, true),
          eventDescription: hasSeparateOfficialEvent
              ? _getWeatherDescription(code)
              : null,
          eventProbability: hasSeparateOfficialEvent
              ? precipitationProbability
              : null,
          date: date,
          minimumApparentTemperature: _roundedAt(apparentMinimums, index),
          maximumApparentTemperature: _roundedAt(apparentMaximums, index),
          precipitationAmount: _doubleAt(precipitationAmounts, index),
          rainAmount: _doubleAt(rainAmounts, index),
          showersAmount: _doubleAt(showersAmounts, index),
          snowfallAmount: _doubleAt(snowfallAmounts, index),
          maximumWindSpeed: _roundedAt(maximumWindSpeeds, index),
          maximumWindGust: _roundedAt(maximumWindGusts, index),
          uvIndex: _doubleAt(uvIndices, index),
          sunriseLabel: _timeAt(sunrises, index),
          sunsetLabel: _timeAt(sunsets, index),
          hourlyForecast: hourlyForecast
              .where((item) => _isSameDate(item.localDateTime, date))
              .toList(growable: false),
          morningForecast: _toDailyPeriodForecast(
            morningSummary,
            label: _localized('Mattina', 'Morning'),
            timeRangeLabel: '06–12',
            forceDaylightIcon: true,
          ),
          eveningForecast: _toDailyPeriodForecast(
            eveningSummary,
            label: _localized('Sera', 'Evening'),
            timeRangeLabel: '18–24',
            forceDaylightIcon: false,
          ),
        ),
      );
    }
    return result;
  }

  DailyPeriodForecast? _toDailyPeriodForecast(
    _PeriodSummary? summary, {
    required String label,
    required String timeRangeLabel,
    required bool forceDaylightIcon,
  }) {
    if (summary == null) return null;
    return DailyPeriodForecast(
      label: label,
      timeRangeLabel: timeRangeLabel,
      minimumTemperature: summary.minimumTemperature,
      maximumTemperature: summary.maximumTemperature,
      precipitationProbability: summary.precipitationProbability,
      description: _getWeatherDescription(summary.code),
      iconUrl: _getWeatherIconUrl(summary.code, forceDaylightIcon),
      eventDescription: summary.eventCode == null
          ? null
          : _getWeatherDescription(summary.eventCode!),
      eventProbability: summary.eventProbability,
    );
  }

  _PeriodSummary? _hourlySummaryForRange(
    Map<String, dynamic> forecast,
    DateTime date, {
    required int startHour,
    required int endHour,
    required DateTime localNow,
    bool excludeElapsedHours = false,
  }) {
    final hourlyValue = forecast['hourly'];
    if (hourlyValue is! Map<String, dynamic>) return null;
    final hourly = hourlyValue;
    final times = _optionalStringList(hourly['time']);
    final temperatures = _optionalNumList(hourly['temperature_2m']);
    final probabilities = _optionalNumList(hourly['precipitation_probability']);
    final codes = _optionalNumList(hourly['weather_code']);
    final length = times.length;
    final firstFutureHour = DateTime(
      localNow.year,
      localNow.month,
      localNow.day,
      localNow.hour,
    ).add(const Duration(hours: 1));
    final candidates =
        <({int code, int probability, int temperature, DateTime time})>[];

    for (var index = 0; index < length; index++) {
      final timeValue = times[index];
      final temperature = index < temperatures.length
          ? temperatures[index]
          : null;
      final probability = index < probabilities.length
          ? probabilities[index]
          : null;
      final code = index < codes.length ? codes[index] : null;
      if (timeValue == null ||
          temperature == null ||
          probability == null ||
          code == null) {
        continue;
      }
      final time = DateTime.tryParse(timeValue);
      if (time == null ||
          !_isSameDate(time, date) ||
          time.hour < startHour ||
          time.hour >= endHour ||
          (excludeElapsedHours &&
              _isSameDate(date, localNow) &&
              time.isBefore(firstFutureHour))) {
        continue;
      }
      candidates.add((
        code: code.round(),
        probability: probability.round().clamp(0, 100),
        temperature: temperature.round(),
        time: time,
      ));
    }
    if (candidates.isEmpty) return null;

    final maxProbability = candidates
        .map((item) => item.probability)
        .reduce(max);
    final temperaturesInRange = candidates.map((item) => item.temperature);
    final prevalentCode = _getPrevalentWeatherCode(
      candidates.map((item) => item.code),
    );
    final event = _significantEventCandidate(candidates, prevalentCode);
    return _PeriodSummary(
      code: prevalentCode,
      precipitationProbability: maxProbability,
      minimumTemperature: temperaturesInRange.reduce(min),
      maximumTemperature: temperaturesInRange.reduce(max),
      eventCode: event?.code,
      eventProbability: event == null || !_isPrecipitationCode(event.code)
          ? null
          : event.probability,
    );
  }

  ({int code, int probability, int temperature, DateTime time})?
  _significantEventCandidate(
    List<({int code, int probability, int temperature, DateTime time})>
    candidates,
    int prevalentCode,
  ) {
    final prevalentCategory = _weatherCategory(prevalentCode);
    final events = candidates.where((item) {
      final category = _weatherCategory(item.code);
      return category >= 3 && category <= 7 && category != prevalentCategory;
    }).toList();
    if (events.isEmpty) return null;
    events.sort((first, second) {
      final categoryOrder = _categorySeverity(
        _weatherCategory(second.code),
      ).compareTo(_categorySeverity(_weatherCategory(first.code)));
      if (categoryOrder != 0) return categoryOrder;
      final codeOrder = second.code.compareTo(first.code);
      if (codeOrder != 0) return codeOrder;
      return second.probability.compareTo(first.probability);
    });
    return events.first;
  }

  int _getPrevalentWeatherCode(Iterable<int> codes) {
    final categoryOccurrences = <int, int>{};
    for (final code in codes) {
      final category = _weatherCategory(code);
      categoryOccurrences.update(
        category,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    final prevalentCategory = categoryOccurrences.keys.reduce((best, current) {
      final bestCount = categoryOccurrences[best]!;
      final currentCount = categoryOccurrences[current]!;
      if (currentCount != bestCount)
        return currentCount > bestCount ? current : best;
      return _categorySeverity(current) > _categorySeverity(best)
          ? current
          : best;
    });
    final codeOccurrences = <int, int>{};
    for (final code in codes.where(
      (code) => _weatherCategory(code) == prevalentCategory,
    )) {
      codeOccurrences.update(code, (count) => count + 1, ifAbsent: () => 1);
    }
    return codeOccurrences.keys.reduce((best, current) {
      final bestCount = codeOccurrences[best]!;
      final currentCount = codeOccurrences[current]!;
      if (currentCount != bestCount)
        return currentCount > bestCount ? current : best;
      return current > best ? current : best;
    });
  }

  int _categorySeverity(int category) => category == 8 ? -1 : category;

  bool _isPrecipitationCode(int code) {
    final category = _weatherCategory(code);
    return category >= 4 && category <= 7;
  }

  int _weatherCategory(int code) {
    if (code == 0) return 0;
    if ([1, 2].contains(code)) return 1;
    if (code == 3) return 2;
    if ([45, 48].contains(code)) return 3;
    if ([51, 53, 55, 56, 57].contains(code)) return 4;
    if ([61, 63, 65, 66, 67, 80, 81, 82].contains(code)) return 5;
    if ([71, 73, 75, 77, 85, 86].contains(code)) return 6;
    if ([95, 96, 99].contains(code)) return 7;
    return 8;
  }

  bool _isSameDate(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;

  List<num?> _optionalNumList(Object? value) =>
      (value as List<dynamic>? ?? const [])
          .map((item) => item is num ? item : null)
          .toList(growable: false);

  List<String?> _optionalStringList(Object? value) =>
      (value as List<dynamic>? ?? const [])
          .map((item) => item is String ? item : null)
          .toList(growable: false);

  int? _roundedAt(List<num?> values, int index) =>
      index < values.length ? values[index]?.round() : null;

  double? _doubleAt(List<num?> values, int index) =>
      index < values.length ? values[index]?.toDouble() : null;

  String? _timeAt(List<String?> values, int index) {
    if (index >= values.length) return null;
    final value = values[index];
    if (value == null) return null;
    final separator = value.indexOf('T');
    if (separator < 0 || value.length < separator + 6) return null;
    return value.substring(separator + 1, separator + 6);
  }

  String _weekdayLabel(int weekday) => (_isEnglish
      ? const [
          'Monday',
          'Tuesday',
          'Wednesday',
          'Thursday',
          'Friday',
          'Saturday',
          'Sunday',
        ]
      : const [
          'Lunedì',
          'Martedì',
          'Mercoledì',
          'Giovedì',
          'Venerdì',
          'Sabato',
          'Domenica',
        ])[weekday - 1];

  String _getCountryName(Map<String, dynamic> place) {
    final country = (place['country'] as String?)?.trim();
    final countryCode = (place['country_code'] as String?)
        ?.trim()
        .toUpperCase();
    final admin = (place['admin1'] as String?)?.trim();

    if (country != null && country.isNotEmpty) return country;
    if (countryCode != null && _countryNamesByCode.containsKey(countryCode))
      return _countryNamesByCode[countryCode]!;
    if (admin != null && admin.isNotEmpty) return admin;
    return _localized('Nazione non disponibile', 'Country unavailable');
  }

  String _getPlaceLabel(Map<String, dynamic> place, String country) {
    final name = place['name'] as String? ?? '';
    final admin1 = (place['admin1'] as String?)?.trim();
    final parts = <String>[name];
    for (final value in [admin1, country]) {
      if (value == null || value.isEmpty) continue;
      final normalizedValue = _normalizeText(value);
      final alreadyPresent = parts.any(
        (part) => _normalizeText(part) == normalizedValue,
      );
      if (!alreadyPresent) parts.add(value);
    }
    return parts.join(', ');
  }

  String? _getEventTime(Map<String, dynamic>? response, String key) {
    if (response == null) return null;
    final properties = response['properties'] as Map<String, dynamic>?;
    final value = properties?[key];
    if (value is Map<String, dynamic>) return value['time'] as String?;
    return null;
  }

  Map<String, dynamic>? _findBestPlace(
    String query,
    List<Map<String, dynamic>> places,
  ) {
    final normalizedQuery = _normalizeText(query);
    for (final place in places) {
      final completeLabel = _getPlaceLabel(place, _getCountryName(place));
      if (_normalizeText(completeLabel) == normalizedQuery) return place;
    }

    final acceptedNames = _getAcceptedNames(_getSearchName(query));
    for (final place in places) {
      final normalizedName = _normalizeText(place['name'] as String? ?? '');
      final accepted = acceptedNames.any(
        (name) => normalizedName == name || normalizedName.startsWith('$name '),
      );
      if (accepted) return place;
    }
    return null;
  }

  List<String> _getAcceptedNames(String query) {
    final normalized = _normalizeText(query);
    return [normalized, ...(_cityAliases[normalized] ?? [])];
  }

  String _getSearchName(String query) => query.split(',').first.trim();

  String _normalizeText(String value) {
    const accents = {
      '\u00e0': 'a',
      '\u00e1': 'a',
      '\u00e8': 'e',
      '\u00e9': 'e',
      '\u00ec': 'i',
      '\u00ed': 'i',
      '\u00f2': 'o',
      '\u00f3': 'o',
      '\u00f9': 'u',
      '\u00fa': 'u',
    };
    final buffer = StringBuffer();
    for (final codeUnit in value.toLowerCase().trim().codeUnits) {
      final char = String.fromCharCode(codeUnit);
      buffer.write(accents[char] ?? char);
    }
    return buffer.toString();
  }

  DateTime _getLocalNow(int offsetSeconds) =>
      _now().toUtc().add(Duration(seconds: offsetSeconds));

  bool _isDaylight(String localIso, String? sunrise, String? sunset) {
    if (sunrise == null || sunset == null) return false;
    return localIso.compareTo(_normalizeEventIso(sunrise)) >= 0 &&
        localIso.compareTo(_normalizeEventIso(sunset)) < 0;
  }

  String _formatCurrentDateTime(int offsetSeconds) {
    final date = _getLocalNow(offsetSeconds);
    return '${_two(date.day)} ${_months[date.month - 1]} ${date.year}, ${_two(date.hour)}:${_two(date.minute)}:${_two(date.second)}';
  }

  String _formatApiDateTime(String localDateTime) {
    if (!localDateTime.contains('T')) {
      return _localized('Non disponibile', 'Not available');
    }
    final parts = localDateTime.split('T');
    final date = parts[0].split('-').map(int.tryParse).toList();
    final time = parts[1].split(':');
    if (date.length < 3 || date.any((value) => value == null))
      return _localized('Non disponibile', 'Not available');
    final at = _localized('alle', 'at');
    return '${date[2]} ${_months[(date[1] ?? 1) - 1]} ${date[0]}, $at ${time[0]}:${time.length > 1 ? time[1] : '00'}';
  }

  String _formatEventTime(String? value, String referenceDate) {
    if (value == null) return _localized('Non disponibile', 'Not available');
    final eventIso = _normalizeEventIso(value);
    if (!eventIso.contains('T')) {
      return _localized('Non disponibile', 'Not available');
    }
    final parts = eventIso.split('T');
    final time = parts[1].split(':');
    final label = '${time[0]}:${time.length > 1 ? time[1] : '00'}';
    if (parts[0] == referenceDate) return label;
    final date = parts[0].split('-').map(int.tryParse).toList();
    if (date.length < 3 || date.any((value) => value == null)) return label;
    return '${date[2]} ${_months[(date[1] ?? 1) - 1]} ${date[0]}, $label';
  }

  String _normalizeEventIso(String value) =>
      value.replaceFirst(RegExp(r'([+-]\d{2}:\d{2}|Z)$'), '');

  String _getWeatherDescription(int code) {
    const descriptions = <int, (String, String)>{
      0: ('Sereno', 'Clear sky'),
      1: ('Prevalentemente sereno', 'Mainly clear'),
      2: ('Parzialmente nuvoloso', 'Partly cloudy'),
      3: ('Coperto', 'Overcast'),
      45: ('Nebbia', 'Fog'),
      48: ('Nebbia con brina', 'Rime fog'),
      51: ('Pioviggine debole', 'Light drizzle'),
      53: ('Pioviggine moderata', 'Moderate drizzle'),
      55: ('Pioviggine intensa', 'Heavy drizzle'),
      56: ('Pioviggine gelata debole', 'Light freezing drizzle'),
      57: ('Pioviggine gelata intensa', 'Heavy freezing drizzle'),
      61: ('Pioggia debole', 'Light rain'),
      63: ('Pioggia moderata', 'Moderate rain'),
      65: ('Pioggia forte', 'Heavy rain'),
      66: ('Pioggia gelata debole', 'Light freezing rain'),
      67: ('Pioggia gelata forte', 'Heavy freezing rain'),
      71: ('Neve debole', 'Light snow'),
      73: ('Neve moderata', 'Moderate snow'),
      75: ('Neve forte', 'Heavy snow'),
      77: ('Granelli di neve', 'Snow grains'),
      80: ('Rovesci deboli', 'Light rain showers'),
      81: ('Rovesci moderati', 'Moderate rain showers'),
      82: ('Rovesci violenti', 'Violent rain showers'),
      85: ('Rovesci di neve deboli', 'Light snow showers'),
      86: ('Rovesci di neve forti', 'Heavy snow showers'),
      95: ('Temporale', 'Thunderstorm'),
      96: ('Temporale con grandine', 'Thunderstorm with hail'),
      99: ('Temporale con grandine forte', 'Thunderstorm with heavy hail'),
    };
    final value = descriptions[code];
    if (value == null) {
      return _localized('Condizioni variabili', 'Variable conditions');
    }
    return _isEnglish ? value.$2 : value.$1;
  }

  String _getWeatherIconUrl(int code, bool isDaylight) {
    final moment = isDaylight ? 'day' : 'night';
    var iconCode = 113;
    if ([1, 2].contains(code)) iconCode = 116;
    if (code == 3) iconCode = 122;
    if ([45, 48].contains(code)) iconCode = 248;
    if ([51, 53, 55, 56, 57].contains(code)) iconCode = 266;
    if ([61, 63, 65, 66, 67, 80, 81, 82].contains(code)) iconCode = 302;
    if ([71, 73, 75, 77, 85, 86].contains(code)) iconCode = 338;
    if ([95, 96, 99].contains(code)) iconCode = 389;
    return 'assets/weather_icons/$moment/$iconCode.png';
  }

  WeatherTheme _getWeatherTheme(
    int code,
    int cloudCover,
    bool isDaylight,
    String localIso,
    String? sunrise,
    String? sunset,
  ) {
    if ([95, 96, 99].contains(code)) return WeatherTheme.stormy;
    if ([71, 73, 75, 77, 85, 86].contains(code)) return WeatherTheme.snowy;
    if ([61, 63, 65, 66, 67, 80, 81, 82, 51, 53, 55, 56, 57].contains(code))
      return WeatherTheme.rainy;
    if ([45, 48].contains(code)) return WeatherTheme.foggy;
    if ([1, 2].contains(code) || (cloudCover > 15 && cloudCover <= 65)) {
      return isDaylight
          ? WeatherTheme.partlyCloudy
          : WeatherTheme.partlyCloudyNight;
    }
    if (code == 3 || cloudCover > 65) {
      return isDaylight ? WeatherTheme.cloudy : WeatherTheme.cloudyNight;
    }
    if (_isNearSunrise(localIso, sunrise)) return WeatherTheme.sunrise;
    if (_isNearSunset(localIso, sunset))
      return _isAfterSunset(localIso, sunset)
          ? WeatherTheme.sunsetGlow
          : WeatherTheme.sunset;
    if (!isDaylight) return WeatherTheme.night;
    if (code == 0) return WeatherTheme.sunny;
    return WeatherTheme.standard;
  }

  bool _isNearSunrise(String localIso, String? sunrise) {
    if (sunrise == null) return false;
    final value = _normalizeEventIso(sunrise);
    return localIso.compareTo(_addMinutes(value, -30)) >= 0 &&
        localIso.compareTo(_addMinutes(value, 60)) < 0;
  }

  bool _isNearSunset(String localIso, String? sunset) {
    if (sunset == null) return false;
    final value = _normalizeEventIso(sunset);
    return localIso.compareTo(_addMinutes(value, -60)) >= 0 &&
        localIso.compareTo(_addMinutes(value, 30)) < 0;
  }

  bool _isAfterSunset(String localIso, String? sunset) =>
      sunset != null && localIso.compareTo(_normalizeEventIso(sunset)) >= 0;

  bool _isNightTheme(WeatherTheme theme) {
    return theme == WeatherTheme.night ||
        theme == WeatherTheme.partlyCloudyNight ||
        theme == WeatherTheme.cloudyNight;
  }

  String _addMinutes(String localIso, int minutes) =>
      _toLocalIso(DateTime.parse(localIso).add(Duration(minutes: minutes)));
  String _addDaysToDate(String date, int days) =>
      _formatDate(DateTime.parse(date).add(Duration(days: days)));
  String _formatDate(DateTime date) =>
      '${date.year}-${_two(date.month)}-${_two(date.day)}';
  String _toLocalIso(DateTime date) =>
      '${date.year}-${_two(date.month)}-${_two(date.day)}T${_two(date.hour)}:${_two(date.minute)}:${_two(date.second)}';

  String _formatOffset(int offsetSeconds) {
    final sign = offsetSeconds >= 0 ? '+' : '-';
    final value = offsetSeconds.abs();
    final hours = value ~/ 3600;
    final minutes = (value % 3600) ~/ 60;
    return '$sign${_two(hours)}:${_two(minutes)}';
  }

  String _formatCoordinate(Object? value) {
    final coordinate = (value as num?)?.toDouble();
    if (coordinate == null) throw const WeatherServiceException();
    return coordinate.toStringAsFixed(4);
  }

  double _progress(String currentIso, String startIso, String endIso) {
    final start = DateTime.parse(startIso).millisecondsSinceEpoch;
    final end = DateTime.parse(endIso).millisecondsSinceEpoch;
    final current = DateTime.parse(currentIso).millisecondsSinceEpoch;
    return ((current - start) / (end - start)).clamp(0, 1).toDouble();
  }

  double _lerp(double start, double end, double progress) =>
      start + (end - start) * progress;
  double _easeIn(double progress) => progress * progress;
  double _easeOut(double progress) => 1 - pow(1 - progress, 2).toDouble();
  String _two(int value) => value.toString().padLeft(2, '0');
}
