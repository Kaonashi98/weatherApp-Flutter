import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/services/device_location_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('weatherapp/location');

  for (final invalid in <Map<String, dynamic>>[
    {'latitude': double.nan},
    {'longitude': double.infinity},
    {'latitude': 91},
    {'longitude': -181},
    {'admin1': 42},
    {'country': ''},
  ]) {
    test('rifiuta risposta posizione non valida: $invalid', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (_) async => {
              'latitude': 41.9,
              'longitude': 12.5,
              'name': 'Roma',
              'country': 'Italia',
              ...invalid,
            },
          );
      await expectLater(
        const DeviceLocationService().getCurrentLocation(),
        throwsA(isA<DeviceLocationUnavailableException>()),
      );
    });
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('accetta una posizione Android completa e verificabile', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'getCurrentLocation');
          return {
            'latitude': 41.8919,
            'longitude': 12.5113,
            'name': 'Roma',
            'country': 'Italia',
            'countryCode': 'IT',
            'admin1': 'Lazio',
          };
        });

    final location = await const DeviceLocationService().getCurrentLocation();

    expect(location.name, 'Roma');
    expect(location.countryCode, 'IT');
    expect(location.latitude, closeTo(41.8919, .0001));
  });

  test('distingue un permesso negato da una posizione non valida', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(code: 'permissionDenied');
        });

    expect(
      const DeviceLocationService().getCurrentLocation,
      throwsA(isA<DeviceLocationPermissionDeniedException>()),
    );
  });
}
