import 'dart:convert';

enum WeatherUnitSystem { metric, imperial }

extension WeatherUnitSystemX on WeatherUnitSystem {
  String get storageValue => name;
  String get temperatureApiValue =>
      this == WeatherUnitSystem.metric ? 'celsius' : 'fahrenheit';
  String get windSpeedApiValue =>
      this == WeatherUnitSystem.metric ? 'kmh' : 'mph';
  String get precipitationApiValue =>
      this == WeatherUnitSystem.metric ? 'mm' : 'inch';
}

enum WeatherTheme {
  standard,
  sunny,
  partlyCloudy,
  partlyCloudyNight,
  cloudy,
  cloudyNight,
  rainy,
  snowy,
  stormy,
  foggy,
  sunrise,
  sunset,
  sunsetGlow,
  night,
}

class CitySuggestion {
  const CitySuggestion({
    required this.id,
    required this.name,
    required this.country,
    required this.latitude,
    required this.longitude,
    required this.label,
    this.sourceId,
    this.admin1,
    this.admin2,
    this.countryCode,
    this.timezoneId,
  });

  final String id;
  final int? sourceId;
  final String name;
  final String country;
  final String? admin1;
  final String? admin2;
  final String? countryCode;
  final String? timezoneId;
  final double latitude;
  final double longitude;
  final String label;
}

class SavedLocation {
  const SavedLocation({
    required this.name,
    required this.country,
    required this.label,
    this.sourceId,
    this.admin1,
    this.admin2,
    this.countryCode,
    this.timezoneId,
    this.latitude,
    this.longitude,
    this.languageCode,
  });

  factory SavedLocation.legacy(String label) {
    final parts = label
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    return SavedLocation(
      name: parts.isEmpty ? label.trim() : parts.first,
      country: parts.length < 2 ? '' : parts.last,
      admin1: parts.length < 3 ? null : parts[parts.length - 2],
      label: label.trim(),
    );
  }

  factory SavedLocation.fromStorage(String value) {
    final trimmed = value.trim();
    // La V2 salvava nomi in chiaro. I record strutturati danneggiati non
    // devono invece diventare etichette JSON o bloccare l'intero elenco.
    if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) {
      return SavedLocation.legacy(trimmed);
    }
    try {
      final json = jsonDecode(trimmed);
      if (json is! Map<String, dynamic> || json['version'] != 1) {
        return SavedLocation.legacy('');
      }
      final name = (json['name'] as String? ?? '').trim();
      final label = (json['label'] as String? ?? '').trim();
      if (name.isEmpty || label.isEmpty) return SavedLocation.legacy('');
      final sourceId = json['sourceId'] as num?;
      final latitude = (json['latitude'] as num?)?.toDouble();
      final longitude = (json['longitude'] as num?)?.toDouble();
      if ((sourceId != null &&
              (!sourceId.isFinite ||
                  sourceId <= 0 ||
                  sourceId > 9007199254740991 ||
                  sourceId % 1 != 0)) ||
          (latitude == null) != (longitude == null) ||
          (latitude != null && (!latitude.isFinite || latitude.abs() > 90)) ||
          (longitude != null &&
              (!longitude.isFinite || longitude.abs() > 180))) {
        return SavedLocation.legacy('');
      }
      return SavedLocation(
        sourceId: sourceId?.toInt(),
        name: name,
        country: (json['country'] as String? ?? '').trim(),
        admin1: (json['admin1'] as String?)?.trim(),
        admin2: (json['admin2'] as String?)?.trim(),
        countryCode: (json['countryCode'] as String?)?.trim().toUpperCase(),
        timezoneId: (json['timezoneId'] as String?)?.trim(),
        latitude: latitude,
        longitude: longitude,
        label: label,
        languageCode: (json['languageCode'] as String?)?.trim().toLowerCase(),
      );
    } on FormatException {
      return SavedLocation.legacy('');
    } on TypeError {
      return SavedLocation.legacy('');
    }
  }

  final int? sourceId;
  final String name;
  final String country;
  final String? admin1;
  final String? admin2;
  final String? countryCode;
  final String? timezoneId;
  final double? latitude;
  final double? longitude;
  final String label;
  final String? languageCode;

  String get stableKey {
    if (sourceId != null) return 'geonames:$sourceId';
    if (latitude != null && longitude != null) {
      return 'coordinates:${latitude!.toStringAsFixed(5)},${longitude!.toStringAsFixed(5)}';
    }
    return 'legacy:${label.trim().toLowerCase()}';
  }

  String toStorage() => jsonEncode({
    'version': 1,
    'sourceId': sourceId,
    'name': name,
    'country': country,
    'admin1': admin1,
    'admin2': admin2,
    'countryCode': countryCode,
    'timezoneId': timezoneId,
    'latitude': latitude,
    'longitude': longitude,
    'label': label,
    'languageCode': languageCode,
  });
}

class HourlyForecast {
  const HourlyForecast({
    required this.localDateTime,
    this.instant,
    required this.timeLabel,
    required this.temperature,
    required this.precipitationProbability,
    required this.description,
    required this.iconUrl,
    this.apparentTemperature,
    this.humidity,
    this.cloudCover,
    this.windSpeed,
    this.windGust,
    this.precipitationAmount,
    this.temperatureUnit = '°C',
    this.windSpeedUnit = 'km/h',
    this.precipitationUnit = 'mm',
  });

  final DateTime localDateTime;
  final DateTime? instant;
  final String timeLabel;
  final int temperature;
  final int precipitationProbability;
  final String description;
  final String iconUrl;
  final int? apparentTemperature;
  final int? humidity;
  final int? cloudCover;
  final int? windSpeed;
  final int? windGust;
  final double? precipitationAmount;
  final String temperatureUnit;
  final String windSpeedUnit;
  final String precipitationUnit;
}

enum AirQualityStatus { loading, available, unavailable, timedOut, failed }

class AirQualityResult {
  const AirQualityResult(this.status, [this.summary]);

  final AirQualityStatus status;
  final AirQualitySummary? summary;
}

class AirQualitySummary {
  const AirQualitySummary({
    this.europeanAqi,
    this.usAqi,
    this.pm25,
    this.pm10,
    this.uvIndex,
    this.alderPollen,
    this.birchPollen,
    this.grassPollen,
    this.mugwortPollen,
    this.olivePollen,
    this.ragweedPollen,
    this.updatedAtLabel = '',
  });

  final int? europeanAqi;
  final int? usAqi;
  final double? pm25;
  final double? pm10;
  final double? uvIndex;
  final double? alderPollen;
  final double? birchPollen;
  final double? grassPollen;
  final double? mugwortPollen;
  final double? olivePollen;
  final double? ragweedPollen;
  final String updatedAtLabel;

  bool get hasData =>
      europeanAqi != null ||
      usAqi != null ||
      pm25 != null ||
      pm10 != null ||
      uvIndex != null ||
      hasPollenData;

  bool get hasPollenData =>
      alderPollen != null ||
      birchPollen != null ||
      grassPollen != null ||
      mugwortPollen != null ||
      olivePollen != null ||
      ragweedPollen != null;
}

class DailyPeriodForecast {
  const DailyPeriodForecast({
    required this.label,
    required this.timeRangeLabel,
    required this.minimumTemperature,
    required this.maximumTemperature,
    required this.precipitationProbability,
    required this.description,
    required this.iconUrl,
  });

  final String label;
  final String timeRangeLabel;
  final int minimumTemperature;
  final int maximumTemperature;
  final int precipitationProbability;
  final String description;
  final String iconUrl;
}

class DailyForecast {
  const DailyForecast({
    required this.dayLabel,
    required this.dateLabel,
    required this.minimumTemperature,
    required this.maximumTemperature,
    required this.precipitationProbability,
    required this.description,
    required this.iconUrl,
    this.morningForecast,
    this.eveningForecast,
    this.date,
    this.minimumApparentTemperature,
    this.maximumApparentTemperature,
    this.precipitationAmount,
    this.rainAmount,
    this.showersAmount,
    this.snowfallAmount,
    this.maximumWindSpeed,
    this.maximumWindGust,
    this.uvIndex,
    this.sunriseLabel,
    this.sunsetLabel,
    this.hourlyForecast = const [],
    this.temperatureUnit = '°C',
    this.windSpeedUnit = 'km/h',
    this.precipitationUnit = 'mm',
    this.snowfallUnit = 'cm',
  });

  final String dayLabel;
  final String dateLabel;
  final int minimumTemperature;
  final int maximumTemperature;
  final int precipitationProbability;
  final String description;
  final String iconUrl;
  final DailyPeriodForecast? morningForecast;
  final DailyPeriodForecast? eveningForecast;
  final DateTime? date;
  final int? minimumApparentTemperature;
  final int? maximumApparentTemperature;
  final double? precipitationAmount;
  final double? rainAmount;
  final double? showersAmount;
  final double? snowfallAmount;
  final int? maximumWindSpeed;
  final int? maximumWindGust;
  final double? uvIndex;
  final String? sunriseLabel;
  final String? sunsetLabel;
  final List<HourlyForecast> hourlyForecast;
  final String temperatureUnit;
  final String windSpeedUnit;
  final String precipitationUnit;
  final String snowfallUnit;
}

const Object _copyWithUnset = Object();

class WeatherViewModel {
  const WeatherViewModel({
    required this.city,
    required this.country,
    required this.locationLabel,
    required this.savedLocation,
    required this.temperature,
    required this.windSpeed,
    required this.humidity,
    required this.cloudCover,
    required this.description,
    required this.iconUrl,
    required this.theme,
    required this.weatherCode,
    required this.utcOffsetSeconds,
    this.usesIanaTime = false,
    required this.isDaylight,
    required this.sunRise,
    required this.sunSet,
    required this.moonRise,
    required this.moonSet,
    required this.sunRiseLabel,
    required this.sunSetLabel,
    required this.moonRiseLabel,
    required this.moonSetLabel,
    required this.localNow,
    required this.localDateTime,
    required this.updatedAtLabel,
    this.updatedAt,
    this.timezoneLabel = '',
    this.solarNoon,
    this.moonHigh,
    this.dawnAmount = 0,
    this.sunsetAmount = 0,
    this.twilightAmount = 0,
    this.apparentTemperature,
    this.precipitationProbability,
    this.precipitationAmount,
    this.rainAmount,
    this.showersAmount,
    this.snowfallAmount,
    this.pressure,
    this.visibility,
    this.windGust,
    this.windDirection,
    this.visibilityUnit = 'm',
    this.temperatureUnit = '°C',
    this.windSpeedUnit = 'km/h',
    this.precipitationUnit = 'mm',
    this.snowfallUnit = 'cm',
    this.airQuality,
    this.todayHours = const [],
    this.hourlyForecast = const [],
    this.dailyForecast = const [],
    this.todayMaximumTemperature,
    this.todayPrecipitationProbability,
    this.yesterdayMeanTemperature,
    this.todayMeanTemperature,
    this.tomorrowMeanTemperature,
  });

  final String city;
  final String country;
  final String locationLabel;
  final SavedLocation savedLocation;
  final int temperature;
  final int windSpeed;
  final int humidity;
  final int cloudCover;
  final String description;
  final String iconUrl;
  final WeatherTheme theme;
  final int weatherCode;
  final int utcOffsetSeconds;
  final bool usesIanaTime;
  final bool isDaylight;
  final String? sunRise;
  final String? sunSet;
  final String? moonRise;
  final String? moonSet;
  final String sunRiseLabel;
  final String sunSetLabel;
  final String moonRiseLabel;
  final String moonSetLabel;
  final DateTime localNow;
  final String localDateTime;
  final String updatedAtLabel;
  final String timezoneLabel;

  /// Data e ora civili del dato del provider, indipendenti dal tick UI.
  final DateTime? updatedAt;
  final String? solarNoon;
  final String? moonHigh;
  final double dawnAmount;
  final double sunsetAmount;
  final double twilightAmount;
  final int? apparentTemperature;
  final int? precipitationProbability;
  final double? precipitationAmount;
  final double? rainAmount;
  final double? showersAmount;
  final double? snowfallAmount;
  final int? pressure;
  final int? visibility;
  final int? windGust;
  final int? windDirection;
  final String visibilityUnit;
  final String temperatureUnit;
  final String windSpeedUnit;
  final String precipitationUnit;
  final String snowfallUnit;
  final AirQualitySummary? airQuality;

  /// Full local day for the summary, including elapsed hours.
  final List<HourlyForecast> todayHours;
  final List<HourlyForecast> hourlyForecast;
  final List<DailyForecast> dailyForecast;
  final int? todayMaximumTemperature;
  final int? todayPrecipitationProbability;
  final double? yesterdayMeanTemperature;
  final double? todayMeanTemperature;
  final double? tomorrowMeanTemperature;

  WeatherViewModel copyWith({
    int? temperature,
    int? windSpeed,
    int? humidity,
    int? cloudCover,
    String? description,
    String? iconUrl,
    WeatherTheme? theme,
    int? weatherCode,
    int? utcOffsetSeconds,
    bool? usesIanaTime,
    String? localDateTime,
    DateTime? localNow,
    String? updatedAtLabel,
    Object? updatedAt = _copyWithUnset,
    String? timezoneLabel,
    bool? isDaylight,
    double? dawnAmount,
    double? sunsetAmount,
    double? twilightAmount,
    Object? apparentTemperature = _copyWithUnset,
    Object? precipitationProbability = _copyWithUnset,
    Object? precipitationAmount = _copyWithUnset,
    Object? rainAmount = _copyWithUnset,
    Object? showersAmount = _copyWithUnset,
    Object? snowfallAmount = _copyWithUnset,
    Object? pressure = _copyWithUnset,
    Object? visibility = _copyWithUnset,
    Object? windGust = _copyWithUnset,
    Object? windDirection = _copyWithUnset,
    String? visibilityUnit,
    String? temperatureUnit,
    String? windSpeedUnit,
    String? precipitationUnit,
    String? snowfallUnit,
    Object? airQuality = _copyWithUnset,
    List<HourlyForecast>? todayHours,
    List<HourlyForecast>? hourlyForecast,
    List<DailyForecast>? dailyForecast,
    Object? todayMaximumTemperature = _copyWithUnset,
    Object? todayPrecipitationProbability = _copyWithUnset,
    Object? yesterdayMeanTemperature = _copyWithUnset,
    Object? todayMeanTemperature = _copyWithUnset,
    Object? tomorrowMeanTemperature = _copyWithUnset,
  }) {
    return WeatherViewModel(
      city: city,
      country: country,
      locationLabel: locationLabel,
      savedLocation: savedLocation,
      temperature: temperature ?? this.temperature,
      windSpeed: windSpeed ?? this.windSpeed,
      humidity: humidity ?? this.humidity,
      cloudCover: cloudCover ?? this.cloudCover,
      description: description ?? this.description,
      iconUrl: iconUrl ?? this.iconUrl,
      theme: theme ?? this.theme,
      weatherCode: weatherCode ?? this.weatherCode,
      utcOffsetSeconds: utcOffsetSeconds ?? this.utcOffsetSeconds,
      usesIanaTime: usesIanaTime ?? this.usesIanaTime,
      isDaylight: isDaylight ?? this.isDaylight,
      sunRise: sunRise,
      sunSet: sunSet,
      moonRise: moonRise,
      moonSet: moonSet,
      sunRiseLabel: sunRiseLabel,
      sunSetLabel: sunSetLabel,
      moonRiseLabel: moonRiseLabel,
      moonSetLabel: moonSetLabel,
      localNow: localNow ?? this.localNow,
      localDateTime: localDateTime ?? this.localDateTime,
      updatedAtLabel: updatedAtLabel ?? this.updatedAtLabel,
      updatedAt: identical(updatedAt, _copyWithUnset)
          ? this.updatedAt
          : updatedAt as DateTime?,
      timezoneLabel: timezoneLabel ?? this.timezoneLabel,
      solarNoon: solarNoon,
      moonHigh: moonHigh,
      dawnAmount: dawnAmount ?? this.dawnAmount,
      sunsetAmount: sunsetAmount ?? this.sunsetAmount,
      twilightAmount: twilightAmount ?? this.twilightAmount,
      apparentTemperature: identical(apparentTemperature, _copyWithUnset)
          ? this.apparentTemperature
          : apparentTemperature as int?,
      precipitationProbability:
          identical(precipitationProbability, _copyWithUnset)
          ? this.precipitationProbability
          : precipitationProbability as int?,
      precipitationAmount: identical(precipitationAmount, _copyWithUnset)
          ? this.precipitationAmount
          : precipitationAmount as double?,
      rainAmount: identical(rainAmount, _copyWithUnset)
          ? this.rainAmount
          : rainAmount as double?,
      showersAmount: identical(showersAmount, _copyWithUnset)
          ? this.showersAmount
          : showersAmount as double?,
      snowfallAmount: identical(snowfallAmount, _copyWithUnset)
          ? this.snowfallAmount
          : snowfallAmount as double?,
      pressure: identical(pressure, _copyWithUnset)
          ? this.pressure
          : pressure as int?,
      visibility: identical(visibility, _copyWithUnset)
          ? this.visibility
          : visibility as int?,
      windGust: identical(windGust, _copyWithUnset)
          ? this.windGust
          : windGust as int?,
      windDirection: identical(windDirection, _copyWithUnset)
          ? this.windDirection
          : windDirection as int?,
      visibilityUnit: visibilityUnit ?? this.visibilityUnit,
      temperatureUnit: temperatureUnit ?? this.temperatureUnit,
      windSpeedUnit: windSpeedUnit ?? this.windSpeedUnit,
      precipitationUnit: precipitationUnit ?? this.precipitationUnit,
      snowfallUnit: snowfallUnit ?? this.snowfallUnit,
      airQuality: identical(airQuality, _copyWithUnset)
          ? this.airQuality
          : airQuality as AirQualitySummary?,
      todayHours: todayHours ?? this.todayHours,
      hourlyForecast: hourlyForecast ?? this.hourlyForecast,
      dailyForecast: dailyForecast ?? this.dailyForecast,
      todayMaximumTemperature:
          identical(todayMaximumTemperature, _copyWithUnset)
          ? this.todayMaximumTemperature
          : todayMaximumTemperature as int?,
      todayPrecipitationProbability:
          identical(todayPrecipitationProbability, _copyWithUnset)
          ? this.todayPrecipitationProbability
          : todayPrecipitationProbability as int?,
      yesterdayMeanTemperature:
          identical(yesterdayMeanTemperature, _copyWithUnset)
          ? this.yesterdayMeanTemperature
          : yesterdayMeanTemperature as double?,
      todayMeanTemperature: identical(todayMeanTemperature, _copyWithUnset)
          ? this.todayMeanTemperature
          : todayMeanTemperature as double?,
      tomorrowMeanTemperature:
          identical(tomorrowMeanTemperature, _copyWithUnset)
          ? this.tomorrowMeanTemperature
          : tomorrowMeanTemperature as double?,
    );
  }
}
