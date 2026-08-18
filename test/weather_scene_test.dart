import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/widgets/weather_scene.dart';

void main() {
  testWidgets('ogni tema meteo costruisce la scena senza chiavi duplicate', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final theme in WeatherTheme.values) {
      await tester.pumpWidget(
        MaterialApp(home: WeatherScene(theme: theme, orbTop: 0.18)),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'theme $theme');
    }
  });
}
