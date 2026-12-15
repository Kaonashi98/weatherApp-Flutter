import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../data/country_names.dart';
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
  const WeatherHttpException(this.statusCode, {this.retryAfter});

  final int statusCode;
  final Duration? retryAfter;

  bool get isTemporary => statusCode == 429 || statusCode >= 500;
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
    required this.sampleCount,
    required this.coveredSixHourPeriods,
  });

  final int code;
  final int precipitationProbability;
  final int minimumTemperature;
  final int maximumTemperature;
  final int sampleCount;
  final int coveredSixHourPeriods;
}

class WeatherService {
  static final _timeZones = (() {
    tz_data.initializeTimeZones();
    return tz.timeZoneDatabase.locations;
  })();

  static const _maxAutocompleteSuggestions = 15;
  static const _defaultGeocodingUrl =
      'https://geocoding-api.open-meteo.com/v1/search';
  static const _defaultGeocodingGetUrl =
      'https://geocoding-api.open-meteo.com/v1/get';
  static const _defaultForecastUrl = 'https://api.open-meteo.com/v1/forecast';
  static const _defaultAirQualityUrl =
      'https://air-quality-api.open-meteo.com/v1/air-quality';
  static const _userAgent =
      'WeatherAppFlutter/1.4 (https://github.com/Kaonashi98/weatherApp-Flutter)';

  WeatherService({
    String? geocodingUrl,
    String? geocodingGetUrl,
    String? forecastUrl,
    String? airQualityUrl,
    HttpClient? client,
    DateTime Function()? now,
    bool? synchronizeClockWithForecast,
  }) : _geocodingUrl = geocodingUrl ?? _defaultGeocodingUrl,
       _geocodingGetUrl = geocodingGetUrl ?? _defaultGeocodingGetUrl,
       _forecastUrl = forecastUrl ?? _defaultForecastUrl,
       _airQualityUrl =
           airQualityUrl ??
           (forecastUrl == null ? _defaultAirQualityUrl : null),
       _client = client ?? HttpClient(),
       _now = now ?? DateTime.now,
       _synchronizeClockWithForecast =
           synchronizeClockWithForecast ?? now == null {
    _client.connectionTimeout = const Duration(seconds: 12);
  }

  final String _geocodingUrl;
  final String _geocodingGetUrl;
  final String _forecastUrl;
  final String? _airQualityUrl;
  final HttpClient _client;
  final DateTime Function() _now;
  final bool _synchronizeClockWithForecast;
  DateTime? _networkUtcAnchor;
  Stopwatch? _networkClock;
  final _retryDeadlines = <String, (DateTime, int)>{};
  String _languageCode = 'it';
  String? _searchCountryCode;
  WeatherUnitSystem _unitSystem = WeatherUnitSystem.metric;

  void setLanguageCode(String languageCode) {
    _languageCode = languageCode.toLowerCase() == 'it' ? 'it' : 'en';
  }

  void setSearchCountryCode(String? countryCode) {
    final normalizedCountryCode = countryCode?.trim().toUpperCase();
    _searchCountryCode =
        normalizedCountryCode != null &&
            RegExp(r'^[A-Z]{2}$').hasMatch(normalizedCountryCode)
        ? normalizedCountryCode
        : null;
  }

  void setUnitSystem(WeatherUnitSystem unitSystem) {
    _unitSystem = unitSystem;
  }

  SavedLocation standardizeSavedLocationCountry(SavedLocation location) {
    final place = _placeFromSavedLocation(location);
    final country = _getCountryName(place);
    return SavedLocation(
      sourceId: location.sourceId,
      name: location.name,
      country: country,
      admin1: location.admin1,
      admin2: location.admin2,
      countryCode: location.countryCode?.trim().toUpperCase(),
      timezoneId: location.timezoneId,
      latitude: location.latitude,
      longitude: location.longitude,
      label: _getPlaceLabel(place, country),
      languageCode: location.languageCode,
    );
  }

  bool get _isEnglish => _languageCode == 'en';
  String _localized(String italian, String english) =>
      _isEnglish ? english : italian;

  final Map<String, List<String>> _cityAliases = const {
    'seoul': ['seul'],
    'seul': ['seoul'],
    'rome': ['roma'],
    'roma': ['rome'],
    'milan': ['milano'],
    'milano': ['milan'],
    'beijing': ['pechino'],
    'pechino': ['beijing'],
    'new york': ['new york city'],
    'citta del messico': ['mexico city'],
    'rio de janeiro': ['rio'],
  };

  static const _activePopulatedPlaceFeatureCodes = {
    'PPL',
    'PPLA',
    'PPLA2',
    'PPLA3',
    'PPLA4',
    'PPLA5',
    'PPLC',
    'PPLG',
  };

  Map<String, String> _countryNamesForLanguage(String languageCode) =>
      languageCode.toLowerCase() == 'en'
      ? countryNamesEnByCode
      : countryNamesItByCode;

  void dispose() {
    _networkClock?.stop();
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
    final searchQuery = _getGeocodingQuery(query);
    final searchName = _getSearchName(searchQuery);
    if (searchName.length < 2) return [];

    final languageCode = _languageCode;
    final searches = <Future<List<Map<String, dynamic>>>>[
      _searchPlaces(searchQuery, languageCode: languageCode, count: 100),
    ];
    final searchCountryCode = _searchCountryCode;
    if (!searchQuery.contains(',') && searchCountryCode != null) {
      searches.add(
        _searchPlaces(
          searchQuery,
          languageCode: languageCode,
          count: 100,
          countryCode: searchCountryCode,
        ),
      );
    }
    Object? searchError;
    final resultBatches = await Future.wait(
      searches.map((search) async {
        try {
          return await search;
        } on WeatherConnectionException catch (error) {
          searchError ??= error;
        } on WeatherServiceException catch (error) {
          searchError ??= error;
        }
        return null;
      }),
    );
    if (resultBatches.every((batch) => batch == null)) throw searchError!;
    final results = <Map<String, dynamic>>[
      for (final batch in resultBatches.nonNulls) ...batch,
    ];
    final searchablePlaces = await _addSearchNames(
      results,
      searchQuery,
      languageCode: languageCode,
      count: 100,
    );
    return _toCitySuggestions(searchablePlaces, searchQuery: searchQuery);
  }

  Future<WeatherViewModel> getWeatherForSuggestion(CitySuggestion suggestion) {
    return _getWeatherForPlace({
      'id': suggestion.sourceId,
      'name': suggestion.name,
      'country': suggestion.country,
      'country_code': suggestion.countryCode,
      'admin1': suggestion.admin1,
      'admin2': suggestion.admin2,
      'timezone': suggestion.timezoneId,
      'latitude': suggestion.latitude,
      'longitude': suggestion.longitude,
    });
  }

  Future<WeatherViewModel> getWeatherForCoordinates({
    required double latitude,
    required double longitude,
    required String name,
    String country = '',
    String? countryCode,
    String? admin1,
    String? admin2,
  }) => _getWeatherForPlace({
    'name': name.trim().isEmpty
        ? _localized('Posizione attuale', 'Current location')
        : name.trim(),
    'country': country,
    'country_code': countryCode,
    'admin1': admin1,
    'admin2': admin2,
    'latitude': latitude,
    'longitude': longitude,
  });

  Future<SavedLocation> localizeSavedLocation(SavedLocation location) async {
    if (location.sourceId == null &&
        _areValidCoordinates(location.latitude, location.longitude)) {
      // Le coordinate del dispositivo identificano il punto richiesto.
      // Cercarne il nome in GeoNames potrebbe sostituirlo con un centro città
      // diverso e cambiare anche l'identità del Preferito.
      return standardizeSavedLocationCountry(location);
    }
    var sourceId = location.sourceId;
    if (sourceId == null) {
      final legacyPlaces = await _searchPlaces(
        _getGeocodingQuery(location.label),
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
    SavedLocation? standardized;
    try {
      standardized = standardizeSavedLocationCountry(location);
    } on WeatherInvalidResponseException {
      // A network localization can still repair legacy/incomplete records.
    }
    final candidate = standardized ?? location;
    final localized =
        standardized != null &&
            candidate.languageCode == _languageCode &&
            candidate.latitude != null &&
            candidate.longitude != null &&
            candidate.countryCode != null &&
            candidate.timezoneId != null
        ? candidate
        : await localizeSavedLocation(location);
    return _getWeatherForPlace(_placeFromSavedLocation(localized));
  }

  Future<WeatherViewModel> getWeatherSummaryForSavedLocation(
    SavedLocation location,
  ) async {
    final localized = await _resolveSavedLocation(location);
    final requestedUnits = _unitSystem;
    final forecast = await _getForecastJson(
      Uri.parse(_forecastUrl).replace(
        queryParameters: {
          'latitude': '${localized.latitude}',
          'longitude': '${localized.longitude}',
          'current':
              'temperature_2m,apparent_temperature,relative_humidity_2m,'
              'precipitation_probability,precipitation,rain,showers,snowfall,'
              'cloud_cover,pressure_msl,visibility,wind_speed_10m,'
              'wind_gusts_10m,wind_direction_10m,weather_code,is_day',
          'forecast_days': '1',
          'timezone': localized.timezoneId ?? 'auto',
          ..._unitQueryParameters,
        },
      ),
    );
    _validateForecastTimezone(forecast, localized.timezoneId);
    _validateForecastUnits(forecast);
    _validateRequestedUnits(requestedUnits);
    return _toViewModel(_placeFromSavedLocation(localized), forecast);
  }

  Future<SavedLocation> _resolveSavedLocation(SavedLocation location) async {
    SavedLocation? standardized;
    try {
      standardized = standardizeSavedLocationCountry(location);
    } on WeatherInvalidResponseException {
      // A network localization can still repair legacy/incomplete records.
    }
    final candidate = standardized ?? location;
    return standardized != null &&
            candidate.languageCode == _languageCode &&
            candidate.latitude != null &&
            candidate.longitude != null &&
            candidate.countryCode != null &&
            candidate.timezoneId != null
        ? candidate
        : localizeSavedLocation(location);
  }

  /// Aggiorna soltanto i valori correnti. Le serie orarie e giornaliere,
  /// insieme agli eventi astronomici, restano quelle dell'ultimo refresh
  /// completo e non vengono riscaricate a ogni aggiornamento leggero.
  Future<WeatherViewModel> getCurrentWeatherForSavedLocation(
    SavedLocation location,
    WeatherViewModel previous,
  ) async {
    final requestedUnits = _unitSystem;
    _validateViewModelUnits(previous);
    SavedLocation? standardized;
    try {
      standardized = standardizeSavedLocationCountry(location);
    } on WeatherInvalidResponseException {
      // A network localization can still repair legacy/incomplete records.
    }
    final candidate = standardized ?? location;
    final localized =
        standardized != null &&
            candidate.languageCode == _languageCode &&
            candidate.latitude != null &&
            candidate.longitude != null &&
            candidate.countryCode != null &&
            candidate.timezoneId != null
        ? candidate
        : await localizeSavedLocation(location);
    final forecast = await _getForecastJson(
      Uri.parse(_forecastUrl).replace(
        queryParameters: {
          'latitude': '${localized.latitude}',
          'longitude': '${localized.longitude}',
          'current':
              'temperature_2m,apparent_temperature,relative_humidity_2m,'
              'precipitation_probability,precipitation,rain,showers,snowfall,'
              'cloud_cover,pressure_msl,visibility,wind_speed_10m,'
              'wind_gusts_10m,wind_direction_10m,weather_code,is_day',
          'forecast_days': '1',
          'timezone': localized.timezoneId ?? 'auto',
          ..._unitQueryParameters,
        },
      ),
    );
    _validateForecastTimezone(forecast, localized.timezoneId);
    _validateForecastUnits(forecast);
    _validateRequestedUnits(requestedUnits);
    return _mergeCurrentWeather(previous, forecast);
  }

  Future<WeatherViewModel> getWeather(String city) async {
    final requestedLocation = city.trim();
    final searchName = _getSearchName(requestedLocation);
    if (searchName.length < 2) {
      throw Exception(
        _localized('Nome città troppo breve.', 'City name too short.'),
      );
    }

    final languageCode = _languageCode;
    final searchQuery = _getGeocodingQuery(requestedLocation);
    final places = await _searchPlaces(
      searchQuery,
      languageCode: languageCode,
      count: 20,
    );
    final searchablePlaces = await _addSearchNames(
      places,
      searchQuery,
      languageCode: languageCode,
      count: 20,
    );
    final place = _findBestPlace(requestedLocation, searchablePlaces);
    if (place == null) {
      throw const WeatherNotFoundException();
    }

    return _getWeatherForPlace(place);
  }

  WeatherViewModel refreshLiveFields(WeatherViewModel weather) {
    final timezoneId = weather.savedLocation.timezoneId;
    final now = _getUtcNow();
    final offset = _cityOffset(
      now,
      weather.utcOffsetSeconds,
      weather.usesIanaTime ? timezoneId : null,
    );
    final localNow = now.add(Duration(seconds: offset));
    final sameDay = _isSameDate(weather.localNow, localNow);
    final localIso = _toLocalIso(localNow);
    final isDaylight = _resolveLiveDaylight(weather, localNow, localIso);
    final twilightAmount = _twilightAmount(
      localNow,
      weather.sunSet,
      weather.savedLocation.latitude,
    );
    final dawnAmount = _dawnAmount(localNow, weather.sunRise);
    final sunsetAmount = _sunsetAmount(
      localNow,
      weather.sunSet,
      weather.savedLocation.latitude,
    );

    return weather.copyWith(
      localNow: localNow,
      localDateTime: _formatCurrentDateTime(localNow),
      timezoneLabel: weather.usesIanaTime
          ? _formatTimezoneLabel(timezoneId, offset)
          : weather.timezoneLabel,
      iconUrl: _getWeatherIconUrl(weather.weatherCode, isDaylight),
      isDaylight: isDaylight,
      dawnAmount: dawnAmount,
      sunsetAmount: sunsetAmount,
      twilightAmount: twilightAmount,
      theme: _getWeatherTheme(
        weather.weatherCode,
        weather.cloudCover,
        isDaylight,
        localIso,
        weather.sunRise,
        weather.sunSet,
      ),
      todayHours: _isSameDate(weather.localNow, localNow)
          ? weather.todayHours
          : _hoursOnDate(weather.hourlyForecast, localNow),
      hourlyForecast: _futureHourlyForecast(weather.hourlyForecast, localNow),
      dailyForecast: _futureDailyForecast(weather.dailyForecast, localNow),
      todayMaximumTemperature: sameDay ? weather.todayMaximumTemperature : null,
      todayPrecipitationProbability: sameDay
          ? weather.todayPrecipitationProbability
          : null,
      yesterdayMeanTemperature: sameDay
          ? weather.yesterdayMeanTemperature
          : null,
      todayMeanTemperature: sameDay ? weather.todayMeanTemperature : null,
      tomorrowMeanTemperature: sameDay ? weather.tomorrowMeanTemperature : null,
    );
  }

  double celestialOrbTop(WeatherViewModel weather) =>
      _celestialOrbPosition(weather).top;

  bool celestialOrbVisible(WeatherViewModel weather) =>
      _celestialOrbPosition(weather).visible;

  ({double top, bool visible}) _celestialOrbPosition(WeatherViewModel weather) {
    // Lo sfondo deve seguire esattamente la stessa ora locale già calcolata e
    // mostrata nella schermata. Rileggere qui l'orologio del servizio potrebbe
    // disallineare per un frame posizione, timeline e testo dell'ora locale.
    final now = _localWallClock(weather.localNow);
    if (weather.isDaylight) {
      return _orbPosition(
        now: now,
        rise: weather.sunRise,
        peak: weather.solarNoon,
        set: weather.sunSet,
        fallbackTop: .18,
        visibleWhenEventsMissing: true,
      );
    }
    return _orbPosition(
      now: now,
      rise: weather.moonRise,
      peak: weather.moonHigh,
      set: weather.moonSet,
      fallbackTop: .07,
      visibleWhenEventsMissing: false,
    );
  }

  ({double top, bool visible}) _orbPosition({
    required DateTime now,
    required String? rise,
    required String? peak,
    required String? set,
    required double fallbackTop,
    required bool visibleWhenEventsMissing,
  }) {
    var riseAt = _eventWallClock(rise);
    var setAt = _eventWallClock(set);
    var peakAt = _eventWallClock(peak);
    if (riseAt == null || setAt == null) {
      return (top: fallbackTop, visible: visibleWhenEventsMissing);
    }

    if (!setAt.isAfter(riseAt)) {
      if (now.isBefore(riseAt) && !now.isAfter(setAt)) {
        riseAt = riseAt.subtract(const Duration(days: 1));
      } else {
        setAt = setAt.add(const Duration(days: 1));
      }
    }
    if (now.isBefore(riseAt) || now.isAfter(setAt)) {
      return (top: .88, visible: false);
    }

    var resolvedPeak = peakAt ?? riseAt.add(setAt.difference(riseAt) ~/ 2);
    while (resolvedPeak.isBefore(riseAt)) {
      resolvedPeak = resolvedPeak.add(const Duration(days: 1));
    }
    if (!resolvedPeak.isBefore(setAt)) {
      resolvedPeak = riseAt.add(setAt.difference(riseAt) ~/ 2);
    }

    final top = now.isBefore(resolvedPeak)
        ? _lerp(.88, .08, _easeOut(_dateProgress(now, riseAt, resolvedPeak)))
        : _lerp(.08, .88, _easeIn(_dateProgress(now, resolvedPeak, setAt)));
    return (top: top, visible: true);
  }

  double _dateProgress(DateTime value, DateTime start, DateTime end) {
    final total = end.difference(start).inMilliseconds;
    if (total <= 0) return 0;
    return (value.difference(start).inMilliseconds / total).clamp(0.0, 1.0);
  }

  Future<WeatherViewModel> _getWeatherForPlace(
    Map<String, dynamic> place,
  ) async {
    final requestedUnits = _unitSystem;
    final latitude = (place['latitude'] as num?)?.toDouble();
    final longitude = (place['longitude'] as num?)?.toDouble();
    if (!_areValidCoordinates(latitude, longitude)) {
      throw const WeatherInvalidResponseException();
    }
    final forecast = await _getForecastJson(
      Uri.parse(_forecastUrl).replace(
        queryParameters: {
          'latitude': '$latitude',
          'longitude': '$longitude',
          'current':
              'temperature_2m,apparent_temperature,relative_humidity_2m,'
              'precipitation_probability,precipitation,rain,showers,snowfall,'
              'cloud_cover,pressure_msl,visibility,wind_speed_10m,'
              'wind_gusts_10m,wind_direction_10m,weather_code,is_day',
          'hourly':
              'temperature_2m,apparent_temperature,relative_humidity_2m,'
              'precipitation_probability,precipitation,weather_code,'
              'cloud_cover,wind_speed_10m,wind_gusts_10m,is_day',
          'daily':
              'weather_code,temperature_2m_max,temperature_2m_min,'
              'temperature_2m_mean,'
              'apparent_temperature_max,apparent_temperature_min,'
              'precipitation_probability_max,precipitation_sum,rain_sum,'
              'showers_sum,snowfall_sum,wind_speed_10m_max,'
              'wind_gusts_10m_max,uv_index_max,sunrise,sunset,'
              'moonrise,moonset',
          // Oggi è coperto dal meteo attuale e dalle ore residue della giornata.
          // Dopo mezzanotte alcuni fusi (es. Kathmandu UTC+05:45) ricevono
          // ancora una serie che parte da ieri. Una data di margine conserva
          // i sette giorni futuri; la UI scarta sempre le date già trascorse.
          'forecast_days': '9',
          'past_days': '1',
          'timezone': _getPlaceTimezone(place) ?? 'auto',
          ..._unitQueryParameters,
        },
      ),
    );

    _validateForecastTimezone(forecast, _getPlaceTimezone(place));
    _validateForecastUnits(forecast);
    _validateRequestedUnits(requestedUnits);
    final returnedTimezone = forecast['timezone'];
    final resolvedPlace =
        _getPlaceTimezone(place) == null &&
            returnedTimezone is String &&
            returnedTimezone.trim().isNotEmpty
        ? {...place, 'timezone': returnedTimezone.trim()}
        : place;
    return _toViewModel(resolvedPlace, forecast);
  }

  bool _eventIsOnDate(String? value, DateTime date) {
    final event = value == null ? null : _parseCivilDateTime(value);
    return event != null && _isSameDate(event, date);
  }

  bool _resolveLiveDaylight(
    WeatherViewModel weather,
    DateTime localNow,
    String localIso,
  ) {
    if (_eventIsOnDate(weather.sunRise, localNow) &&
        _eventIsOnDate(weather.sunSet, localNow)) {
      return _isDaylight(localIso, weather.sunRise, weather.sunSet);
    }
    final previousSunset = _eventWallClock(weather.sunSet);
    if (previousSunset != null &&
        localNow.isAfter(previousSunset) &&
        localNow.difference(previousSunset) <= const Duration(hours: 18)) {
      return false;
    }
    // Con eventi assenti (giorno/notte polare) il dato API resta autorevole.
    return weather.isDaylight;
  }

  Map<String, String> get _unitQueryParameters => {
    'temperature_unit': _unitSystem.temperatureApiValue,
    'wind_speed_unit': _unitSystem.windSpeedApiValue,
    'precipitation_unit': _unitSystem.precipitationApiValue,
    'timeformat': 'unixtime',
  };

  Future<Map<String, dynamic>> _getForecastJson(Uri uri) async {
    final forecast = await _getJson(uri, synchronizeClock: true);
    final current = forecast['current'];
    final currentUnits = forecast['current_units'];
    final hourly = forecast['hourly'];
    final daily = forecast['daily'];
    // Polar days and nights are encoded as the day boundaries, not
    // actual solar events. Keep is_day as the source of light conditions.
    if (daily is Map<String, dynamic>) {
      final starts = daily['time'];
      final rises = daily['sunrise'];
      final sets = daily['sunset'];
      if (starts is List && rises is List && sets is List) {
        final count = min(starts.length, min(rises.length, sets.length));
        for (var i = 0; i < count; i++) {
          final start = starts[i];
          final rise = rises[i];
          final end = sets[i];
          if (start is int &&
              rise == start &&
              (end == start || end == start + Duration.secondsPerDay)) {
            rises[i] = null;
            sets[i] = null;
          }
        }
      }
    }
    bool hasUnixSeries(Object? section) {
      final times = section is Map<String, dynamic> ? section['time'] : null;
      return times is List && times.any((value) => value is int);
    }

    if (current is! Map<String, dynamic> ||
        !(current['time'] is int ||
            (currentUnits is Map<String, dynamic> &&
                currentUnits['time'] == 'unixtime') ||
            hasUnixSeries(hourly) ||
            hasUnixSeries(daily))) {
      // Accetta anche risposte ISO: i timestamp mantengono l'offset del provider.
      return forecast;
    }
    final offset = _getUtcOffsetSeconds(forecast);
    final timezone = forecast['timezone'];
    final zone = timezone is String ? timezone : null;
    String? civilTime(Object? value, {bool day = false}) {
      final instant = _unixInstant(value);
      if (instant == null) return null;
      // Gli aggregati giornalieri sono riferiti ai giorni con offset fisso
      // scelti dall'API. Gli istanti orari e astronomici seguono invece IANA.
      final date = _cityTime(instant, offset, day ? null : zone);
      return day ? _formatDate(date) : _toLocalIso(date);
    }

    return {
      ...forecast,
      '_usesIanaTime': true,
      'current': {...current, 'time': civilTime(current['time'])},
      if (hourly is Map<String, dynamic> && hourly['time'] is List)
        'hourly': {
          ...hourly,
          '_unixTime': hourly['time'],
          'time': (hourly['time'] as List).map(civilTime).toList(),
        },
      if (daily is Map<String, dynamic>)
        'daily': {
          ...daily,
          if (daily['time'] is List)
            'time': (daily['time'] as List)
                .map((value) => civilTime(value, day: true))
                .toList(),
          for (final event in ['sunrise', 'sunset', 'moonrise', 'moonset'])
            if (daily[event] is List)
              event: (daily[event] as List).map(civilTime).toList(),
        },
    };
  }

  DateTime? _unixInstant(Object? value) {
    if (value is! int || value.abs() > 8640000000000) return null;
    return DateTime.fromMillisecondsSinceEpoch(value * 1000, isUtc: true);
  }

  DateTime? _hourlyInstant(Map<String, dynamic> hourly, int index) {
    final times = hourly['_unixTime'];
    return times is List && index < times.length
        ? _unixInstant(times[index])
        : null;
  }

  bool canLoadAirQuality(SavedLocation location) =>
      _airQualityUrl != null &&
      _areValidCoordinates(location.latitude, location.longitude);

  Future<AirQualityResult> getAirQualityForSavedLocation(
    SavedLocation location,
  ) async {
    final airQualityUrl = _airQualityUrl;
    if (airQualityUrl == null || !canLoadAirQuality(location)) {
      return const AirQualityResult(AirQualityStatus.unavailable);
    }
    try {
      final json = await _getJson(
        Uri.parse(airQualityUrl).replace(
          queryParameters: {
            'latitude': '${location.latitude}',
            'longitude': '${location.longitude}',
            'current':
                'european_aqi,us_aqi,pm2_5,pm10,uv_index,'
                'alder_pollen,birch_pollen,grass_pollen,mugwort_pollen,'
                'olive_pollen,ragweed_pollen',
            'timezone': 'auto',
          },
        ),
        timeout: const Duration(seconds: 4),
      );
      final current = json['current'];
      if (current is! Map<String, dynamic>) {
        return const AirQualityResult(AirQualityStatus.unavailable);
      }
      final summary = AirQualitySummary(
        europeanAqi: _optionalRoundedValue(current, 'european_aqi', minimum: 0),
        usAqi: _optionalRoundedValue(current, 'us_aqi', minimum: 0),
        pm25: _optionalDoubleValue(current, 'pm2_5', minimum: 0),
        pm10: _optionalDoubleValue(current, 'pm10', minimum: 0),
        uvIndex: _optionalDoubleValue(current, 'uv_index', minimum: 0),
        alderPollen: _optionalDoubleValue(current, 'alder_pollen', minimum: 0),
        birchPollen: _optionalDoubleValue(current, 'birch_pollen', minimum: 0),
        grassPollen: _optionalDoubleValue(current, 'grass_pollen', minimum: 0),
        mugwortPollen: _optionalDoubleValue(
          current,
          'mugwort_pollen',
          minimum: 0,
        ),
        olivePollen: _optionalDoubleValue(current, 'olive_pollen', minimum: 0),
        ragweedPollen: _optionalDoubleValue(
          current,
          'ragweed_pollen',
          minimum: 0,
        ),
        updatedAtLabel: current['time'] is String
            ? _formatApiDateTime(current['time'] as String)
            : '',
      );
      return summary.hasData
          ? AirQualityResult(AirQualityStatus.available, summary)
          : const AirQualityResult(AirQualityStatus.unavailable);
    } on WeatherTimeoutException {
      return const AirQualityResult(AirQualityStatus.timedOut);
    } on WeatherConnectionException {
      return const AirQualityResult(AirQualityStatus.failed);
    } on WeatherServiceException {
      return const AirQualityResult(AirQualityStatus.failed);
    }
  }

  Future<Map<String, dynamic>> _getJson(
    Uri uri, {
    bool synchronizeClock = false,
    Duration timeout = const Duration(seconds: 12),
  }) async {
    HttpClientResponse? response;
    StreamSubscription<String>? bodySubscription;
    final deadline = _retryDeadlines[uri.origin];
    if (deadline != null) {
      final remaining = deadline.$1.difference(_getUtcNow());
      if (remaining > Duration.zero) {
        throw WeatherHttpException(deadline.$2, retryAfter: remaining);
      }
      _retryDeadlines.remove(uri.origin);
    }
    final elapsed = Stopwatch()..start();
    var expired = false;
    try {
      final request = await _client
          .getUrl(uri)
          .then((request) {
            if (expired) request.abort();
            return request;
          })
          .timeout(
            timeout,
            onTimeout: () {
              expired = true;
              throw TimeoutException('HTTP connection timeout');
            },
          );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      response = await request.close().timeout(
        timeout - elapsed.elapsed,
        onTimeout: () {
          request.abort();
          throw TimeoutException('HTTP response timeout');
        },
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final error = WeatherHttpException(
          response.statusCode,
          retryAfter: _retryAfter(response.headers),
        );
        final retryAfter = error.retryAfter;
        if (error.isTemporary &&
            retryAfter != null &&
            retryAfter > Duration.zero) {
          _retryDeadlines[uri.origin] = (
            _getUtcNow().add(retryAfter),
            error.statusCode,
          );
        }
        throw error;
      }
      if (synchronizeClock && _synchronizeClockWithForecast) {
        _synchronizeNetworkClock(response.headers);
      }
      final buffer = StringBuffer();
      final bodyCompleted = Completer<String>();
      bodySubscription = response
          .transform(utf8.decoder)
          .listen(
            buffer.write,
            onError: bodyCompleted.completeError,
            onDone: () => bodyCompleted.complete(buffer.toString()),
            cancelOnError: true,
          );
      final body = await bodyCompleted.future.timeout(
        timeout - elapsed.elapsed,
      );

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
    } finally {
      // Libera anche risposte HTTP rifiutate, intestazioni non valide e body
      // bloccati: lasciare lo stream aperto occupa connessioni a ogni retry.
      // La chiusura non deve trattenere l'errore originale in attesa della rete.
      if (bodySubscription != null) {
        bodySubscription.cancel().ignore();
      } else if (response != null) {
        response.listen(null).cancel().ignore();
      }
    }
  }

  void _synchronizeNetworkClock(HttpHeaders headers) {
    final rawDate = headers.value(HttpHeaders.dateHeader);
    if (rawDate == null || rawDate.trim().isEmpty) {
      throw const WeatherInvalidResponseException();
    }

    try {
      var serverUtc = HttpDate.parse(rawDate).toUtc();
      final rawAge = headers.value('age');
      final ageSeconds = rawAge == null ? null : int.tryParse(rawAge.trim());
      if (ageSeconds != null && ageSeconds > 0) {
        serverUtc = serverUtc.add(Duration(seconds: ageSeconds));
      }
      _networkUtcAnchor = serverUtc;
      final clock = _networkClock ??= Stopwatch();
      clock
        ..reset()
        ..start();
    } on HttpException {
      // Without a trustworthy UTC reference the local time could be false.
      throw const WeatherInvalidResponseException();
    }
  }

  Duration? _retryAfter(HttpHeaders headers) {
    final value = headers[HttpHeaders.retryAfterHeader]?.firstOrNull?.trim();
    if (value == null || value.isEmpty) return null;
    final seconds = int.tryParse(value);
    if (seconds != null) {
      return seconds >= 0 ? Duration(seconds: seconds) : null;
    }
    try {
      final delay = HttpDate.parse(value).difference(_getUtcNow());
      return delay.isNegative ? null : delay;
    } on HttpException {
      return null;
    }
  }

  List<CitySuggestion> _toCitySuggestions(
    List<Map<String, dynamic>> places, {
    required String searchQuery,
  }) {
    final searchName = _getSearchName(searchQuery);
    final acceptedPrefixes = _getAcceptedNamePrefixes(searchName);
    final relevantPlaces =
        places.where(_isEligibleCityPlace).where((place) {
          return _searchableNames(
            place,
          ).any((name) => acceptedPrefixes.any(name.startsWith));
        }).toList()..sort(
          (first, second) =>
              _compareAutocompletePlaces(first, second, searchName),
        );
    final seenSourceIds = <int>{};
    final seenCoordinates = <String>{};
    final uniquePlaces = <Map<String, dynamic>>[];

    for (final place in relevantPlaces) {
      final name = (place['name'] as String? ?? '').trim();
      final country = _getCountryName(place);
      final latitude = (place['latitude'] as num?)?.toDouble();
      final longitude = (place['longitude'] as num?)?.toDouble();
      if (name.isEmpty || !_areValidCoordinates(latitude, longitude)) {
        continue;
      }

      final sourceId = (place['id'] as num?)?.round();
      if (sourceId != null && !seenSourceIds.add(sourceId)) continue;
      final coordinateKey =
          '${_normalizeText(name)}-'
          '${_normalizeText(country)}-'
          '${latitude!.toStringAsFixed(5)}-'
          '${longitude!.toStringAsFixed(5)}';
      if (!seenCoordinates.add(coordinateKey)) continue;
      uniquePlaces.add(place);
    }

    final baseLabelCounts = <String, int>{};
    for (final place in uniquePlaces) {
      final country = _getCountryName(place);
      final key = _normalizeText(_getPlaceLabel(place, country));
      baseLabelCounts.update(key, (count) => count + 1, ifAbsent: () => 1);
    }

    final seenLabels = <String>{};
    final suggestions = <CitySuggestion>[];

    for (final place in uniquePlaces) {
      final country = _getCountryName(place);
      final admin1 = (place['admin1'] as String?)?.trim();
      final admin2 = (place['admin2'] as String?)?.trim();
      final countryCode = (place['country_code'] as String?)
          ?.trim()
          .toUpperCase();
      final name = place['name'] as String? ?? '';
      final latitude = (place['latitude'] as num?)?.toDouble();
      final longitude = (place['longitude'] as num?)?.toDouble();
      if (name.isEmpty || !_areValidCoordinates(latitude, longitude)) continue;
      final resolvedLatitude = latitude!;
      final resolvedLongitude = longitude!;

      final sourceId = (place['id'] as num?)?.round();
      final key = sourceId == null
          ? '${_normalizeText(name)}-${_normalizeText(country)}-'
                '${resolvedLatitude.toStringAsFixed(5)}-'
                '${resolvedLongitude.toStringAsFixed(5)}'
          : 'geonames-$sourceId';
      final baseLabel = _getPlaceLabel(place, country);
      final label = _getSuggestionLabel(
        place,
        country,
        includeAdmin2: (baseLabelCounts[_normalizeText(baseLabel)] ?? 0) > 1,
      );
      if (!seenLabels.add(_normalizeText(label))) continue;

      suggestions.add(
        CitySuggestion(
          id: '$key-$resolvedLatitude-$resolvedLongitude',
          sourceId: sourceId,
          name: name,
          country: country,
          admin1: admin1,
          admin2: admin2,
          countryCode: countryCode,
          timezoneId: _getPlaceTimezone(place),
          latitude: resolvedLatitude,
          longitude: resolvedLongitude,
          label: label,
        ),
      );
      if (suggestions.length == _maxAutocompleteSuggestions) break;
    }

    return suggestions;
  }

  int _compareAutocompletePlaces(
    Map<String, dynamic> first,
    Map<String, dynamic> second,
    String searchName,
  ) {
    final relevanceComparison = _autocompleteRelevance(
      second,
      searchName,
    ).compareTo(_autocompleteRelevance(first, searchName));
    if (relevanceComparison != 0) return relevanceComparison;

    final firstName = _normalizeText(first['name'] as String? ?? '');
    final secondName = _normalizeText(second['name'] as String? ?? '');
    final nameComparison = firstName.compareTo(secondName);
    if (nameComparison != 0) return nameComparison;

    final firstId = (first['id'] as num?)?.round() ?? 0;
    final secondId = (second['id'] as num?)?.round() ?? 0;
    return firstId.compareTo(secondId);
  }

  double _autocompleteRelevance(Map<String, dynamic> place, String searchName) {
    final population = (place['population'] as num?)?.toDouble() ?? 0;
    final populationScore = population > 0 ? log(population + 1) / ln10 : 0;
    final featureCode = (place['feature_code'] as String? ?? '')
        .trim()
        .toUpperCase();
    final featureScore = switch (featureCode) {
      'PPLC' => 1.0,
      'PPLA' || 'PPLG' => 0.45,
      'PPLA2' => 0.25,
      'PPLA3' => 0.10,
      'PPLA4' => 0.05,
      _ => 0.0,
    };
    final normalizedName = _normalizeText(place['name'] as String? ?? '');
    final exactMatchScore =
        _normalizeText(searchName).length >= 4 &&
            _getAcceptedNames(searchName).contains(normalizedName)
        ? 0.15
        : 0.0;
    return populationScore + featureScore + exactMatchScore;
  }

  Future<List<Map<String, dynamic>>> _searchPlaces(
    String name, {
    required String languageCode,
    required int count,
    String? countryCode,
  }) async {
    final json = await _getJson(
      Uri.parse(_geocodingUrl).replace(
        queryParameters: {
          'name': name,
          'count': '$count',
          'language': languageCode,
          'format': 'json',
          if (countryCode != null) 'countryCode': countryCode,
        },
      ),
    );
    final results = json['results'];
    if (results == null) return const [];
    if (results is! List<dynamic>)
      throw const WeatherInvalidResponseException();
    return results
        .whereType<Map<String, dynamic>>()
        .where(_isEligibleCityPlace)
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> _addSearchNames(
    List<Map<String, dynamic>> places,
    String query, {
    required String languageCode,
    required int count,
  }) async {
    final prefixes = _getAcceptedNamePrefixes(_getSearchName(query));
    // Il nome visualizzato può essere tradotto (Dhaka -> Dacca). Verifichiamo
    // anche l'altra lingua: il provider può omettere del tutto una città
    // cercata col nome tradotto. I nomi vengono uniti solo per identità,
    // mantenendo i filtri di pertinenza e la lingua di visualizzazione.
    try {
      final alternatives = await _searchPlaces(
        query,
        languageCode: languageCode == 'it' ? 'en' : 'it',
        count: count,
      );
      final byId = {
        for (final place in alternatives)
          if (_isEligibleCityPlace(place) && place['id'] is num)
            (place['id'] as num).toInt(): place,
      };
      final translatedPlaces = places.map((place) {
        final sourceId = place['id'];
        final alternative = sourceId is num ? byId[sourceId.toInt()] : null;
        if (alternative != null && _samePlaceIdentity(place, alternative)) {
          return {...place, '_searchName': alternative['name']};
        }
        return place;
      }).toList();
      final sourceIds = places.map((place) => place['id']).toSet();
      final missingPlaces =
          alternatives.where((place) {
            return _isEligibleCityPlace(place) &&
                place['id'] is num &&
                !sourceIds.contains(place['id']) &&
                prefixes.any(
                  _normalizeText(place['name'] as String? ?? '').startsWith,
                );
          }).toList()..sort(
            (first, second) => _compareAutocompletePlaces(
              first,
              second,
              _getSearchName(query),
            ),
          );
      final localizedPlaces = await Future.wait(
        missingPlaces.take(_maxAutocompleteSuggestions).map((place) async {
          try {
            final localized = await _getJson(
              Uri.parse(_geocodingGetUrl).replace(
                queryParameters: {
                  'id': '${place['id']}',
                  'language': languageCode,
                  'format': 'json',
                },
              ),
            );
            if (_isEligibleCityPlace(localized) &&
                _samePlaceIdentity(place, localized)) {
              return {...localized, '_searchName': place['name']};
            }
          } on WeatherConnectionException {
            // Conserva i risultati disponibili se la traduzione fallisce.
          } on WeatherServiceException {
            // Non sostituisce un'etichetta con una traduzione non verificata.
          }
          return null;
        }),
      );
      translatedPlaces.addAll(localizedPlaces.nonNulls);
      return translatedPlaces..sort(
        (first, second) =>
            _compareAutocompletePlaces(first, second, _getSearchName(query)),
      );
    } on WeatherConnectionException {
      return places;
    } on WeatherServiceException {
      return places;
    }
  }

  bool _samePlaceIdentity(
    Map<String, dynamic> first,
    Map<String, dynamic> second,
  ) =>
      first['id'] == second['id'] &&
      first['country_code'] == second['country_code'] &&
      first['latitude'] == second['latitude'] &&
      first['longitude'] == second['longitude'];

  Iterable<String> _searchableNames(Map<String, dynamic> place) sync* {
    yield _normalizeText(place['name'] as String? ?? '');
    final searchName = place['_searchName'];
    if (searchName is String) yield _normalizeText(searchName);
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
      timezoneId: _getPlaceTimezone(place),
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
    'timezone': location.timezoneId,
    'latitude': location.latitude,
    'longitude': location.longitude,
  };

  Map<String, dynamic>? _findLegacyPlace(
    SavedLocation location,
    List<Map<String, dynamic>> places,
  ) {
    final normalizedLabel = _normalizeText(location.label);
    final eligiblePlaces = places.where(_isEligibleCityPlace);
    for (final place in eligiblePlaces) {
      final label = _getPlaceLabel(
        place,
        _getCountryName(place, languageCode: 'it'),
      );
      if (_normalizeText(label) == normalizedLabel) return place;
    }

    final legacyParts = location.label
        .split(',')
        .map(_normalizeText)
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    if (legacyParts.length < 2) return null;
    for (final place in eligiblePlaces) {
      final placeParts =
          _getPlaceLabel(place, _getCountryName(place, languageCode: 'it'))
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

  WeatherViewModel _toViewModel(
    Map<String, dynamic> place,
    Map<String, dynamic> forecast,
  ) {
    final currentValue = forecast['current'];
    if (currentValue is! Map<String, dynamic>) {
      throw const WeatherInvalidResponseException();
    }
    final current = currentValue;
    final temperature = _requiredNum(current, 'temperature_2m');
    final windSpeed = _requiredNum(current, 'wind_speed_10m', minimum: 0);
    final humidity = _requiredPercentage(current, 'relative_humidity_2m');
    final cloudCover = _requiredPercentage(current, 'cloud_cover');
    final weatherCode = _validatedWeatherCode(
      _requiredNum(current, 'weather_code'),
    );
    final isDayValue = _requiredDayFlag(current);
    final updatedAt = current['time'] is String
        ? current['time'] as String
        : '';
    final clock = _forecastClock(forecast);
    final localNow = clock.local;
    final resolvedAstronomy = _astronomyFromForecast(forecast, localNow);
    final localIso = _toLocalIso(localNow);
    // `is_day` è il dato attuale fornito dal modello. Alba e tramonto servono
    // per l'animazione, ma non devono sostituirlo (es. giorni/notte polari).
    final isDaylight = isDayValue == 1;
    final referenceDate = _formatDate(localNow);
    final twilightAmount = _twilightAmount(
      localNow,
      resolvedAstronomy['sunSet'],
      (place['latitude'] as num?)?.toDouble(),
    );
    final dawnAmount = _dawnAmount(localNow, resolvedAstronomy['sunRise']);
    final sunsetAmount = _sunsetAmount(
      localNow,
      resolvedAstronomy['sunSet'],
      (place['latitude'] as num?)?.toDouble(),
    );

    final allHours = _toHourlyForecast(forecast, localNow);
    final hourlyForecast = _futureHourlyForecast(allHours, localNow);
    final todayComparison = _todayDailyComparison(forecast, localNow);
    final dailyMeans = _dailyMeanTemperatures(forecast, localNow);
    return WeatherViewModel(
      city: place['name'] as String? ?? _localized('Località', 'Location'),
      country: _getCountryName(place),
      locationLabel: _getPlaceLabel(place, _getCountryName(place)),
      savedLocation: _savedLocationFromPlace(place),
      temperature: temperature.round(),
      windSpeed: windSpeed.round(),
      humidity: humidity,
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
      utcOffsetSeconds: clock.offset,
      usesIanaTime: forecast['_usesIanaTime'] == true,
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
      localNow: localNow,
      localDateTime: _formatCurrentDateTime(localNow),
      updatedAtLabel: _formatApiDateTime(updatedAt),
      updatedAt: _parseCivilDateTime(updatedAt),
      timezoneLabel: _formatTimezoneLabel(
        _getPlaceTimezone(place),
        clock.offset,
      ),
      solarNoon: resolvedAstronomy['solarNoon'],
      moonHigh: resolvedAstronomy['moonHigh'],
      dawnAmount: dawnAmount,
      sunsetAmount: sunsetAmount,
      twilightAmount: twilightAmount,
      apparentTemperature: _optionalRoundedValue(
        current,
        'apparent_temperature',
      ),
      precipitationProbability: _optionalPercentageValue(
        current,
        'precipitation_probability',
      ),
      precipitationAmount: _optionalDoubleValue(
        current,
        'precipitation',
        minimum: 0,
      ),
      rainAmount: _optionalDoubleValue(current, 'rain', minimum: 0),
      showersAmount: _optionalDoubleValue(current, 'showers', minimum: 0),
      snowfallAmount: _optionalDoubleValue(current, 'snowfall', minimum: 0),
      pressure: _optionalRoundedValue(current, 'pressure_msl', minimum: 0),
      visibility: _visibilityInMeters(forecast, current),
      windGust: _optionalRoundedValue(current, 'wind_gusts_10m', minimum: 0),
      windDirection: _optionalRoundedValue(
        current,
        'wind_direction_10m',
        minimum: 0,
        maximum: 360,
      ),
      visibilityUnit: 'm',
      temperatureUnit: _unitSystem == WeatherUnitSystem.metric ? '°C' : '°F',
      windSpeedUnit: _unitSystem == WeatherUnitSystem.metric ? 'km/h' : 'mph',
      precipitationUnit: _unitSystem == WeatherUnitSystem.metric ? 'mm' : 'in',
      snowfallUnit: _unitSystem == WeatherUnitSystem.metric ? 'cm' : 'in',
      todayHours: _hoursOnDate(allHours, localNow),
      hourlyForecast: hourlyForecast,
      dailyForecast: _toDailyForecast(forecast, localNow, hourlyForecast),
      todayMaximumTemperature: todayComparison?.maximum,
      todayPrecipitationProbability: todayComparison?.probability,
      yesterdayMeanTemperature: dailyMeans.yesterday,
      todayMeanTemperature: dailyMeans.today,
      tomorrowMeanTemperature: dailyMeans.tomorrow,
    );
  }

  WeatherViewModel _mergeCurrentWeather(
    WeatherViewModel previous,
    Map<String, dynamic> forecast,
  ) {
    final currentValue = forecast['current'];
    if (currentValue is! Map<String, dynamic>) {
      throw const WeatherInvalidResponseException();
    }
    final temperature = _requiredNum(currentValue, 'temperature_2m').round();
    final windSpeed = _requiredNum(
      currentValue,
      'wind_speed_10m',
      minimum: 0,
    ).round();
    final humidity = _requiredPercentage(currentValue, 'relative_humidity_2m');
    final cloudCover = _requiredPercentage(currentValue, 'cloud_cover');
    final weatherCode = _validatedWeatherCode(
      _requiredNum(currentValue, 'weather_code'),
    );
    final isDayValue = _requiredDayFlag(currentValue);
    final clock = _forecastClock(forecast);
    final localNow = clock.local;
    final localIso = _toLocalIso(localNow);
    final isDaylight = isDayValue == 1;
    final updatedAt = currentValue['time'] is String
        ? currentValue['time'] as String
        : '';
    final twilightAmount = _twilightAmount(
      localNow,
      previous.sunSet,
      previous.savedLocation.latitude,
    );
    final dawnAmount = _dawnAmount(localNow, previous.sunRise);
    final sunsetAmount = _sunsetAmount(
      localNow,
      previous.sunSet,
      previous.savedLocation.latitude,
    );

    return previous.copyWith(
      temperature: temperature,
      windSpeed: windSpeed,
      humidity: humidity,
      cloudCover: cloudCover,
      description: _getWeatherDescription(weatherCode),
      iconUrl: _getWeatherIconUrl(weatherCode, isDaylight),
      theme: _getWeatherTheme(
        weatherCode,
        cloudCover,
        isDaylight,
        localIso,
        previous.sunRise,
        previous.sunSet,
      ),
      weatherCode: weatherCode,
      utcOffsetSeconds: clock.offset,
      usesIanaTime: forecast['_usesIanaTime'] == true,
      isDaylight: isDaylight,
      dawnAmount: dawnAmount,
      sunsetAmount: sunsetAmount,
      twilightAmount: twilightAmount,
      apparentTemperature: _optionalRoundedValue(
        currentValue,
        'apparent_temperature',
      ),
      precipitationProbability: _optionalPercentageValue(
        currentValue,
        'precipitation_probability',
      ),
      precipitationAmount: _optionalDoubleValue(
        currentValue,
        'precipitation',
        minimum: 0,
      ),
      rainAmount: _optionalDoubleValue(currentValue, 'rain', minimum: 0),
      showersAmount: _optionalDoubleValue(currentValue, 'showers', minimum: 0),
      snowfallAmount: _optionalDoubleValue(
        currentValue,
        'snowfall',
        minimum: 0,
      ),
      pressure: _optionalRoundedValue(currentValue, 'pressure_msl', minimum: 0),
      visibility: _visibilityInMeters(forecast, currentValue),
      windGust: _optionalRoundedValue(
        currentValue,
        'wind_gusts_10m',
        minimum: 0,
      ),
      windDirection: _optionalRoundedValue(
        currentValue,
        'wind_direction_10m',
        minimum: 0,
        maximum: 360,
      ),
      localNow: localNow,
      localDateTime: _formatCurrentDateTime(localNow),
      updatedAtLabel: _formatApiDateTime(updatedAt),
      updatedAt: _parseCivilDateTime(updatedAt),
      timezoneLabel: _formatTimezoneLabel(
        previous.savedLocation.timezoneId,
        clock.offset,
      ),
      todayHours: _isSameDate(previous.localNow, localNow)
          ? previous.todayHours
          : _hoursOnDate(previous.hourlyForecast, localNow),
      hourlyForecast: _futureHourlyForecast(previous.hourlyForecast, localNow),
      dailyForecast: _futureDailyForecast(previous.dailyForecast, localNow),
      todayMaximumTemperature: _isSameDate(previous.localNow, localNow)
          ? previous.todayMaximumTemperature
          : null,
      todayPrecipitationProbability: _isSameDate(previous.localNow, localNow)
          ? previous.todayPrecipitationProbability
          : null,
      yesterdayMeanTemperature: _isSameDate(previous.localNow, localNow)
          ? previous.yesterdayMeanTemperature
          : null,
      todayMeanTemperature: _isSameDate(previous.localNow, localNow)
          ? previous.todayMeanTemperature
          : null,
      tomorrowMeanTemperature: _isSameDate(previous.localNow, localNow)
          ? previous.tomorrowMeanTemperature
          : null,
    );
  }

  num _requiredNum(Map<String, dynamic> source, String key, {num? minimum}) {
    final value = source[key];
    if (value is! num ||
        !value.isFinite ||
        (minimum != null && value < minimum)) {
      throw const WeatherInvalidResponseException();
    }
    return value;
  }

  int _requiredPercentage(Map<String, dynamic> source, String key) =>
      _validatedPercentage(_requiredNum(source, key));

  double? _optionalDoubleValue(
    Map<String, dynamic> source,
    String key, {
    double? minimum,
    double? maximum,
  }) {
    final value = source[key];
    if (value is! num || !value.isFinite) return null;
    final result = value.toDouble();
    if ((minimum != null && result < minimum) ||
        (maximum != null && result > maximum)) {
      return null;
    }
    return result;
  }

  int? _optionalRoundedValue(
    Map<String, dynamic> source,
    String key, {
    double? minimum,
    double? maximum,
  }) => _optionalDoubleValue(
    source,
    key,
    minimum: minimum,
    maximum: maximum,
  )?.round();

  int? _optionalPercentageValue(Map<String, dynamic> source, String key) =>
      _optionalRoundedValue(source, key, minimum: 0, maximum: 100);

  int _validatedPercentage(num value) {
    if (!value.isFinite || value < 0 || value > 100) {
      throw const WeatherInvalidResponseException();
    }
    return value.round();
  }

  int _validatedWeatherCode(num value) {
    return _weatherCodeOrNull(value) ??
        (throw const WeatherInvalidResponseException());
  }

  int? _weatherCodeOrNull(num value) {
    if (!value.isFinite) return null;
    final code = value.round();
    return value == code && _weatherCategory(code) != 8 ? code : null;
  }

  int _requiredDayFlag(Map<String, dynamic> source) {
    final value = _requiredNum(source, 'is_day');
    if (value != 0 && value != 1) {
      throw const WeatherInvalidResponseException();
    }
    return value.round();
  }

  int _getUtcOffsetSeconds(Map<String, dynamic> forecast) {
    final value = forecast['utc_offset_seconds'];
    if (value is! num || !value.isFinite) {
      throw const WeatherInvalidResponseException();
    }
    final seconds = value.round();
    if (value != seconds || seconds < -12 * 3600 || seconds > 14 * 3600) {
      throw const WeatherInvalidResponseException();
    }
    return seconds;
  }

  void _validateForecastTimezone(
    Map<String, dynamic> forecast,
    String? expectedTimezone,
  ) {
    final rawTimezone = forecast['timezone'];
    if (rawTimezone != null && rawTimezone is! String) {
      throw const WeatherInvalidResponseException();
    }
    final returnedTimezone = (rawTimezone as String?)?.trim();
    if (expectedTimezone != null &&
        returnedTimezone != null &&
        returnedTimezone.isNotEmpty &&
        returnedTimezone != expectedTimezone) {
      throw const WeatherInvalidResponseException();
    }
  }

  void _validateRequestedUnits(WeatherUnitSystem requestedUnits) {
    if (_unitSystem != requestedUnits) {
      throw const WeatherInvalidResponseException();
    }
  }

  void _validateForecastUnits(Map<String, dynamic> forecast) {
    final expectedTemperature = _unitSystem == WeatherUnitSystem.metric
        ? {'°C'}
        : {'°F'};
    final expectedWind = _unitSystem == WeatherUnitSystem.metric
        ? {'km/h'}
        : {'mph', 'mp/h'};
    final expectedPrecipitation = _unitSystem == WeatherUnitSystem.metric
        ? {'mm'}
        : {'inch'};
    final expectedSnowfall = _unitSystem == WeatherUnitSystem.metric
        ? {'cm'}
        : {'inch'};
    // Le serie hanno metadati indipendenti: unità correnti corrette non
    // garantiscono che anche le previsioni possano usare le stesse etichette.
    for (final section in ['current', 'hourly', 'daily']) {
      final units = forecast['${section}_units'];
      if (units == null) continue;
      if (units is! Map<String, dynamic>) {
        if (section == 'current') throw const WeatherInvalidResponseException();
        forecast.remove(section);
        continue;
      }
      final fields = forecast[section];
      void validate(String key, Set<String> expected) {
        final unit = units[key];
        if (unit == null || expected.contains(unit)) return;
        if (section == 'current' &&
            const {
              'temperature_2m',
              'wind_speed_10m',
              'relative_humidity_2m',
              'cloud_cover',
            }.contains(key)) {
          throw const WeatherInvalidResponseException();
        }
        if (fields is Map<String, dynamic>) fields.remove(key);
      }

      for (final field in ['temperature_2m', 'apparent_temperature']) {
        for (final suffix in ['', '_min', '_max', '_mean']) {
          validate('$field$suffix', expectedTemperature);
        }
      }
      for (final field in ['wind_speed_10m', 'wind_gusts_10m']) {
        validate(field, expectedWind);
        validate('${field}_max', expectedWind);
      }
      for (final field in ['precipitation', 'rain', 'showers']) {
        validate(field, expectedPrecipitation);
        validate('${field}_sum', expectedPrecipitation);
      }
      validate('snowfall', expectedSnowfall);
      validate('snowfall_sum', expectedSnowfall);
      validate('pressure_msl', {'hPa'});
      validate('wind_direction_10m', {'°'});
      for (final field in [
        'relative_humidity_2m',
        'cloud_cover',
        'precipitation_probability',
        'precipitation_probability_max',
      ]) {
        validate(field, {'%'});
      }
    }
  }

  int? _visibilityInMeters(
    Map<String, dynamic> forecast,
    Map<String, dynamic> current,
  ) {
    final value = current['visibility'];
    if (value is! num || !value.isFinite || value < 0) return null;
    final units = forecast['current_units'];
    final unit = units is Map<String, dynamic> ? units['visibility'] : null;
    return switch (unit) {
      'm' => value.round(),
      'ft' => (value * 0.3048).round(),
      _ => null,
    };
  }

  void _validateViewModelUnits(WeatherViewModel weather) {
    final metric = _unitSystem == WeatherUnitSystem.metric;
    final unitsMatch =
        weather.temperatureUnit == (metric ? '°C' : '°F') &&
        weather.windSpeedUnit == (metric ? 'km/h' : 'mph') &&
        weather.precipitationUnit == (metric ? 'mm' : 'in') &&
        weather.snowfallUnit == (metric ? 'cm' : 'in') &&
        weather.visibilityUnit == 'm';
    if (!unitsMatch) throw const WeatherInvalidResponseException();
  }

  Map<String, String?> _astronomyFromForecast(
    Map<String, dynamic> forecast,
    DateTime localNow,
  ) {
    final daily = forecast['daily'];
    if (daily is! Map<String, dynamic>) return const {};
    final dates = _optionalStringList(daily['time']);
    final sunrises = _optionalStringList(daily['sunrise']);
    final sunsets = _optionalStringList(daily['sunset']);
    final moonrises = _optionalStringList(daily['moonrise']);
    final moonsets = _optionalStringList(daily['moonset']);
    final today = _formatDate(localNow);
    final index = dates.indexOf(today);
    if (index < 0) return const {};

    // Alba e tramonto devono appartenere alla data corrente. Usare l'evento
    // del giorno dopo falserebbe giorno/notte nelle aree polari.
    final sunRise = _eventAt(sunrises, index);
    final sunSet = _eventAt(sunsets, index);
    final moonRise = _todayOrTomorrowEvent(moonrises, index);
    final moonSet = _todayOrTomorrowEvent(moonsets, index);
    return {
      'sunRise': sunRise,
      'sunSet': sunSet,
      'solarNoon': _midpointEvent(sunRise, sunSet),
      'moonRise': moonRise,
      'moonSet': moonSet,
      'moonHigh': _midpointEvent(moonRise, moonSet),
    };
  }

  String? _eventAt(List<String?> events, int index) =>
      index >= 0 && index < events.length ? events[index] : null;

  String? _todayOrTomorrowEvent(List<String?> events, int todayIndex) {
    for (var index = todayIndex; index <= todayIndex + 1; index++) {
      if (index < events.length && events[index] != null) return events[index];
    }
    return null;
  }

  String? _midpointEvent(String? rise, String? set) {
    final riseAt = _eventWallClock(rise);
    final initialSetAt = _eventWallClock(set);
    if (riseAt == null || initialSetAt == null) return null;
    var resolvedSetAt = initialSetAt;
    while (!resolvedSetAt.isAfter(riseAt)) {
      resolvedSetAt = resolvedSetAt.add(const Duration(days: 1));
    }
    return _toLocalIso(riseAt.add(resolvedSetAt.difference(riseAt) ~/ 2));
  }

  List<HourlyForecast> _toHourlyForecast(
    Map<String, dynamic> forecast,
    DateTime currentTime,
  ) {
    final hourlyValue = forecast['hourly'];
    if (hourlyValue is! Map<String, dynamic>) return const [];
    final hourly = hourlyValue;
    final times = _optionalStringList(hourly['time']);
    final temperatures = _optionalNumList(hourly['temperature_2m']);
    final precipitation = _optionalNumList(
      hourly['precipitation_probability'],
      minimum: 0,
      maximum: 100,
    );
    final codes = _optionalNumList(hourly['weather_code']);
    final daylight = _optionalNumList(hourly['is_day']);
    final apparentTemperatures = _optionalNumList(
      hourly['apparent_temperature'],
    );
    final humidity = _optionalNumList(
      hourly['relative_humidity_2m'],
      minimum: 0,
      maximum: 100,
    );
    final cloudCover = _optionalNumList(
      hourly['cloud_cover'],
      minimum: 0,
      maximum: 100,
    );
    final windSpeed = _optionalNumList(hourly['wind_speed_10m'], minimum: 0);
    final windGust = _optionalNumList(hourly['wind_gusts_10m'], minimum: 0);
    final precipitationAmount = _optionalNumList(
      hourly['precipitation'],
      minimum: 0,
    );
    final length = times.length;
    if (length == 0) return const [];

    final today = DateTime.utc(
      currentTime.year,
      currentTime.month,
      currentTime.day,
    );
    final result = <HourlyForecast>[];
    final seenTimes = <DateTime>{};
    for (var index = 0; index < length; index++) {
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
      final time = _parseCivilDateTime(timeValue);
      final instant = _hourlyInstant(hourly, index);
      if (time == null || time.isBefore(today)) continue;
      final code = _weatherCodeOrNull(codeValue);
      final dayFlag = daylightValue.round();
      if (code == null ||
          daylightValue != dayFlag ||
          (dayFlag != 0 && dayFlag != 1) ||
          !seenTimes.add(instant ?? time))
        continue;
      final isDaylight = dayFlag == 1;
      final timeLabel = '${_two(time.hour)}:${_two(time.minute)}';
      final repeated =
          instant != null &&
          ((index > 0 && times[index - 1] == timeValue) ||
              (index + 1 < length && times[index + 1] == timeValue));
      result.add(
        HourlyForecast(
          localDateTime: time,
          instant: instant,
          timeLabel: repeated
              ? '$timeLabel ${_formatTimezoneLabel(null, time.difference(instant).inSeconds)}'
              : timeLabel,
          temperature: temperature.round(),
          precipitationProbability: _validatedPercentage(probability),
          description: _getWeatherDescription(code),
          iconUrl: _getWeatherIconUrl(code, isDaylight),
          apparentTemperature: _roundedAt(apparentTemperatures, index),
          humidity: _roundedAt(humidity, index),
          cloudCover: _roundedAt(cloudCover, index),
          windSpeed: _roundedAt(windSpeed, index),
          windGust: _roundedAt(windGust, index),
          precipitationAmount: _doubleAt(precipitationAmount, index),
          temperatureUnit: _unitSystem == WeatherUnitSystem.metric
              ? '°C'
              : '°F',
          windSpeedUnit: _unitSystem == WeatherUnitSystem.metric
              ? 'km/h'
              : 'mph',
          precipitationUnit: _unitSystem == WeatherUnitSystem.metric
              ? 'mm'
              : 'in',
        ),
      );
    }
    result.sort(
      (a, b) => (a.instant ?? a.localDateTime).compareTo(
        b.instant ?? b.localDateTime,
      ),
    );
    return result;
  }

  List<HourlyForecast> _hoursOnDate(
    List<HourlyForecast> hours,
    DateTime date,
  ) => hours
      .where((h) => _isSameDate(h.localDateTime, date))
      .toList(growable: false);

  List<HourlyForecast> _futureHourlyForecast(
    List<HourlyForecast> forecast,
    DateTime localNow,
  ) {
    final currentHour = DateTime.utc(
      localNow.year,
      localNow.month,
      localNow.day,
      localNow.hour,
    );
    final firstForecastHour = currentHour.add(const Duration(hours: 1));
    final nowUtc = _getUtcNow();
    // Already sorted. Avoid allocating the whole forecast every clock tick.
    if (forecast.isEmpty ||
        (forecast.first.instant?.isAfter(nowUtc) ??
            !forecast.first.localDateTime.isBefore(firstForecastHour)))
      return forecast;
    return forecast
        .where(
          (item) =>
              item.instant?.isAfter(nowUtc) ??
              !item.localDateTime.isBefore(firstForecastHour),
        )
        .toList(growable: false);
  }

  List<DailyForecast> _futureDailyForecast(
    List<DailyForecast> forecast,
    DateTime localNow,
  ) {
    final today = DateTime.utc(localNow.year, localNow.month, localNow.day);
    final future = forecast
        .where((item) {
          final date = item.date;
          return date == null ||
              DateTime.utc(date.year, date.month, date.day).isAfter(today);
        })
        .toList(growable: false);
    return future.length == forecast.length ? forecast : future;
  }

  ({int maximum, int probability})? _todayDailyComparison(
    Map<String, dynamic> forecast,
    DateTime localNow,
  ) {
    final daily = forecast['daily'];
    if (daily is! Map<String, dynamic>) return null;
    final dates = _optionalStringList(daily['time']);
    final minimums = _optionalNumList(daily['temperature_2m_min']);
    final maximums = _optionalNumList(daily['temperature_2m_max']);
    final probabilities = _optionalNumList(
      daily['precipitation_probability_max'],
      minimum: 0,
      maximum: 100,
    );
    for (var index = 0; index < dates.length; index++) {
      final date = dates[index] == null
          ? null
          : _parseCivilDateTime(dates[index]!);
      if (date == null || !_isSameDate(date, localNow)) continue;
      if (index >= minimums.length ||
          index >= maximums.length ||
          index >= probabilities.length) {
        return null;
      }
      final minimum = minimums[index];
      final maximum = maximums[index];
      final probability = probabilities[index];
      if (minimum == null ||
          maximum == null ||
          minimum > maximum ||
          probability == null) {
        return null;
      }
      return (
        maximum: maximum.round(),
        probability: _validatedPercentage(probability),
      );
    }
    return null;
  }

  ({double? yesterday, double? today, double? tomorrow}) _dailyMeanTemperatures(
    Map<String, dynamic> forecast,
    DateTime localNow,
  ) {
    final daily = forecast['daily'];
    if (daily is! Map<String, dynamic>) {
      return (yesterday: null, today: null, tomorrow: null);
    }
    final dates = _optionalStringList(daily['time']);
    final means = _optionalNumList(daily['temperature_2m_mean']);
    final maximums = _optionalNumList(daily['temperature_2m_max']);
    final minimums = _optionalNumList(daily['temperature_2m_min']);
    final yesterday = DateTime.utc(
      localNow.year,
      localNow.month,
      localNow.day - 1,
    );
    final today = DateTime.utc(localNow.year, localNow.month, localNow.day);
    final tomorrow = DateTime.utc(
      localNow.year,
      localNow.month,
      localNow.day + 1,
    );
    double? yesterdayMean;
    double? todayMean;
    double? tomorrowMean;
    for (var index = 0; index < dates.length; index++) {
      final date = dates[index] == null
          ? null
          : _parseCivilDateTime(dates[index]!);
      if (date == null ||
          (!_isSameDate(date, yesterday) &&
              !_isSameDate(date, today) &&
              !_isSameDate(date, tomorrow))) {
        continue;
      }
      if (index >= means.length ||
          index >= maximums.length ||
          index >= minimums.length) {
        continue;
      }
      final mean = means[index];
      final maximum = maximums[index];
      final minimum = minimums[index];
      if (mean == null ||
          maximum == null ||
          minimum == null ||
          mean < minimum ||
          mean > maximum) {
        continue;
      }
      if (_isSameDate(date, yesterday)) {
        yesterdayMean = mean.toDouble();
      } else if (_isSameDate(date, today)) {
        todayMean = mean.toDouble();
      } else {
        tomorrowMean = mean.toDouble();
      }
    }
    return (yesterday: yesterdayMean, today: todayMean, tomorrow: tomorrowMean);
  }

  List<DailyForecast> _toDailyForecast(
    Map<String, dynamic> forecast,
    DateTime localNow,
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
      minimum: 0,
      maximum: 100,
    );
    final codes = _optionalNumList(daily['weather_code']);
    final apparentMinimums = _optionalNumList(
      daily['apparent_temperature_min'],
    );
    final apparentMaximums = _optionalNumList(
      daily['apparent_temperature_max'],
    );
    final precipitationAmounts = _optionalNumList(
      daily['precipitation_sum'],
      minimum: 0,
    );
    final rainAmounts = _optionalNumList(daily['rain_sum'], minimum: 0);
    final showersAmounts = _optionalNumList(daily['showers_sum'], minimum: 0);
    final snowfallAmounts = _optionalNumList(daily['snowfall_sum'], minimum: 0);
    final maximumWindSpeeds = _optionalNumList(
      daily['wind_speed_10m_max'],
      minimum: 0,
    );
    final maximumWindGusts = _optionalNumList(
      daily['wind_gusts_10m_max'],
      minimum: 0,
    );
    final uvIndices = _optionalNumList(daily['uv_index_max'], minimum: 0);
    final sunrises = _optionalStringList(daily['sunrise']);
    final sunsets = _optionalStringList(daily['sunset']);
    final length = dates.length;

    final today = DateTime.utc(localNow.year, localNow.month, localNow.day);
    final result = <DailyForecast>[];
    final seenDates = <DateTime>{};
    for (var index = 0; index < length; index++) {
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
      final date = _parseCivilDateTime(dateValue);
      if (date == null || !date.isAfter(today)) continue;
      final code = _weatherCodeOrNull(codeValue);
      if (minimum > maximum || code == null || !seenDates.add(date)) continue;
      final apparentMinimum = _doubleAt(apparentMinimums, index);
      final apparentMaximum = _doubleAt(apparentMaximums, index);
      final inconsistentApparent =
          apparentMinimum != null &&
          apparentMaximum != null &&
          apparentMinimum > apparentMaximum;
      final precipitationProbability = _validatedPercentage(probability);
      final dailySummary = _hourlySummaryForRange(
        forecast,
        date,
        startHour: 0,
        endHour: 24,
        localNow: localNow,
      );
      // Il codice giornaliero Open-Meteo descrive l'evento più severo, non la
      // condizione più frequente. Per l'icona di riepilogo usiamo quindi i
      // codici orari reali quando coprono almeno tre quarti della giornata;
      // con dati parziali conserviamo il codice giornaliero del provider.
      final prevalentCode =
          dailySummary != null &&
              dailySummary.sampleCount >= 18 &&
              dailySummary.coveredSixHourPeriods == 4
          ? dailySummary.code
          : code;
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
      final dayHours = hourlyForecast
          .where((item) => _isSameDate(item.localDateTime, date))
          .toList(growable: false);
      // Daily extrema may include values between whole hours. Keep those,
      // but never exclude a temperature shown in this day's hourly detail.
      var low = minimum.round();
      var high = maximum.round();
      for (final hour in dayHours) {
        low = min(low, hour.temperature);
        high = max(high, hour.temperature);
      }
      result.add(
        DailyForecast(
          dayLabel: _weekdayLabel(date.weekday),
          dateLabel: '${date.day} ${_months[date.month - 1]}',
          minimumTemperature: low,
          maximumTemperature: high,
          precipitationProbability: precipitationProbability,
          description: _getWeatherDescription(prevalentCode),
          iconUrl: _getWeatherIconUrl(prevalentCode, true),
          date: date,
          minimumApparentTemperature: inconsistentApparent
              ? null
              : apparentMinimum?.round(),
          maximumApparentTemperature: inconsistentApparent
              ? null
              : apparentMaximum?.round(),
          precipitationAmount: _doubleAt(precipitationAmounts, index),
          rainAmount: _doubleAt(rainAmounts, index),
          showersAmount: _doubleAt(showersAmounts, index),
          snowfallAmount: _doubleAt(snowfallAmounts, index),
          maximumWindSpeed: _roundedAt(maximumWindSpeeds, index),
          maximumWindGust: _roundedAt(maximumWindGusts, index),
          uvIndex: _doubleAt(uvIndices, index),
          sunriseLabel: _timeAt(sunrises, index),
          sunsetLabel: _timeAt(sunsets, index),
          hourlyForecast: dayHours,
          temperatureUnit: _unitSystem == WeatherUnitSystem.metric
              ? '°C'
              : '°F',
          windSpeedUnit: _unitSystem == WeatherUnitSystem.metric
              ? 'km/h'
              : 'mph',
          precipitationUnit: _unitSystem == WeatherUnitSystem.metric
              ? 'mm'
              : 'in',
          snowfallUnit: _unitSystem == WeatherUnitSystem.metric ? 'cm' : 'in',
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
    result.sort((first, second) => first.date!.compareTo(second.date!));
    return result.take(7).toList(growable: false);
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
    final probabilities = _optionalNumList(
      hourly['precipitation_probability'],
      minimum: 0,
      maximum: 100,
    );
    final codes = _optionalNumList(hourly['weather_code']);
    final length = times.length;
    final firstFutureHour = DateTime.utc(
      localNow.year,
      localNow.month,
      localNow.day,
      localNow.hour,
    ).add(const Duration(hours: 1));
    final nowUtc = _getUtcNow();
    final candidates =
        <({int code, int probability, int temperature, DateTime time})>[];
    final seenTimes = <DateTime>{};

    for (var index = 0; index < length; index++) {
      final timeValue = times[index];
      final temperature = index < temperatures.length
          ? temperatures[index]
          : null;
      final probability = index < probabilities.length
          ? probabilities[index]
          : null;
      final codeValue = index < codes.length ? codes[index] : null;
      final code = codeValue == null ? null : _weatherCodeOrNull(codeValue);
      if (timeValue == null ||
          temperature == null ||
          probability == null ||
          code == null) {
        continue;
      }
      final time = _parseCivilDateTime(timeValue);
      final instant = _hourlyInstant(hourly, index);
      if (time == null ||
          !_isSameDate(time, date) ||
          time.hour < startHour ||
          time.hour >= endHour ||
          (excludeElapsedHours &&
              _isSameDate(date, localNow) &&
              !(instant?.isAfter(nowUtc) ?? !time.isBefore(firstFutureHour))) ||
          !seenTimes.add(instant ?? time)) {
        continue;
      }
      candidates.add((
        code: code,
        probability: _validatedPercentage(probability),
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
    return _PeriodSummary(
      code: prevalentCode,
      precipitationProbability: maxProbability,
      minimumTemperature: temperaturesInRange.reduce(min),
      maximumTemperature: temperaturesInRange.reduce(max),
      sampleCount: candidates.length,
      coveredSixHourPeriods: candidates
          .map((candidate) => candidate.time.hour ~/ 6)
          .toSet()
          .length,
    );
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
      return _weatherCodeSeverity(current) > _weatherCodeSeverity(best)
          ? current
          : best;
    });
  }

  int _weatherCodeSeverity(int code) => switch (code) {
    0 => 0,
    1 => 10,
    2 => 11,
    3 => 20,
    45 => 30,
    48 => 31,
    51 => 40,
    53 => 41,
    55 => 42,
    56 => 43,
    57 => 44,
    61 || 80 => 50,
    63 || 81 => 51,
    65 || 82 => 52,
    66 => 53,
    67 => 54,
    71 || 77 => 60,
    73 || 85 => 61,
    75 || 86 => 62,
    95 => 70,
    96 => 71,
    99 => 72,
    _ => -1,
  };

  int _categorySeverity(int category) => category == 8 ? -1 : category;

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

  List<num?> _optionalNumList(Object? value, {num? minimum, num? maximum}) {
    if (value is! List) return const [];
    return value
        .map<num?>((item) {
          // Un dato assente resta assente; un valore impossibile non viene
          // arrotondato o corretto silenziosamente e mostrato come previsione.
          if (item == null) return null;
          if (item is! num ||
              !item.isFinite ||
              (minimum != null && item < minimum) ||
              (maximum != null && item > maximum)) {
            return null;
          }
          return item;
        })
        .toList(growable: false);
  }

  List<String?> _optionalStringList(Object? value) {
    if (value is! List) return const [];
    return value
        .map((item) => item is String ? item : null)
        .toList(growable: false);
  }

  int? _roundedAt(List<num?> values, int index) =>
      index < values.length ? values[index]?.round() : null;

  double? _doubleAt(List<num?> values, int index) =>
      index < values.length ? values[index]?.toDouble() : null;

  String? _timeAt(List<String?> values, int index) {
    if (index >= values.length) return null;
    final value = values[index];
    if (value == null) return null;
    final time = _parseCivilDateTime(value);
    if (time == null || !value.contains('T')) return null;
    return '${_two(time.hour)}:${_two(time.minute)}';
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

  String _getCountryName(Map<String, dynamic> place, {String? languageCode}) {
    final resolved = _tryGetCountryName(place, languageCode: languageCode);
    if (resolved != null) return resolved;
    throw const WeatherInvalidResponseException();
  }

  String? _tryGetCountryName(
    Map<String, dynamic> place, {
    String? languageCode,
  }) {
    final country = (place['country'] as String?)?.trim();
    final countryCode = (place['country_code'] as String?)
        ?.trim()
        .toUpperCase();

    if (countryCode != null && countryCode.isNotEmpty) {
      final standardizedCountry = _countryNamesForLanguage(
        languageCode ?? _languageCode,
      )[countryCode];
      return standardizedCountry == null || standardizedCountry.isEmpty
          ? null
          : standardizedCountry;
    }
    return country == null || country.isEmpty ? null : country;
  }

  String _getPlaceLabel(Map<String, dynamic> place, String country) {
    return _composePlaceLabel(place, country, includeAdmin2: false);
  }

  String _getSuggestionLabel(
    Map<String, dynamic> place,
    String country, {
    required bool includeAdmin2,
  }) {
    return _composePlaceLabel(place, country, includeAdmin2: includeAdmin2);
  }

  String _composePlaceLabel(
    Map<String, dynamic> place,
    String country, {
    required bool includeAdmin2,
  }) {
    final name = (place['name'] as String? ?? '').trim();
    final admin1 = (place['admin1'] as String?)?.trim();
    final admin2 = (place['admin2'] as String?)?.trim();
    final parts = <String>[name];

    if (includeAdmin2 && admin1 != null && admin1.isNotEmpty) {
      _addDistinctLabelPart(parts, admin2);
    }

    final region = admin1 != null && admin1.isNotEmpty ? admin1 : admin2;
    if (region != null && region.isNotEmpty) {
      _addDistinctLabelPart(parts, region);
    }
    _addDistinctLabelPart(parts, country);
    return parts.join(', ');
  }

  void _addDistinctLabelPart(List<String> parts, String? value) {
    if (value == null || value.isEmpty) return;
    final normalizedValue = _normalizeText(value);
    final alreadyPresent = parts.any(
      (part) => _normalizeText(part) == normalizedValue,
    );
    if (!alreadyPresent) parts.add(value);
  }

  String? _getPlaceTimezone(Map<String, dynamic> place) {
    final timezone = (place['timezone'] as String?)?.trim();
    return timezone == null || timezone.isEmpty ? null : timezone;
  }

  bool _isEligibleCityPlace(Map<String, dynamic> place) {
    final name = place['name'];
    if (name is! String || name.trim().isEmpty) return false;
    for (final field in [
      'feature_code',
      'country_code',
      'country',
      'timezone',
      'admin1',
      'admin2',
    ]) {
      final value = place[field];
      if (value != null && value is! String) return false;
    }
    final rawLatitude = place['latitude'];
    final rawLongitude = place['longitude'];
    if (rawLatitude is! num || rawLongitude is! num) return false;
    final population = place['population'];
    if (population != null &&
        (population is! num || !population.isFinite || population < 0))
      return false;
    final featureCode = (place['feature_code'] as String?)
        ?.trim()
        .toUpperCase();
    final sourceId = place['id'];
    final countryCode = (place['country_code'] as String?)?.trim();
    final timezone = _getPlaceTimezone(place);
    final country = _tryGetCountryName(place);
    final latitude = (place['latitude'] as num?)?.toDouble();
    final longitude = (place['longitude'] as num?)?.toDouble();
    return sourceId is num &&
        sourceId.isFinite &&
        sourceId > 0 &&
        sourceId <= 9007199254740991 &&
        sourceId % 1 == 0 &&
        featureCode != null &&
        _activePopulatedPlaceFeatureCodes.contains(featureCode) &&
        countryCode != null &&
        countryCode.isNotEmpty &&
        country != null &&
        timezone != null &&
        _areValidCoordinates(latitude, longitude);
  }

  Map<String, dynamic>? _findBestPlace(
    String query,
    List<Map<String, dynamic>> places,
  ) {
    final normalizedQuery = _normalizeText(query);
    final eligiblePlaces = places.where(_isEligibleCityPlace);
    for (final place in eligiblePlaces) {
      final completeLabel = _getPlaceLabel(place, _getCountryName(place));
      if (_normalizeText(completeLabel) == normalizedQuery) return place;
    }

    final acceptedNames = _getAcceptedNames(_getSearchName(query));
    for (final place in eligiblePlaces) {
      final accepted = _searchableNames(place).any(
        (normalizedName) => acceptedNames.any(
          (name) =>
              normalizedName == name || normalizedName.startsWith('$name '),
        ),
      );
      if (accepted) return place;
    }
    return null;
  }

  List<String> _getAcceptedNames(String query) {
    final normalized = _normalizeText(query);
    return [normalized, ...(_cityAliases[normalized] ?? [])];
  }

  Set<String> _getAcceptedNamePrefixes(String query) {
    final normalized = _normalizeText(query);
    final prefixes = <String>{normalized};
    for (final entry in _cityAliases.entries) {
      if (entry.key.startsWith(normalized)) {
        prefixes.addAll(entry.value.map(_normalizeText));
      }
    }
    return prefixes;
  }

  String _getSearchName(String query) => query.split(',').first.trim();

  String _getGeocodingQuery(String query) {
    final parts = query
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    if (parts.length < 2) return parts.isEmpty ? '' : parts.first;
    // Open-Meteo usa il primo qualificatore come Paese o regione admin1.
    return '${parts[0]}, ${parts[1]}';
  }

  bool _areValidCoordinates(double? latitude, double? longitude) =>
      latitude != null &&
      longitude != null &&
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;

  String _formatTimezoneLabel(String? timezoneId, int offsetSeconds) {
    final absoluteSeconds = offsetSeconds.abs();
    final hours = absoluteSeconds ~/ 3600;
    final minutes = (absoluteSeconds % 3600) ~/ 60;
    final sign = offsetSeconds < 0 ? '−' : '+';
    final offset = 'UTC$sign${_two(hours)}:${_two(minutes)}';
    final normalizedTimezone = timezoneId?.trim();
    return normalizedTimezone == null || normalizedTimezone.isEmpty
        ? offset
        : '$normalizedTimezone · $offset';
  }

  String _normalizeText(String value) {
    const accents = {
      '\u00e0': 'a',
      '\u00e1': 'a',
      '\u00e2': 'a',
      '\u00e3': 'a',
      '\u00e4': 'a',
      '\u00e5': 'a',
      '\u0101': 'a',
      '\u0103': 'a',
      '\u0105': 'a',
      '\u00e7': 'c',
      '\u0107': 'c',
      '\u0109': 'c',
      '\u010d': 'c',
      '\u010f': 'd',
      '\u0111': 'd',
      '\u00e8': 'e',
      '\u00e9': 'e',
      '\u00ea': 'e',
      '\u00eb': 'e',
      '\u0113': 'e',
      '\u0117': 'e',
      '\u0119': 'e',
      '\u011b': 'e',
      '\u011f': 'g',
      '\u0123': 'g',
      '\u00ec': 'i',
      '\u00ed': 'i',
      '\u00ee': 'i',
      '\u00ef': 'i',
      '\u012b': 'i',
      '\u0131': 'i',
      '\u013a': 'l',
      '\u013e': 'l',
      '\u0142': 'l',
      '\u00f1': 'n',
      '\u0144': 'n',
      '\u0148': 'n',
      '\u00f2': 'o',
      '\u00f3': 'o',
      '\u00f4': 'o',
      '\u00f5': 'o',
      '\u00f6': 'o',
      '\u00f8': 'o',
      '\u014d': 'o',
      '\u0155': 'r',
      '\u0159': 'r',
      '\u015b': 's',
      '\u015f': 's',
      '\u0161': 's',
      '\u0163': 't',
      '\u0165': 't',
      '\u00f9': 'u',
      '\u00fa': 'u',
      '\u00fb': 'u',
      '\u00fc': 'u',
      '\u016b': 'u',
      '\u016f': 'u',
      '\u0171': 'u',
      '\u00fd': 'y',
      '\u00ff': 'y',
      '\u017a': 'z',
      '\u017c': 'z',
      '\u017e': 'z',
    };
    final buffer = StringBuffer();
    for (final codeUnit in value.toLowerCase().trim().codeUnits) {
      final char = String.fromCharCode(codeUnit);
      buffer.write(accents[char] ?? char);
    }
    return buffer.toString();
  }

  DateTime _getUtcNow() {
    final anchor = _networkUtcAnchor;
    final clock = _networkClock;
    if (anchor != null && clock != null) {
      return anchor.add(clock.elapsed);
    }
    return _now().toUtc();
  }

  ({DateTime local, int offset}) _forecastClock(Map<String, dynamic> forecast) {
    final now = _getUtcNow();
    final zone = forecast['timezone'];
    final offset = _cityOffset(
      now,
      _getUtcOffsetSeconds(forecast),
      forecast['_usesIanaTime'] == true && zone is String ? zone : null,
    );
    return (local: now.add(Duration(seconds: offset)), offset: offset);
  }

  int _cityOffset(DateTime instant, int fallback, String? zone) =>
      (zone == null ? null : _timeZones[zone])
          ?.timeZone(instant.millisecondsSinceEpoch)
          .offset
          .inSeconds ??
      fallback;

  DateTime _cityTime(DateTime instant, int fallback, String? zone) =>
      instant.add(Duration(seconds: _cityOffset(instant, fallback, zone)));

  bool _isDaylight(String localIso, String? sunrise, String? sunset) {
    if (sunrise == null || sunset == null) return false;
    return localIso.compareTo(_normalizeEventIso(sunrise)) >= 0 &&
        localIso.compareTo(_normalizeEventIso(sunset)) < 0;
  }

  double _dawnAmount(DateTime localNow, String? sunrise) {
    final sunriseAt = _eventWallClock(sunrise);
    if (sunriseAt == null) return 0;
    final now = _localWallClock(localNow);
    final start = sunriseAt.subtract(const Duration(minutes: 30));
    final end = sunriseAt.add(const Duration(minutes: 30));
    if (now.isBefore(start) || !now.isBefore(end)) return 0;
    if (now.isBefore(sunriseAt)) {
      return _dateProgress(now, start, sunriseAt);
    }
    return 1 - _dateProgress(now, sunriseAt, end);
  }

  double _sunsetAmount(DateTime localNow, String? sunset, double? latitude) {
    final sunsetAt = _eventWallClock(sunset);
    if (sunsetAt == null) return 0;
    final now = _localWallClock(localNow);
    final start = sunsetAt.subtract(const Duration(minutes: 30));
    if (now.isBefore(start)) return 0;
    if (now.isBefore(sunsetAt)) return _dateProgress(now, start, sunsetAt);
    return _twilightAmount(localNow, sunset, latitude);
  }

  double _twilightAmount(DateTime localNow, String? sunset, double? latitude) {
    final sunsetAt = _eventWallClock(sunset);
    final localWallClock = _localWallClock(localNow);
    if (sunsetAt == null || localWallClock.isBefore(sunsetAt)) return 0;
    final duration = Duration(
      seconds: (_civilTwilightMinutes(sunsetAt, latitude) * 60).round(),
    );
    final twilightEnd = sunsetAt.add(duration);
    if (!localWallClock.isBefore(twilightEnd)) return 0;
    final elapsedSeconds =
        localWallClock.difference(sunsetAt).inMilliseconds / 1000;
    final progress = (elapsedSeconds / duration.inSeconds).clamp(0.0, 1.0);
    return 1 - progress;
  }

  DateTime _localWallClock(DateTime value) => DateTime.utc(
    value.year,
    value.month,
    value.day,
    value.hour,
    value.minute,
    value.second,
    value.millisecond,
    value.microsecond,
  );

  DateTime? _eventWallClock(String? value) {
    if (value == null) return null;
    return _parseCivilDateTime(value);
  }

  double _civilTwilightMinutes(DateTime date, double? latitude) {
    if (latitude == null || !latitude.isFinite) return 30;
    final latitudeRadians = latitude.clamp(-89.0, 89.0) * pi / 180;
    final dayOfYear = date.difference(DateTime.utc(date.year)).inDays + 1;
    final yearLength = DateTime.utc(
      date.year + 1,
    ).difference(DateTime.utc(date.year)).inDays;
    final gamma = 2 * pi / yearLength * (dayOfYear - 1);
    final declination =
        0.006918 -
        0.399912 * cos(gamma) +
        0.070257 * sin(gamma) -
        0.006758 * cos(2 * gamma) +
        0.000907 * sin(2 * gamma) -
        0.002697 * cos(3 * gamma) +
        0.00148 * sin(3 * gamma);

    double? hourAngle(double zenithDegrees) {
      final cosine =
          (cos(zenithDegrees * pi / 180) -
              sin(latitudeRadians) * sin(declination)) /
          (cos(latitudeRadians) * cos(declination));
      if (cosine < -1 || cosine > 1) return null;
      return acos(cosine);
    }

    final sunsetAngle = hourAngle(90.8333);
    final civilDuskAngle = hourAngle(96);
    if (sunsetAngle == null || civilDuskAngle == null) return 30;
    final minutes = (civilDuskAngle - sunsetAngle) * 180 / pi * 4;
    return minutes.clamp(15.0, 120.0);
  }

  String _formatCurrentDateTime(DateTime date) {
    return '${_two(date.day)} ${_months[date.month - 1]} ${date.year}, ${_two(date.hour)}:${_two(date.minute)}:${_two(date.second)}';
  }

  String _formatApiDateTime(String localDateTime) {
    final date = _parseCivilDateTime(localDateTime);
    if (date == null || !localDateTime.contains('T')) {
      return _localized('Non disponibile', 'Not available');
    }
    final at = _localized('alle', 'at');
    return '${date.day} ${_months[date.month - 1]} ${date.year}, $at ${_two(date.hour)}:${_two(date.minute)}';
  }

  String _formatEventTime(String? value, String referenceDate) {
    if (value == null) return _localized('Non disponibile', 'Not available');
    final date = _parseCivilDateTime(value);
    if (date == null || !value.contains('T')) {
      return _localized('Non disponibile', 'Not available');
    }
    final label = '${_two(date.hour)}:${_two(date.minute)}';
    if (_formatDate(date) == referenceDate) return label;
    return '${date.day} ${_months[date.month - 1]} ${date.year}, $label';
  }

  bool _validDateParts(List<int?> parts) {
    if (parts.length != 3 || parts.any((part) => part == null)) return false;
    if (parts[0]! < 0 ||
        parts[0]! > 9999 ||
        parts[1]! < 1 ||
        parts[1]! > 12 ||
        parts[2]! < 1 ||
        parts[2]! > 31)
      return false;
    final date = DateTime.utc(parts[0]!, parts[1]!, parts[2]!);
    return date.year == parts[0] &&
        date.month == parts[1] &&
        date.day == parts[2];
  }

  String _normalizeEventIso(String value) =>
      value.replaceFirst(RegExp(r'([+-]\d{2}:\d{2}|Z)$'), '');

  DateTime? _parseCivilDateTime(String value) {
    // DateTime.parse normalizza anche date impossibili (30 febbraio, ore 25).
    // Verifichiamo i componenti prima di creare la rappresentazione civile UTC,
    // indipendente dal fuso e dai cambi d'ora del telefono.
    final match = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2})(?::(\d{2})(?:\.(\d{1,6}))?)?(?:Z|[+-]\d{2}:\d{2})?)?$',
    ).firstMatch(value.trim());
    if (match == null) return null;
    final date = [
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
    ];
    if (!_validDateParts(date)) return null;
    final hour = int.parse(match[4] ?? '0');
    final minute = int.parse(match[5] ?? '0');
    final second = int.parse(match[6] ?? '0');
    if (hour > 23 || minute > 59 || second > 59) return null;
    final micros = int.parse((match[7] ?? '').padRight(6, '0'));
    return DateTime.utc(
      date[0],
      date[1],
      date[2],
      hour,
      minute,
      second,
      micros ~/ 1000,
      micros % 1000,
    );
  }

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
        localIso.compareTo(_addMinutes(value, 20)) < 0;
  }

  bool _isNearSunset(String localIso, String? sunset) {
    if (sunset == null) return false;
    final value = _normalizeEventIso(sunset);
    return localIso.compareTo(_addMinutes(value, -30)) >= 0 &&
        localIso.compareTo(_addMinutes(value, 30)) < 0;
  }

  bool _isAfterSunset(String localIso, String? sunset) =>
      sunset != null && localIso.compareTo(_normalizeEventIso(sunset)) >= 0;

  String _addMinutes(String localIso, int minutes) {
    final parsed = _parseCivilDateTime(localIso);
    if (parsed == null) return localIso;
    return _toLocalIso(parsed.add(Duration(minutes: minutes)));
  }

  String _formatDate(DateTime date) =>
      '${date.year}-${_two(date.month)}-${_two(date.day)}';
  String _toLocalIso(DateTime date) =>
      '${date.year}-${_two(date.month)}-${_two(date.day)}T${_two(date.hour)}:${_two(date.minute)}:${_two(date.second)}';

  double _lerp(double start, double end, double progress) =>
      start + (end - start) * progress;
  double _easeIn(double progress) => progress * progress;
  double _easeOut(double progress) => 1 - pow(1 - progress, 2).toDouble();
  String _two(int value) => value.toString().padLeft(2, '0');
}
