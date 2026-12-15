import 'dart:convert';
import 'dart:io' show gzip;

import 'package:shared_preferences/shared_preferences.dart';

import '../models/weather_models.dart';

class CachedWeatherSnapshot {
  const CachedWeatherSnapshot({
    required this.weather,
    required this.currentFetchedAt,
    required this.forecastFetchedAt,
    required this.unitSystem,
    required this.languageCode,
  });

  final WeatherViewModel weather;
  final DateTime currentFetchedAt;
  final DateTime forecastFetchedAt;

  static bool forecastValid(DateTime fetched, DateTime now) {
    final age = now.difference(fetched);
    return !age.isNegative && age < const Duration(hours: 24);
  }

  final WeatherUnitSystem unitSystem;
  final String languageCode;
}

abstract interface class WeatherCacheRepository {
  Future<CachedWeatherSnapshot?> load();
  Future<CachedWeatherSnapshot?> loadForLocation(SavedLocation location);
  Future<void> save(CachedWeatherSnapshot snapshot);
}

abstract interface class WeatherCachePreferences {
  Future<String?> getString(String key);
  Future<void> setString(String key, String value);
}

class SharedPreferencesWeatherCachePreferences
    implements WeatherCachePreferences {
  SharedPreferencesWeatherCachePreferences({SharedPreferencesAsync? delegate})
    : _delegate = delegate;

  SharedPreferencesAsync? _delegate;
  SharedPreferencesAsync get _instance =>
      _delegate ??= SharedPreferencesAsync();

  @override
  Future<String?> getString(String key) => _instance.getString(key);

  @override
  Future<void> setString(String key, String value) =>
      _instance.setString(key, value);
}

class WeatherCacheStore implements WeatherCacheRepository {
  WeatherCacheStore({WeatherCachePreferences? preferences})
    : _preferences = preferences ?? SharedPreferencesWeatherCachePreferences();

  static const _storageKey = 'weather_cache_v1';
  static const _locationKeyPrefix = 'weather_cache_v1.location.';
  final WeatherCachePreferences _preferences;

  String _locationKey(SavedLocation location) =>
      '$_locationKeyPrefix${base64Url.encode(utf8.encode(location.stableKey))}';

  @override
  Future<CachedWeatherSnapshot?> load() async {
    final stored = await _preferences.getString(_storageKey);
    return _decodeOrNull(stored);
  }

  @override
  Future<CachedWeatherSnapshot?> loadForLocation(SavedLocation location) async {
    final exact = _decodeOrNull(
      await _preferences.getString(_locationKey(location)),
    );
    if (exact?.weather.savedLocation.stableKey == location.stableKey)
      return exact;
    final latest = await load();
    return latest?.weather.savedLocation.stableKey == location.stableKey
        ? latest
        : null;
  }

  CachedWeatherSnapshot? _decodeOrNull(String? stored) {
    if (stored == null || stored.isEmpty) return null;
    try {
      final json = stored.startsWith('gz:')
          ? utf8.decode(gzip.decode(base64Decode(stored.substring(3))))
          : stored;
      return WeatherCacheCodec.decode(json);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    } on RangeError {
      return null;
    } on StateError {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  @override
  Future<void> save(CachedWeatherSnapshot snapshot) async {
    // Large multi-day series contain many repeated hourly keys.
    // Preserve support for the uncompressed V5 snapshots.
    final json = WeatherCacheCodec.encode(snapshot);
    final encoded = json.length < 16384
        ? json
        : 'gz:${base64Encode(gzip.encode(utf8.encode(json)))}';
    await _preferences.setString(
      _locationKey(snapshot.weather.savedLocation),
      encoded,
    );
    await _preferences.setString(_storageKey, encoded);
  }
}

class WeatherCacheCodec {
  const WeatherCacheCodec._();

  static String encode(CachedWeatherSnapshot snapshot) => jsonEncode({
    'version': 2,
    'currentFetchedAt': snapshot.currentFetchedAt.toUtc().toIso8601String(),
    'forecastFetchedAt': snapshot.forecastFetchedAt.toUtc().toIso8601String(),
    'unitSystem': snapshot.unitSystem.name,
    'languageCode': snapshot.languageCode,
    'weather': _weatherToJson(snapshot.weather),
  });

  static CachedWeatherSnapshot decode(String source) {
    final root = jsonDecode(source);
    if (root is! Map<String, dynamic> ||
        (root['version'] != 1 && root['version'] != 2)) {
      throw const FormatException('Unsupported weather cache');
    }
    final languageCode = _string(root, 'languageCode').toLowerCase();
    if (languageCode != 'it' && languageCode != 'en') {
      throw const FormatException('Invalid cache language');
    }
    final unitSystem = WeatherUnitSystem.values.byName(
      _string(root, 'unitSystem'),
    );
    return CachedWeatherSnapshot(
      weather: _weatherFromJson(
        _map(root, 'weather'),
        legacyVisibilityUnit: root['version'] == 1,
      ),
      currentFetchedAt: _date(root, 'currentFetchedAt').toLocal(),
      forecastFetchedAt: _date(root, 'forecastFetchedAt').toLocal(),
      unitSystem: unitSystem,
      languageCode: languageCode,
    );
  }

  static Map<String, Object?> _weatherToJson(WeatherViewModel value) => {
    'city': value.city,
    'country': value.country,
    'locationLabel': value.locationLabel,
    'savedLocation': jsonDecode(value.savedLocation.toStorage()),
    'temperature': value.temperature,
    'windSpeed': value.windSpeed,
    'humidity': value.humidity,
    'cloudCover': value.cloudCover,
    'description': value.description,
    'iconUrl': value.iconUrl,
    'theme': value.theme.name,
    'weatherCode': value.weatherCode,
    'utcOffsetSeconds': value.utcOffsetSeconds,
    'usesIanaTime': value.usesIanaTime,
    'isDaylight': value.isDaylight,
    'sunRise': value.sunRise,
    'sunSet': value.sunSet,
    'moonRise': value.moonRise,
    'moonSet': value.moonSet,
    'sunRiseLabel': value.sunRiseLabel,
    'sunSetLabel': value.sunSetLabel,
    'moonRiseLabel': value.moonRiseLabel,
    'moonSetLabel': value.moonSetLabel,
    'localNow': value.localNow.toIso8601String(),
    'localDateTime': value.localDateTime,
    'updatedAtLabel': value.updatedAtLabel,
    'updatedAt': value.updatedAt?.toIso8601String(),
    'timezoneLabel': value.timezoneLabel,
    'solarNoon': value.solarNoon,
    'moonHigh': value.moonHigh,
    'dawnAmount': value.dawnAmount,
    'sunsetAmount': value.sunsetAmount,
    'twilightAmount': value.twilightAmount,
    'apparentTemperature': value.apparentTemperature,
    'precipitationProbability': value.precipitationProbability,
    'precipitationAmount': value.precipitationAmount,
    'rainAmount': value.rainAmount,
    'showersAmount': value.showersAmount,
    'snowfallAmount': value.snowfallAmount,
    'pressure': value.pressure,
    'visibility': value.visibility,
    'windGust': value.windGust,
    'windDirection': value.windDirection,
    'visibilityUnit': value.visibilityUnit,
    'temperatureUnit': value.temperatureUnit,
    'windSpeedUnit': value.windSpeedUnit,
    'precipitationUnit': value.precipitationUnit,
    'snowfallUnit': value.snowfallUnit,
    'airQuality': value.airQuality == null
        ? null
        : _airQualityToJson(value.airQuality!),
    'todayHours': value.todayHours.map(_hourlyToJson).toList(),
    'hourlyForecast': value.hourlyForecast.map(_hourlyToJson).toList(),
    'dailyForecast': value.dailyForecast.map(_dailyToJson).toList(),
    'todayMaximumTemperature': value.todayMaximumTemperature,
    'todayPrecipitationProbability': value.todayPrecipitationProbability,
    'yesterdayMeanTemperature': value.yesterdayMeanTemperature,
    'todayMeanTemperature': value.todayMeanTemperature,
    'tomorrowMeanTemperature': value.tomorrowMeanTemperature,
  };

  static WeatherViewModel _weatherFromJson(
    Map<String, dynamic> value, {
    required bool legacyVisibilityUnit,
  }) {
    final savedLocation = SavedLocation.fromStorage(
      jsonEncode(_map(value, 'savedLocation')),
    );
    if (savedLocation.name.isEmpty || savedLocation.label.isEmpty) {
      throw const FormatException('Invalid saved location');
    }
    final visibility = value['visibility'];
    final visibilityUnit = value['visibilityUnit'];
    // La cache v1 etichettava come piedi un valore già espresso in metri.
    final visibilityIsInMeters =
        visibilityUnit == 'm' ||
        (legacyVisibilityUnit && visibilityUnit == 'ft');
    return WeatherViewModel(
      city: _string(value, 'city'),
      country: _string(value, 'country'),
      locationLabel: _string(value, 'locationLabel'),
      savedLocation: savedLocation,
      temperature: _integer(value, 'temperature'),
      windSpeed: _integer(value, 'windSpeed'),
      humidity: _integerInRange(value, 'humidity', 0, 100),
      cloudCover: _integerInRange(value, 'cloudCover', 0, 100),
      description: _string(value, 'description'),
      iconUrl: _string(value, 'iconUrl'),
      theme: WeatherTheme.values.byName(_string(value, 'theme')),
      weatherCode: _integer(value, 'weatherCode'),
      utcOffsetSeconds: _integer(value, 'utcOffsetSeconds'),
      usesIanaTime: value['usesIanaTime'] == true,
      isDaylight: _boolean(value, 'isDaylight'),
      sunRise: _optionalString(value, 'sunRise'),
      sunSet: _optionalString(value, 'sunSet'),
      moonRise: _optionalString(value, 'moonRise'),
      moonSet: _optionalString(value, 'moonSet'),
      sunRiseLabel: _string(value, 'sunRiseLabel'),
      sunSetLabel: _string(value, 'sunSetLabel'),
      moonRiseLabel: _string(value, 'moonRiseLabel'),
      moonSetLabel: _string(value, 'moonSetLabel'),
      localNow: _date(value, 'localNow'),
      localDateTime: _string(value, 'localDateTime'),
      updatedAtLabel: _string(value, 'updatedAtLabel'),
      updatedAt: _optionalDate(value, 'updatedAt'),
      timezoneLabel: _string(value, 'timezoneLabel'),
      solarNoon: _optionalString(value, 'solarNoon'),
      moonHigh: _optionalString(value, 'moonHigh'),
      dawnAmount: _number(value, 'dawnAmount'),
      sunsetAmount: _number(value, 'sunsetAmount'),
      twilightAmount: _number(value, 'twilightAmount'),
      apparentTemperature: _optionalInteger(value, 'apparentTemperature'),
      precipitationProbability: _optionalIntegerInRange(
        value,
        'precipitationProbability',
        0,
        100,
      ),
      precipitationAmount: _optionalNumber(value, 'precipitationAmount'),
      rainAmount: _optionalNumber(value, 'rainAmount'),
      showersAmount: _optionalNumber(value, 'showersAmount'),
      snowfallAmount: _optionalNumber(value, 'snowfallAmount'),
      pressure: _optionalInteger(value, 'pressure'),
      visibility: visibilityIsInMeters && visibility is int && visibility >= 0
          ? visibility
          : null,
      windGust: _optionalInteger(value, 'windGust'),
      windDirection: _optionalInteger(value, 'windDirection'),
      visibilityUnit: 'm',
      temperatureUnit: _string(value, 'temperatureUnit'),
      windSpeedUnit: _string(value, 'windSpeedUnit'),
      precipitationUnit: _string(value, 'precipitationUnit'),
      snowfallUnit: _string(value, 'snowfallUnit'),
      airQuality: value['airQuality'] == null
          ? null
          : _airQualityFromJson(_map(value, 'airQuality')),
      todayHours: value['todayHours'] == null
          ? const []
          : _mapList(
              value,
              'todayHours',
              25,
            ).map(_hourlyFromJson).toList(growable: false),
      hourlyForecast: _mapList(
        value,
        'hourlyForecast',
        240,
      ).map(_hourlyFromJson).toList(growable: false),
      dailyForecast: _mapList(
        value,
        'dailyForecast',
        10,
      ).map(_dailyFromJson).toList(growable: false),
      todayMaximumTemperature: _optionalInteger(
        value,
        'todayMaximumTemperature',
      ),
      todayPrecipitationProbability: _optionalIntegerInRange(
        value,
        'todayPrecipitationProbability',
        0,
        100,
      ),
      yesterdayMeanTemperature: _optionalNumber(
        value,
        'yesterdayMeanTemperature',
      ),
      todayMeanTemperature: _optionalNumber(value, 'todayMeanTemperature'),
      tomorrowMeanTemperature: _optionalNumber(
        value,
        'tomorrowMeanTemperature',
      ),
    );
  }

  static Map<String, Object?> _hourlyToJson(HourlyForecast value) => {
    'localDateTime': value.localDateTime.toIso8601String(),
    'instant': value.instant?.toIso8601String(),
    'timeLabel': value.timeLabel,
    'temperature': value.temperature,
    'precipitationProbability': value.precipitationProbability,
    'description': value.description,
    'iconUrl': value.iconUrl,
    'apparentTemperature': value.apparentTemperature,
    'humidity': value.humidity,
    'cloudCover': value.cloudCover,
    'windSpeed': value.windSpeed,
    'windGust': value.windGust,
    'precipitationAmount': value.precipitationAmount,
    'temperatureUnit': value.temperatureUnit,
    'windSpeedUnit': value.windSpeedUnit,
    'precipitationUnit': value.precipitationUnit,
  };

  static HourlyForecast _hourlyFromJson(Map<String, dynamic> value) =>
      HourlyForecast(
        localDateTime: _date(value, 'localDateTime'),
        instant: _optionalDate(value, 'instant'),
        timeLabel: _string(value, 'timeLabel'),
        temperature: _integer(value, 'temperature'),
        precipitationProbability: _integerInRange(
          value,
          'precipitationProbability',
          0,
          100,
        ),
        description: _string(value, 'description'),
        iconUrl: _string(value, 'iconUrl'),
        apparentTemperature: _optionalInteger(value, 'apparentTemperature'),
        humidity: _optionalIntegerInRange(value, 'humidity', 0, 100),
        cloudCover: _optionalIntegerInRange(value, 'cloudCover', 0, 100),
        windSpeed: _optionalInteger(value, 'windSpeed'),
        windGust: _optionalInteger(value, 'windGust'),
        precipitationAmount: _optionalNumber(value, 'precipitationAmount'),
        temperatureUnit: _string(value, 'temperatureUnit'),
        windSpeedUnit: _string(value, 'windSpeedUnit'),
        precipitationUnit: _string(value, 'precipitationUnit'),
      );

  static Map<String, Object?> _periodToJson(DailyPeriodForecast value) => {
    'label': value.label,
    'timeRangeLabel': value.timeRangeLabel,
    'minimumTemperature': value.minimumTemperature,
    'maximumTemperature': value.maximumTemperature,
    'precipitationProbability': value.precipitationProbability,
    'description': value.description,
    'iconUrl': value.iconUrl,
  };

  static DailyPeriodForecast _periodFromJson(Map<String, dynamic> value) =>
      DailyPeriodForecast(
        label: _string(value, 'label'),
        timeRangeLabel: _string(value, 'timeRangeLabel'),
        minimumTemperature: _integer(value, 'minimumTemperature'),
        maximumTemperature: _integer(value, 'maximumTemperature'),
        precipitationProbability: _integerInRange(
          value,
          'precipitationProbability',
          0,
          100,
        ),
        description: _string(value, 'description'),
        iconUrl: _string(value, 'iconUrl'),
      );

  static Map<String, Object?> _dailyToJson(DailyForecast value) => {
    'dayLabel': value.dayLabel,
    'dateLabel': value.dateLabel,
    'minimumTemperature': value.minimumTemperature,
    'maximumTemperature': value.maximumTemperature,
    'precipitationProbability': value.precipitationProbability,
    'description': value.description,
    'iconUrl': value.iconUrl,
    'morningForecast': value.morningForecast == null
        ? null
        : _periodToJson(value.morningForecast!),
    'eveningForecast': value.eveningForecast == null
        ? null
        : _periodToJson(value.eveningForecast!),
    'date': value.date?.toIso8601String(),
    'minimumApparentTemperature': value.minimumApparentTemperature,
    'maximumApparentTemperature': value.maximumApparentTemperature,
    'precipitationAmount': value.precipitationAmount,
    'rainAmount': value.rainAmount,
    'showersAmount': value.showersAmount,
    'snowfallAmount': value.snowfallAmount,
    'maximumWindSpeed': value.maximumWindSpeed,
    'maximumWindGust': value.maximumWindGust,
    'uvIndex': value.uvIndex,
    'sunriseLabel': value.sunriseLabel,
    'sunsetLabel': value.sunsetLabel,
    'hourlyForecast': value.hourlyForecast.map(_hourlyToJson).toList(),
    'temperatureUnit': value.temperatureUnit,
    'windSpeedUnit': value.windSpeedUnit,
    'precipitationUnit': value.precipitationUnit,
    'snowfallUnit': value.snowfallUnit,
  };

  static DailyForecast _dailyFromJson(Map<String, dynamic> value) =>
      DailyForecast(
        dayLabel: _string(value, 'dayLabel'),
        dateLabel: _string(value, 'dateLabel'),
        minimumTemperature: _integer(value, 'minimumTemperature'),
        maximumTemperature: _integer(value, 'maximumTemperature'),
        precipitationProbability: _integerInRange(
          value,
          'precipitationProbability',
          0,
          100,
        ),
        description: _string(value, 'description'),
        iconUrl: _string(value, 'iconUrl'),
        morningForecast: value['morningForecast'] == null
            ? null
            : _periodFromJson(_map(value, 'morningForecast')),
        eveningForecast: value['eveningForecast'] == null
            ? null
            : _periodFromJson(_map(value, 'eveningForecast')),
        date: _optionalDate(value, 'date'),
        minimumApparentTemperature: _optionalInteger(
          value,
          'minimumApparentTemperature',
        ),
        maximumApparentTemperature: _optionalInteger(
          value,
          'maximumApparentTemperature',
        ),
        precipitationAmount: _optionalNumber(value, 'precipitationAmount'),
        rainAmount: _optionalNumber(value, 'rainAmount'),
        showersAmount: _optionalNumber(value, 'showersAmount'),
        snowfallAmount: _optionalNumber(value, 'snowfallAmount'),
        maximumWindSpeed: _optionalInteger(value, 'maximumWindSpeed'),
        maximumWindGust: _optionalInteger(value, 'maximumWindGust'),
        uvIndex: _optionalNumber(value, 'uvIndex'),
        sunriseLabel: _optionalString(value, 'sunriseLabel'),
        sunsetLabel: _optionalString(value, 'sunsetLabel'),
        hourlyForecast: _mapList(
          value,
          'hourlyForecast',
          48,
        ).map(_hourlyFromJson).toList(growable: false),
        temperatureUnit: _string(value, 'temperatureUnit'),
        windSpeedUnit: _string(value, 'windSpeedUnit'),
        precipitationUnit: _string(value, 'precipitationUnit'),
        snowfallUnit: _string(value, 'snowfallUnit'),
      );

  static Map<String, Object?> _airQualityToJson(AirQualitySummary value) => {
    'europeanAqi': value.europeanAqi,
    'usAqi': value.usAqi,
    'pm25': value.pm25,
    'pm10': value.pm10,
    'uvIndex': value.uvIndex,
    'alderPollen': value.alderPollen,
    'birchPollen': value.birchPollen,
    'grassPollen': value.grassPollen,
    'mugwortPollen': value.mugwortPollen,
    'olivePollen': value.olivePollen,
    'ragweedPollen': value.ragweedPollen,
    'updatedAtLabel': value.updatedAtLabel,
  };

  static AirQualitySummary _airQualityFromJson(Map<String, dynamic> value) =>
      AirQualitySummary(
        europeanAqi: _optionalInteger(value, 'europeanAqi'),
        usAqi: _optionalInteger(value, 'usAqi'),
        pm25: _optionalNumber(value, 'pm25'),
        pm10: _optionalNumber(value, 'pm10'),
        uvIndex: _optionalNumber(value, 'uvIndex'),
        alderPollen: _optionalNumber(value, 'alderPollen'),
        birchPollen: _optionalNumber(value, 'birchPollen'),
        grassPollen: _optionalNumber(value, 'grassPollen'),
        mugwortPollen: _optionalNumber(value, 'mugwortPollen'),
        olivePollen: _optionalNumber(value, 'olivePollen'),
        ragweedPollen: _optionalNumber(value, 'ragweedPollen'),
        updatedAtLabel: _string(value, 'updatedAtLabel'),
      );

  static Map<String, dynamic> _map(Map<String, dynamic> value, String key) {
    final item = value[key];
    if (item is! Map<String, dynamic>) throw FormatException('Invalid $key');
    return item;
  }

  static List<Map<String, dynamic>> _mapList(
    Map<String, dynamic> value,
    String key,
    int maximumLength,
  ) {
    final items = value[key];
    if (items is! List || items.length > maximumLength) {
      throw FormatException('Invalid $key');
    }
    return items
        .map((item) {
          if (item is! Map<String, dynamic>)
            throw FormatException('Invalid $key');
          return item;
        })
        .toList(growable: false);
  }

  static String _string(Map<String, dynamic> value, String key) {
    final item = value[key];
    if (item is! String) throw FormatException('Invalid $key');
    return item;
  }

  static String? _optionalString(Map<String, dynamic> value, String key) {
    final item = value[key];
    if (item == null) return null;
    if (item is! String) throw FormatException('Invalid $key');
    return item;
  }

  static int _integer(Map<String, dynamic> value, String key) {
    final item = value[key];
    if (item is! int) throw FormatException('Invalid $key');
    return item;
  }

  static int? _optionalInteger(Map<String, dynamic> value, String key) {
    final item = value[key];
    if (item == null) return null;
    if (item is! int) throw FormatException('Invalid $key');
    return item;
  }

  static int _integerInRange(
    Map<String, dynamic> value,
    String key,
    int minimum,
    int maximum,
  ) {
    final item = _integer(value, key);
    if (item < minimum || item > maximum) throw FormatException('Invalid $key');
    return item;
  }

  static int? _optionalIntegerInRange(
    Map<String, dynamic> value,
    String key,
    int minimum,
    int maximum,
  ) {
    final item = _optionalInteger(value, key);
    if (item != null && (item < minimum || item > maximum)) {
      throw FormatException('Invalid $key');
    }
    return item;
  }

  static double _number(Map<String, dynamic> value, String key) {
    final item = value[key];
    if (item is! num || !item.isFinite) throw FormatException('Invalid $key');
    return item.toDouble();
  }

  static double? _optionalNumber(Map<String, dynamic> value, String key) {
    if (value[key] == null) return null;
    return _number(value, key);
  }

  static bool _boolean(Map<String, dynamic> value, String key) {
    final item = value[key];
    if (item is! bool) throw FormatException('Invalid $key');
    return item;
  }

  static DateTime _date(Map<String, dynamic> value, String key) {
    final parsed = DateTime.tryParse(_string(value, key));
    if (parsed == null) throw FormatException('Invalid $key');
    return parsed;
  }

  static DateTime? _optionalDate(Map<String, dynamic> value, String key) {
    if (value[key] == null) return null;
    return _date(value, key);
  }
}
