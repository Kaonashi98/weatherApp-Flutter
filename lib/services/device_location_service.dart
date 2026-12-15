import 'package:flutter/services.dart';

class DeviceLocationPermissionDeniedException implements Exception {
  const DeviceLocationPermissionDeniedException();
}

class DeviceLocationUnavailableException implements Exception {
  const DeviceLocationUnavailableException();
}

class DeviceLocation {
  const DeviceLocation({
    required this.latitude,
    required this.longitude,
    required this.name,
    required this.country,
    this.countryCode,
    this.admin1,
    this.admin2,
  });

  final double latitude;
  final double longitude;
  final String name;
  final String country;
  final String? countryCode;
  final String? admin1;
  final String? admin2;
}

abstract interface class DeviceLocationRepository {
  Future<DeviceLocation> getCurrentLocation();
}

class DeviceLocationService implements DeviceLocationRepository {
  const DeviceLocationService();

  static const _channel = MethodChannel('weatherapp/location');

  @override
  Future<DeviceLocation> getCurrentLocation() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getCurrentLocation',
      );
      final latitude = result?['latitude'];
      final longitude = result?['longitude'];
      final name = result?['name'];
      final country = result?['country'];
      if (latitude is! num ||
          longitude is! num ||
          !latitude.isFinite ||
          !longitude.isFinite ||
          name is! String ||
          name.trim().isEmpty ||
          country is! String ||
          country.trim().isEmpty ||
          latitude < -90 ||
          latitude > 90 ||
          longitude < -180 ||
          longitude > 180) {
        throw const DeviceLocationUnavailableException();
      }
      return DeviceLocation(
        latitude: latitude.toDouble(),
        longitude: longitude.toDouble(),
        name: name.trim(),
        country: country.trim(),
        countryCode: _optionalText(result?['countryCode']),
        admin1: _optionalText(result?['admin1']),
        admin2: _optionalText(result?['admin2']),
      );
    } on PlatformException catch (error) {
      if (error.code == 'permissionDenied') {
        throw const DeviceLocationPermissionDeniedException();
      }
      throw const DeviceLocationUnavailableException();
    } on MissingPluginException {
      throw const DeviceLocationUnavailableException();
    }
  }

  String? _optionalText(Object? value) {
    if (value == null) return null;
    if (value is! String) throw const DeviceLocationUnavailableException();
    return value.trim().isEmpty ? null : value.trim();
  }
}
