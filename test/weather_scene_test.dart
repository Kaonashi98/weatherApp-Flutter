import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/widgets/weather_scene.dart';

void main() {
  testWidgets(
    'prima dell alba colora il cielo senza mostrare il disco solare',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WeatherScene(
            theme: WeatherTheme.sunrise,
            isDaylight: false,
            dawnAmount: 2 / 30,
            animationsEnabled: false,
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('sun')), findsNothing);
      expect(find.byKey(const ValueKey('sun-realistic-image')), findsNothing);
      final dawnImage = tester.widget<Image>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.image is AssetImage &&
              (widget.image as AssetImage).assetName.endsWith('cielo_alba.png'),
        ),
      );
      expect(
        (dawnImage.image as AssetImage).assetName,
        contains('cielo_alba.png'),
      );
    },
  );

  testWidgets('la visibilità astronomica governa sia Sole sia Luna', (
    tester,
  ) async {
    for (final scenario in [
      (theme: WeatherTheme.sunny, isDaylight: true, orb: 'sun'),
      (theme: WeatherTheme.night, isDaylight: false, orb: 'moon'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: WeatherScene(
            theme: scenario.theme,
            isDaylight: scenario.isDaylight,
            celestialOrbVisible: false,
            animationsEnabled: false,
          ),
        ),
      );
      await tester.pump();
      expect(
        find.byKey(ValueKey(scenario.orb)),
        findsNothing,
        reason: '${scenario.orb} non deve apparire sotto l orizzonte',
      );
    }
  });

  testWidgets('Sole e Luna non vengono mai mostrati insieme', (tester) async {
    for (final scenario in [
      (theme: WeatherTheme.sunny, isDaylight: true, expected: 'sun'),
      (theme: WeatherTheme.sunset, isDaylight: true, expected: 'sun'),
      (theme: WeatherTheme.sunsetGlow, isDaylight: false, expected: 'moon'),
      (theme: WeatherTheme.night, isDaylight: false, expected: 'moon'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: WeatherScene(
            theme: scenario.theme,
            isDaylight: scenario.isDaylight,
            animationsEnabled: false,
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(ValueKey(scenario.expected)), findsOneWidget);
      expect(
        find.byKey(ValueKey(scenario.expected == 'sun' ? 'moon' : 'sun')),
        findsNothing,
      );
    }
  });

  testWidgets('rispetta la richiesta di ridurre le animazioni del sistema', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: WeatherScene(theme: WeatherTheme.rainy),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    final ticker = tester.widget<TickerMode>(
      find.byKey(const ValueKey('scene-animation-ticker-mode')),
    );
    expect(ticker.enabled, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets(
    'la barra di sistema mantiene contrasto su cielo notturno e diurno',
    (tester) async {
      for (final theme in [WeatherTheme.night, WeatherTheme.sunny]) {
        await tester.pumpWidget(
          MaterialApp(
            home: WeatherScene(theme: theme, animationsEnabled: false),
          ),
        );
        await tester.pumpAndSettle();
        final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
        );
        expect(
          region.value.statusBarIconBrightness,
          theme == WeatherTheme.night ? Brightness.light : Brightness.dark,
        );
      }
    },
  );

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

  testWidgets('ogni tema resta stabile su più fotogrammi e libera i ticker', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final theme in WeatherTheme.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: WeatherScene(
            theme: theme,
            isDaylight: !{
              WeatherTheme.night,
              WeatherTheme.partlyCloudyNight,
              WeatherTheme.cloudyNight,
              WeatherTheme.sunsetGlow,
            }.contains(theme),
            cloudCover: 65,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 480));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull, reason: 'theme $theme');

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(
        tester.binding.transientCallbackCount,
        0,
        reason: 'ticker non liberato per $theme',
      );
    }
  });

  testWidgets('le nuvole attraversano il confine del ciclo senza ripartire', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: WeatherScene(theme: WeatherTheme.cloudy)),
    );
    await tester.pump(const Duration(seconds: 39, milliseconds: 900));

    final dynamic painterBefore = tester
        .widget<CustomPaint>(
          find.byKey(const ValueKey('drifting-clouds-layer')),
        )
        .painter;
    final progressBefore = painterBefore.progress as double;

    await tester.pump(const Duration(milliseconds: 200));

    final dynamic painterAfter = tester
        .widget<CustomPaint>(
          find.byKey(const ValueKey('drifting-clouds-layer')),
        )
        .painter;
    final progressAfter = painterAfter.progress as double;

    expect(progressBefore, greaterThan(.99));
    expect(progressAfter, greaterThanOrEqualTo(1));
    expect(progressAfter, greaterThan(progressBefore));
    expect(progressAfter - progressBefore, lessThan(.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('tutte le nuvole avanzano soltanto da sinistra verso destra', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WeatherScene(
          theme: WeatherTheme.cloudy,
          cloudCover: 88,
          windSpeed: 24,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final dynamic before = tester
        .widget<CustomPaint>(
          find.byKey(const ValueKey('drifting-clouds-layer')),
        )
        .painter;
    await tester.pump(const Duration(milliseconds: 200));
    final dynamic after = tester
        .widget<CustomPaint>(
          find.byKey(const ValueKey('drifting-clouds-layer')),
        )
        .painter;

    final clouds = before.clouds as List<dynamic>;
    for (final dynamic cloud in clouds) {
      final speed = cloud.speed as double;
      final phase = cloud.phase as double;
      expect(speed, greaterThan(0));
      final firstCycle = (phase + (before.progress as double) * speed) % 1;
      final secondCycle = (phase + (after.progress as double) * speed) % 1;
      expect(
        secondCycle > firstCycle || (firstCycle > .95 && secondCycle < .05),
        isTrue,
      );
    }
  });

  testWidgets('tutti i temi sospendono completamente le animazioni', (
    tester,
  ) async {
    for (final theme in WeatherTheme.values) {
      await tester.pumpWidget(
        MaterialApp(home: WeatherScene(theme: theme, animationsEnabled: false)),
      );
      await tester.pumpAndSettle();
      expect(
        tester.binding.transientCallbackCount,
        0,
        reason: 'animazione attiva per $theme',
      );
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

  testWidgets('di notte la Luna resta nella corsia destra e segue la quota', (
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
    expect(moonPosition.top, inInclusiveRange(45, 65));
    expect(moonPosition.left, isNull);
    expect(moonPosition.right, closeTo(-16.56, .01));
    expect(
      tester.getSize(find.byKey(const ValueKey('moon'))),
      const Size.square(92),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('il Sole resta luminoso e la Luna non aggiunge aloni', (
    tester,
  ) async {
    Future<void> expectBrightOrb({required bool daylight}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WeatherScene(
            theme: daylight ? WeatherTheme.sunny : WeatherTheme.night,
            isDaylight: daylight,
            animationsEnabled: false,
          ),
        ),
      );
      await tester.pump();

      final name = daylight ? 'sun' : 'moon';
      expect(find.byKey(ValueKey('$name-brightness-filter')), findsOneWidget);
      final core = tester.widget<Container>(find.byKey(ValueKey('$name-core')));
      final decoration = core.decoration! as BoxDecoration;
      if (daylight) {
        expect(decoration.boxShadow, hasLength(2));
        expect(decoration.gradient, isA<RadialGradient>());
        expect(
          find.byKey(const ValueKey('sun-realistic-image')),
          findsOneWidget,
        );
      } else {
        expect(decoration.boxShadow, isEmpty);
        expect(decoration.gradient, isNull);
        expect(
          find.byKey(const ValueKey('moon-realistic-crop')),
          findsOneWidget,
        );
        final moonScale = tester.widget<Transform>(
          find.byKey(const ValueKey('moon-realistic-scale')),
        );
        expect(moonScale.transform.getMaxScaleOnAxis(), closeTo(1.35, .01));
        final moonImage = tester.widget<Image>(
          find.byKey(const ValueKey('moon-realistic-image')),
        );
        expect(
          (moonImage.image as AssetImage).assetName,
          endsWith('luna_realistica_dettagliata.png'),
        );
      }
      final orbSize = tester.getSize(find.byKey(ValueKey(name)));
      final coreSize = tester.getSize(find.byKey(ValueKey('$name-core')));
      final expectedScale = daylight ? .82 : .96;
      expect(coreSize.width / orbSize.width, closeTo(expectedScale, .01));
      expect(coreSize.height / orbSize.height, closeTo(expectedScale, .01));
    }

    await expectBrightOrb(daylight: true);
    await expectBrightOrb(daylight: false);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sole e Luna si spostano solo in verticale senza salti', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Future<AnimatedPositioned> positionAt(double top) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WeatherScene(
            theme: WeatherTheme.sunny,
            isDaylight: true,
            orbTop: top,
            animationsEnabled: false,
          ),
        ),
      );
      await tester.pump();
      return tester.widget<AnimatedPositioned>(
        find.byKey(const ValueKey('sun-position')),
      );
    }

    final low = await positionAt(.88);
    final middle = await positionAt(.45);
    final high = await positionAt(.08);

    expect(low.right, closeTo(-30.24, .01));
    expect(middle.right, low.right);
    expect(high.right, low.right);
    expect(low.left, isNull);
    expect(low.top, greaterThan(middle.top!));
    expect(middle.top, greaterThan(high.top!));
    expect(high.top, greaterThanOrEqualTo(8));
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

  testWidgets(
    'il crepuscolo conserva le nuvole e fa apparire gradualmente la notte',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WeatherScene(
            theme: WeatherTheme.cloudyNight,
            isDaylight: false,
            cloudCover: 90,
            twilightAmount: .5,
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey('clouds-WeatherTheme.cloudyNight')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('moon')), findsOneWidget);
      final dynamic starsPainter = tester
          .widget<CustomPaint>(find.byKey(const ValueKey('static-stars-layer')))
          .painter;
      expect(starsPainter.opacity, .25);
      final moonImage = tester.widget<Image>(
        find.descendant(
          of: find.byKey(const ValueKey('moon')),
          matching: find.byType(Image),
        ),
      );
      expect(moonImage.opacity?.value, .25);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('i colori dell alba non eliminano pioggia e nuvole', (
    tester,
  ) async {
    Future<List<Color>> gradientFor(double dawnAmount) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WeatherScene(
            theme: WeatherTheme.rainy,
            isDaylight: false,
            cloudCover: 90,
            weatherCode: 63,
            windSpeed: 18,
            dawnAmount: dawnAmount,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final container = tester.widget<AnimatedContainer>(
        find.byType(AnimatedContainer).first,
      );
      return ((container.decoration! as BoxDecoration).gradient!
              as LinearGradient)
          .colors;
    }

    final nightRain = await gradientFor(0);
    final dawnRain = await gradientFor(.8);
    expect(dawnRain, isNot(nightRain));
    expect(find.byKey(const ValueKey('rain-repaint-boundary')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('clouds-WeatherTheme.rainy')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('le stelle animate mantengono spazio dalle stelle statiche', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: WeatherScene(theme: WeatherTheme.night)),
    );
    await tester.pump();
    final dynamic painter = tester
        .widget<CustomPaint>(find.byKey(const ValueKey('static-stars-layer')))
        .painter;
    const animated = [
      Offset(.245, .054),
      Offset(.705, .041),
      Offset(.765, .062),
    ];
    for (final dynamic star in painter.stars as List<dynamic>) {
      final position = Offset(star.x as double, star.y as double);
      for (final animatedStar in animated) {
        expect((position - animatedStar).distance, greaterThanOrEqualTo(.038));
      }
    }
  });

  testWidgets(
    'la Luna sotto l orizzonte resta nascosta mentre le stelle restano',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: WeatherScene(
            theme: WeatherTheme.night,
            celestialOrbVisible: false,
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('moon')), findsNothing);
      expect(find.byKey(const ValueKey('static-stars-layer')), findsOneWidget);
    },
  );

  testWidgets('pioggia e temporali restano attivi durante il crepuscolo', (
    tester,
  ) async {
    for (final theme in [WeatherTheme.rainy, WeatherTheme.stormy]) {
      await tester.pumpWidget(
        MaterialApp(
          home: WeatherScene(
            theme: theme,
            isDaylight: false,
            cloudCover: 90,
            twilightAmount: .8,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.byKey(const ValueKey('rain-repaint-boundary')),
        findsOneWidget,
        reason: 'precipitazione assente per $theme',
      );
      expect(tester.takeException(), isNull, reason: 'theme $theme');
    }
  });

  testWidgets('il temporale mostra un solo fulmine irregolare e ramificato', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: WeatherScene(theme: WeatherTheme.stormy)),
    );
    await tester.pump(const Duration(milliseconds: 1900));

    final strikeFinder = find.byKey(const ValueKey('lightning-strike'));
    expect(strikeFinder, findsOneWidget);
    final dynamic painter = tester.widget<CustomPaint>(strikeFinder).painter;
    final dynamic strike = painter.strike;
    final main = (strike.main as List<dynamic>).cast<Offset>();
    final branches = (strike.branches as List<dynamic>)
        .map((dynamic branch) => (branch as List<dynamic>).cast<Offset>())
        .toList();
    final visibleTop = main.where((point) => point.dy < .07).toList();

    expect(visibleTop.length, greaterThanOrEqualTo(5));
    expect(
      visibleTop.map((point) => point.dx).reduce(max) -
          visibleTop.map((point) => point.dx).reduce(min),
      greaterThan(.04),
    );
    expect(branches.length, greaterThanOrEqualTo(3));
    expect(branches.where((branch) => branch.first.dy < .07).length, 2);

    await tester.pump(const Duration(milliseconds: 320));
    expect(strikeFinder, findsNothing);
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
