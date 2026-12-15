import 'package:flutter/services.dart';

import '../models/weather_models.dart';

abstract interface class WeatherWidgetRepository {
  Future<void> update(WeatherViewModel weather);
}

class WeatherWidgetService implements WeatherWidgetRepository {
  const WeatherWidgetService();

  static const _channel = MethodChannel('weatherapp/widget');

  static Future<void> setLanguage(String? override) async {
    try {
      await _channel.invokeMethod<void>('language', override);
    } on PlatformException {
      // A widget failure should not affect the app language.
    } on MissingPluginException {
      // Android only.
    }
  }

  @override
  Future<void> update(WeatherViewModel weather) async {
    final updatedAt = weather.updatedAt;
    String two(int value) => value.toString().padLeft(2, '0');
    try {
      await _channel.invokeMethod<void>('update', {
        'location': weather.locationLabel,
        'latitude': weather.savedLocation.latitude,
        'longitude': weather.savedLocation.longitude,
        'temperature': weather.temperature,
        'temperatureUnit': weather.temperatureUnit,
        'description': weather.description,
        'weatherCode': weather.weatherCode,
        'city': weather.city,
        'precipitationProbability': weather.precipitationProbability,
        'updatedAt': weather.updatedAtLabel,
        'updatedAtCompact': updatedAt == null
            ? null
            : '${two(updatedAt.day)}/${two(updatedAt.month)}/${updatedAt.year} '
                  '${two(updatedAt.hour)}:${two(updatedAt.minute)}',
        'languageCode': weather.savedLocation.languageCode,
      });
    } on PlatformException {
      // Il widget non deve mai compromettere il flusso meteo principale.
    } on MissingPluginException {
      // Il canale è disponibile soltanto su Android.
    }
  }
}
