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

  testWidgets('la pioggia viene isolata dal resto della scena animata', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: WeatherScene(theme: WeatherTheme.rainy, orbTop: 0.18),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byKey(const ValueKey('rain-repaint-boundary')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'le animazioni della scena possono essere sospese durante lo scroll',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WeatherScene(
            theme: WeatherTheme.rainy,
            animationsEnabled: false,
          ),
        ),
      );

      final tickerMode = tester.widget<TickerMode>(
        find.byKey(const ValueKey('scene-animation-ticker-mode')),
      );
      expect(tickerMode.enabled, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('di notte luna e stelle restano visibili sopra il pannello', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: WeatherScene(
          theme: WeatherTheme.night,
          isDaylight: false,
          orbTop: .07,
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('moon')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('stars-WeatherTheme.night')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('twinkling-stars-layer')), findsOneWidget);
    final moonPosition = tester.widget<AnimatedPositioned>(
      find.byKey(const ValueKey('moon-position')),
    );
    expect(moonPosition.top, lessThanOrEqualTo(20));
    expect(moonPosition.right, 72);
    expect(tester.takeException(), isNull);
  });

  testWidgets('il cielo notturno limita il brillio a un livello isolato', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WeatherScene(theme: WeatherTheme.night, isDaylight: false),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(
      find.byKey(const ValueKey('twinkling-stars-repaint-boundary')),
      findsOneWidget,
    );
    expect(tester.binding.transientCallbackCount, lessThanOrEqualTo(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('il brillio si arresta quando le animazioni sono sospese', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WeatherScene(
          theme: WeatherTheme.night,
          isDaylight: false,
          animationsEnabled: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('twinkling-stars-layer')), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pioggia e neve distinguono il cielo diurno da quello notturno', (
    tester,
  ) async {
    Future<List<Color>> gradientFor(WeatherTheme theme, bool isDaylight) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WeatherScene(theme: theme, isDaylight: isDaylight),
        ),
      );
      await tester.pump();
      final container = tester.widget<AnimatedContainer>(
        find.byType(AnimatedContainer).first,
      );
      final decoration = container.decoration! as BoxDecoration;
      return (decoration.gradient! as LinearGradient).colors;
    }

    final rainyDay = await gradientFor(WeatherTheme.rainy, true);
    final rainyNight = await gradientFor(WeatherTheme.rainy, false);
    final snowyDay = await gradientFor(WeatherTheme.snowy, true);
    final snowyNight = await gradientFor(WeatherTheme.snowy, false);

    expect(rainyDay, isNot(rainyNight));
    expect(snowyDay, isNot(snowyNight));
    expect(tester.takeException(), isNull);
  });

  testWidgets('alba e tramonto mantengono la nuvolosità reale', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WeatherScene(
          theme: WeatherTheme.sunset,
          isDaylight: true,
          cloudCover: 55,
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('sun')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('clouds-WeatherTheme.sunset')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('il bagliore dopo il tramonto mostra luna e prime stelle', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: WeatherScene(
          theme: WeatherTheme.sunsetGlow,
          isDaylight: false,
          cloudCover: 8,
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('moon')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('stars-WeatherTheme.sunsetGlow')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('twinkling-stars-layer')), findsOneWidget);
    expect(find.byKey(const ValueKey('sun')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tramonto, bagliore e notte usano tre tavolozze distinte', (
    tester,
  ) async {
    Future<List<Color>> gradientFor(WeatherTheme theme) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WeatherScene(
            theme: theme,
            isDaylight: theme == WeatherTheme.sunset,
          ),
        ),
      );
      await tester.pump();
      final container = tester.widget<AnimatedContainer>(
        find.byType(AnimatedContainer).first,
      );
      final decoration = container.decoration! as BoxDecoration;
      return (decoration.gradient! as LinearGradient).colors;
    }

    final sunset = await gradientFor(WeatherTheme.sunset);
    final glow = await gradientFor(WeatherTheme.sunsetGlow);
    final night = await gradientFor(WeatherTheme.night);

    expect(sunset, isNot(glow));
    expect(glow, isNot(night));
    expect(tester.takeException(), isNull);
  });
}
