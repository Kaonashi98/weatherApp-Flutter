import 'dart:convert';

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
  });

  final String id;
  final int? sourceId;
  final String name;
  final String country;
  final String? admin1;
  final String? admin2;
  final String? countryCode;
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
    try {
      final json = jsonDecode(value);
      if (json is! Map<String, dynamic> || json['version'] != 1) {
        return SavedLocation.legacy(value);
      }
      final name = (json['name'] as String? ?? '').trim();
      final label = (json['label'] as String? ?? '').trim();
      if (name.isEmpty || label.isEmpty) return SavedLocation.legacy(value);
      return SavedLocation(
        sourceId: (json['sourceId'] as num?)?.round(),
        name: name,
        country: (json['country'] as String? ?? '').trim(),
        admin1: (json['admin1'] as String?)?.trim(),
        admin2: (json['admin2'] as String?)?.trim(),
        countryCode: (json['countryCode'] as String?)?.trim().toUpperCase(),
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        label: label,
        languageCode: (json['languageCode'] as String?)?.trim().toLowerCase(),
      );
    } on FormatException {
      return SavedLocation.legacy(value);
    } on TypeError {
      return SavedLocation.legacy(value);
    }
  }

  final int? sourceId;
  final String name;
  final String country;
  final String? admin1;
  final String? admin2;
  final String? countryCode;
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
    'latitude': latitude,
    'longitude': longitude,
    'label': label,
    'languageCode': languageCode,
  });
}

class HourlyForecast {
  const HourlyForecast({
    required this.localDateTime,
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
  });

  final DateTime localDateTime;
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
    this.eventDescription,
    this.eventProbability,
  });

  final String label;
  final String timeRangeLabel;
  final int minimumTemperature;
  final int maximumTemperature;
  final int precipitationProbability;
  final String description;
  final String iconUrl;
  final String? eventDescription;
  final int? eventProbability;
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
    this.eventDescription,
    this.eventProbability,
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
  });

  final String dayLabel;
  final String dateLabel;
  final int minimumTemperature;
  final int maximumTemperature;
  final int precipitationProbability;
  final String description;
  final String iconUrl;
  final String? eventDescription;
  final int? eventProbability;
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
}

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
    required this.isDaylight,
    required this.sunRise,
    required this.sunSet,
    required this.moonRise,
    required this.moonSet,
    required this.sunRiseLabel,
    required this.sunSetLabel,
    required this.moonRiseLabel,
    required this.moonSetLabel,
    required this.localDateTime,
    required this.updatedAtLabel,
    this.hourlyForecast = const [],
    this.dailyForecast = const [],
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
  final bool isDaylight;
  final String? sunRise;
  final String? sunSet;
  final String? moonRise;
  final String? moonSet;
  final String sunRiseLabel;
  final String sunSetLabel;
  final String moonRiseLabel;
  final String moonSetLabel;
  final String localDateTime;
  final String updatedAtLabel;
  final List<HourlyForecast> hourlyForecast;
  final List<DailyForecast> dailyForecast;

  WeatherViewModel copyWith({
    String? iconUrl,
    WeatherTheme? theme,
    String? localDateTime,
    bool? isDaylight,
    List<HourlyForecast>? hourlyForecast,
  }) {
    return WeatherViewModel(
      city: city,
      country: country,
      locationLabel: locationLabel,
      savedLocation: savedLocation,
      temperature: temperature,
      windSpeed: windSpeed,
      humidity: humidity,
      cloudCover: cloudCover,
      description: description,
      iconUrl: iconUrl ?? this.iconUrl,
      theme: theme ?? this.theme,
      weatherCode: weatherCode,
      utcOffsetSeconds: utcOffsetSeconds,
      isDaylight: isDaylight ?? this.isDaylight,
      sunRise: sunRise,
      sunSet: sunSet,
      moonRise: moonRise,
      moonSet: moonSet,
      sunRiseLabel: sunRiseLabel,
      sunSetLabel: sunSetLabel,
      moonRiseLabel: moonRiseLabel,
      moonSetLabel: moonSetLabel,
      localDateTime: localDateTime ?? this.localDateTime,
      updatedAtLabel: updatedAtLabel,
      hourlyForecast: hourlyForecast ?? this.hourlyForecast,
      dailyForecast: dailyForecast,
    );
  }
}
