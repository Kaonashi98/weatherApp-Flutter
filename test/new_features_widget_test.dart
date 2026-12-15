import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:weather_app_flutter/l10n/app_strings.dart';
import 'package:weather_app_flutter/main.dart';
import 'package:weather_app_flutter/widgets/forecast_insights.dart';
import 'package:weather_app_flutter/widgets/weather_section_title.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/screens/weather_screen.dart';
import 'package:weather_app_flutter/services/favorite_cities_store.dart';
import 'package:weather_app_flutter/services/app_language_store.dart';
import 'package:weather_app_flutter/services/device_location_service.dart';
import 'package:weather_app_flutter/services/recent_cities_store.dart';
import 'package:weather_app_flutter/services/weather_service.dart';
import 'package:weather_app_flutter/services/weather_widget_service.dart';
import 'package:weather_app_flutter/services/startup_city_store.dart';
import 'package:weather_app_flutter/services/startup_city_hint_store.dart';
import 'package:weather_app_flutter/services/v5_feature_hints_store.dart';

import 'italian_phone.dart';

void main() {
  useItalianPhone();
  testWidgets('I titoli lunghi vanno a capo solo tra parole intere', (
    tester,
  ) async {
    const labels = [
      'PRECIPITAZIONI',
      'TEMPERATURA PERCEPITA',
      'ADDITIONAL INFORMATION',
      'PRECIPITATION',
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: SizedBox(
              width: 175,
              child: Column(
                children: [
                  for (final label in labels) WeatherSectionTitle(label),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    for (final label in labels) {
      final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
      for (final word in RegExp(r'\S+').allMatches(label)) {
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: word.start, extentOffset: word.end),
        );
        expect(
          boxes.map((box) => box.top).toSet(),
          hasLength(1),
          reason: word.group(0),
        );
      }
    }
    expect(tester.takeException(), isNull);
  });

  for (final language in ['it', 'en']) {
    testWidgets('Intestazione meteo integra su schermi stretti ($language)', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 720);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.platformDispatcher.localesTestValue = [Locale(language)];
      await tester.pumpWidget(
        WeatherApp(
          recentCitiesRepository: _MemoryRecentCitiesRepository(),
          favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
          weatherService: _ForecastWeatherService(),
        ),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Roma');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final label = find.text(language == 'it' ? 'LOCALITÀ' : 'LOCATION');
      final back = find.text(language == 'it' ? 'Cambia città' : 'Change city');
      for (final width in [360, 320, 340, 375, 393, 412, 430, 480, 600]) {
        for (final scale in [1.0, 1.15, 1.2, 1.3, 1.6, 2.0]) {
          tester.view.physicalSize = Size(width.toDouble(), 740);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          final reason = 'width=$width scale=$scale';
          final paragraph = tester.renderObject<RenderParagraph>(label);
          expect(
            paragraph.size.width + .01,
            greaterThanOrEqualTo(
              paragraph.getMaxIntrinsicWidth(double.infinity),
            ),
            reason: reason,
          );
          final bounds = tester.getRect(label);
          for (final control in [
            back,
            find.byKey(const ValueKey('favorite-toggle')),
            find.byKey(const ValueKey('startup-city-toggle')),
          ]) {
            final rect = tester.getRect(control);
            expect(bounds.overlaps(rect), isFalse, reason: reason);
            expect(
              rect.right,
              lessThanOrEqualTo(width.toDouble()),
              reason: reason,
            );
          }
          expect(tester.takeException(), isNull, reason: reason);
        }
      }
    });
  }

  testWidgets(
    'La tua giornata riassume le fasce locali senza duplicare le raffiche',
    (tester) async {
      final day = _weather.copyWith(
        localNow: DateTime(2026, 12, 12, 2),
        hourlyForecast: [
          for (final (hour, temp, description) in [
            (3, 19, 'Prevalentemente sereno'),
            (11, 24, 'Sereno'),
            (12, 21, 'Nuvoloso'),
            (13, 22, 'Pioggia'),
            (14, 21, 'Pioggia'),
            (23, 20, 'Coperto'),
          ])
            HourlyForecast(
              localDateTime: DateTime(2026, 12, 12, hour),
              timeLabel: '${hour.toString().padLeft(2, '0')}:00',
              temperature: temp,
              precipitationProbability: 0,
              description: description,
              iconUrl: '',
              windGust: 34,
            ),
        ],
      );
      Future<void> show(double scale) => tester.pumpWidget(
        MaterialApp(
          locale: const Locale('it'),
          supportedLocales: const [Locale('it')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: SingleChildScrollView(
              child: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: SizedBox(width: 350, child: DayBrief(weather: day)),
              ),
            ),
          ),
        ),
      );
      await show(1);
      for (final text in [
        'Mattina',
        'Sereno',
        'Pomeriggio',
        'Pioggia',
        'Sera',
        'Coperto',
        'Da 21° a 22°C',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      expect(find.text('Notte'), findsNothing);
      expect(find.text('24°C'), findsOneWidget);
      expect(find.text('20°C'), findsOneWidget);
      expect(find.textContaining('03:00'), findsNothing);
      expect(find.textContaining('23:00'), findsNothing);
      expect(find.textContaining('km/h'), findsNothing);
      await show(2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Dacca mantiene tre colonne con descrizioni lunghe e testo grande',
    (tester) async {
      final day = _weather.copyWith(
        localNow: DateTime(2026, 12, 13, 20),
        todayHours: [
          for (final (hour, condition) in [
            (6, 'Pioviggine debole'),
            (12, 'Pioviggine intensa'),
            (18, 'Rovesci moderati'),
          ])
            HourlyForecast(
              localDateTime: DateTime(2026, 12, 13, hour),
              timeLabel: '$hour:00',
              temperature: hour,
              precipitationProbability: 80,
              description: condition,
              iconUrl: '',
            ),
        ],
      );
      for (final scale in [1.0, 2.0]) {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('it'),
            supportedLocales: const [Locale('it')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Scaffold(
              body: SingleChildScrollView(
                child: MediaQuery(
                  data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                  child: SizedBox(width: 310, child: DayBrief(weather: day)),
                ),
              ),
            ),
          ),
        );
        final morning = tester.getCenter(find.text('Mattina'));
        for (final (name, condition, temp) in [
          ('Mattina', 'Pioviggine debole', '6°C'),
          ('Pomeriggio', 'Pioviggine intensa', '12°C'),
          ('Sera', 'Rovesci moderati', '18°C'),
        ]) {
          final paragraph = tester.renderObject<RenderParagraph>(
            find.text(condition),
          );
          expect(
            paragraph.size.width + 0.1,
            greaterThanOrEqualTo(
              paragraph.getMinIntrinsicWidth(double.infinity),
            ),
          );
          final center = tester.getCenter(find.text(name));
          expect(center.dy, closeTo(morning.dy, 1));
          expect(
            tester.getCenter(find.text(temp)).dy,
            closeTo(tester.getCenter(find.text('6°C')).dy, 1),
          );
          expect(
            tester.getCenter(find.text(condition)).dx,
            closeTo(center.dx, 1),
          );
          expect(
            tester.getSize(find.text(condition)).height,
            greaterThan(20 * scale),
          );
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('Intervalli sotto zero e temperatura costante', (tester) async {
    final day = _weather.copyWith(
      localNow: DateTime(2026, 12, 13, 20),
      todayHours: [
        for (final (hour, temp) in [
          (6, -5),
          (11, -2),
          (12, -1),
          (17, 0),
          (18, -3),
        ])
          HourlyForecast(
            localDateTime: DateTime(2026, 12, 13, hour),
            timeLabel: '$hour:00',
            temperature: temp,
            precipitationProbability: 0,
            description: 'Neve debole',
            iconUrl: '',
          ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('it'),
        supportedLocales: const [Locale('it')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: SizedBox(width: 290, child: DayBrief(weather: day)),
        ),
      ),
    );
    for (final text in ['Da −5° a −2°C', 'Da −1° a 0°C', '−3°C']) {
      expect(find.text(text), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'New York mostra tre fasce affiancate e ignora le ore di domani',
    (tester) async {
      final day = _weather.copyWith(
        localNow: DateTime(2026, 12, 13, 9),
        hourlyForecast: [
          for (final (hour, t) in [
            (10, 7),
            (11, 9),
            (12, 12),
            (18, 6),
            (24, 1),
          ])
            HourlyForecast(
              localDateTime: DateTime(2026, 12, 13, hour),
              timeLabel: '$hour:00',
              temperature: t,
              precipitationProbability: 0,
              description: hour < 12 ? 'Sereno' : 'Coperto',
              iconUrl: 'assets/weather_icons/day/113.png',
            ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('it'),
          supportedLocales: const [Locale('it')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: SizedBox(width: 310, child: DayBrief(weather: day)),
          ),
        ),
      );
      for (final (name, temp) in [
        ('Mattina', 'Da 7° a 9°C'),
        ('Pomeriggio', '12°C'),
        ('Sera', '6°C'),
      ]) {
        expect(
          tester.getCenter(find.text(name)).dx,
          closeTo(tester.getCenter(find.text(temp)).dx, 1),
        );
        expect(
          tester.getCenter(find.text(name)).dy,
          tester.getCenter(find.text('Mattina')).dy,
        );
      }
      expect(find.text('1°C'), findsNothing);
      expect(find.text('Coperto'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'grafico mostra intervallo reale e quantità non arrotondate a zero',
    (tester) async {
      final hours = [
        for (final i in [0, 1])
          HourlyForecast(
            localDateTime: DateTime(2026, 12, 13, 10 + i),
            timeLabel: '${10 + i}:00',
            temperature: 12,
            precipitationProbability: i * 38,
            precipitationAmount: i == 0 ? 0.03 : 0,
            description: '',
            iconUrl: '',
          ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('it'),
          supportedLocales: const [Locale('it')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(body: ForecastChart(hours: hours)),
        ),
      );
      final metric = find.byKey(const ValueKey('chart-metric'));
      tester.widget<DropdownButton<int>>(metric).onChanged!(2);
      await tester.pump();
      expect(find.text('0 – 38%'), findsOneWidget);
      tester.widget<DropdownButton<int>>(metric).onChanged!(3);
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('chart-reading'))).data,
        contains('0,03 mm'),
      );
      expect(find.text('0 mm – 0,03 mm'), findsOneWidget);
    },
  );

  testWidgets(
    'anche alle 23:30 mostra tutte le fasce di oggi, mai quelle di domani',
    (tester) async {
      final data = _weather.copyWith(
        localNow: DateTime(2026, 8, 18, 23, 30),
        todayHours: [
          for (final hour in [6, 12, 18])
            HourlyForecast(
              localDateTime: DateTime(2026, 8, 18, hour),
              timeLabel: '$hour:00',
              temperature: hour,
              precipitationProbability: 0,
              description: 'Clear',
              iconUrl: '',
            ),
        ],
        hourlyForecast: _weather.dailyForecast.first.hourlyForecast,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DayBrief(weather: data)),
        ),
      );
      for (final value in [
        'Morning',
        'Afternoon',
        'Evening',
        '6°C',
        '12°C',
        '18°C',
      ]) {
        expect(find.text(value), findsOneWidget);
      }
      expect(find.text('From 20° to 31°C'), findsNothing);
    },
  );

  testWidgets('grafico senza misure non inventa un intervallo o gesti', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForecastChart(hours: [_weather.hourlyForecast.first]),
        ),
      ),
    );
    tester
        .widget<DropdownButton<int>>(find.byKey(const ValueKey('chart-metric')))
        .onChanged!(1);
    await tester.pump();
    expect(find.text('No data available'), findsOneWidget);
    expect(find.byKey(const ValueKey('forecast-plot')), findsNothing);
    expect(find.textContaining('Tap or drag'), findsNothing);
    expect(find.textContaining('0 – 0'), findsNothing);
  });

  testWidgets('V6 in English: day periods, precipitation and chart', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 12, 13, 18);
    HourlyForecast hour(int i) {
      final time = now.add(Duration(hours: i));
      return HourlyForecast(
        localDateTime: time,
        timeLabel: '${time.hour.toString().padLeft(2, '0')}:00',
        temperature: i == -12 ? -5 : -2,
        precipitationProbability: i == 5 ? 100 : 75,
        precipitationAmount: i == 5 ? 1.2 : 0,
        description: 'Light snow',
        iconUrl: '',
      );
    }

    final data = _weather.copyWith(
      localNow: now,
      todayHours: [for (int i = -18; i < 6; i++) hour(i)],
      hourlyForecast: [for (int i = 1; i <= 24; i++) hour(i)],
      precipitationProbability: 80,
      precipitationAmount: 0.03,
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 310,
              child: Column(
                children: [
                  DayBrief(weather: data),
                  PrecipitationCard(weather: data),
                  ForecastChart(hours: data.hourlyForecast),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    for (final value in [
      'YOUR DAY',
      'Morning',
      'Afternoon',
      'Evening',
      'From −5° to −2°C',
      'Next 24 hours',
      'Precipitation likely',
      '0.03 mm',
      '100% at 23:00',
      '1.2 mm',
      'Hourly chance',
      'Temperature',
    ]) {
      expect(find.text(value), findsWidgets, reason: value);
    }
    expect(find.text('Light snow'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dacca: precipitazioni a cavallo della mezzanotte', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 12, 13, 18);
    final data = _weather.copyWith(
      localNow: now,
      precipitationProbability: 82,
      precipitationAmount: 0.03,
      hourlyForecast: [
        for (int i = 1; i <= 24; i++)
          HourlyForecast(
            localDateTime: now.add(Duration(hours: i)),
            timeLabel: '${((18 + i) % 24).toString().padLeft(2, '0')}:00',
            temperature: 20,
            precipitationProbability: i == 5
                ? 100
                : i <= 7
                ? 75
                : 0,
            precipitationAmount: i == 5 ? 13.2 : 0,
            description: 'Pioggia',
            iconUrl: '',
          ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('it'),
        supportedLocales: const [Locale('it')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 310,
              child: PrecipitationCard(weather: data),
            ),
          ),
        ),
      ),
    );
    for (final text in [
      '82%',
      '0,03 mm',
      'Oggi 19:00 – Domani 01:00',
      '100% alle 23:00',
      '13,2 mm',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.textContaining('≥'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Bisceglie: zero adesso, possibilità domani e accumulo distinto',
    (tester) async {
      final now = DateTime.utc(2026, 12, 13, 14);
      Future<void> show(double? amount) async {
        final data = _weather.copyWith(
          localNow: now,
          precipitationProbability: 0,
          precipitationAmount: 0.0,
          hourlyForecast: [
            for (int i = 1; i <= 24; i++)
              HourlyForecast(
                localDateTime: now.add(Duration(hours: i)),
                timeLabel: '${((14 + i) % 24).toString().padLeft(2, '0')}:00',
                temperature: 12,
                precipitationProbability: i == 20 ? 38 : 0,
                precipitationAmount: i == 20 ? amount : 0,
                description: '',
                iconUrl: '',
              ),
          ],
        );
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('it'),
            supportedLocales: const [Locale('it')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 310,
                  child: PrecipitationCard(weather: data),
                ),
              ),
            ),
          ),
        );
      }

      await show(0);
      expect(find.text('Nessuna precipitazione'), findsOneWidget);
      expect(find.text('38% domani alle 10:00'), findsOneWidget);
      expect(find.text('Nessun accumulo previsto'), findsOneWidget);
      await show(0.03);
      expect(find.text('0,03 mm'), findsOneWidget);
      await show(null);
      expect(find.text('Nessun accumulo previsto'), findsNothing);
      expect(find.text('Totale previsto'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('precipitazioni unite, inclusi zeri e dati parziali', (
    tester,
  ) async {
    Future<void> show(WeatherViewModel data) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PrecipitationCard(weather: data)),
      ),
    );
    await show(
      _weather.copyWith(precipitationProbability: 0, precipitationAmount: 0.0),
    );
    expect(find.byKey(const ValueKey('precipitation-card')), findsOneWidget);
    expect(find.text('No precipitation'), findsOneWidget);
    expect(find.textContaining('Partial forecast'), findsOneWidget);
    expect(find.textContaining('Forecast total'), findsNothing);
    expect(find.text('Possible precipitation'), findsOneWidget);
    await show(
      _weather.copyWith(
        hourlyForecast: const [],
        precipitationProbability: null,
        precipitationAmount: 0.02,
        precipitationUnit: 'in',
      ),
    );
    expect(find.text('0.02 in'), findsOneWidget);
    expect(find.textContaining('Peak chance'), findsNothing);
    await show(
      _weather.copyWith(
        precipitationProbability: null,
        precipitationAmount: null,
      ),
    );
    expect(find.byKey(const ValueKey('precipitation-current')), findsNothing);
    expect(find.text('Possible precipitation'), findsOneWidget);
  });

  testWidgets(
    'V6 scorre tra preferiti e lascia i gesti del grafico al grafico',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const second = SavedLocation(
        name: 'Milano',
        country: 'Italia',
        label: 'Milano, Lombardia, Italia',
        admin1: 'Lombardia',
        latitude: 45.46,
        longitude: 9.19,
        languageCode: 'it',
      );
      final favorites = _MemoryFavoriteCitiesRepository()
        ..cities = [_weather.savedLocation, second];
      final service = _SwipeWeatherService();
      addTearDown(service.dispose);
      await tester.pumpWidget(
        WeatherApp(
          weatherService: service,
          recentCitiesRepository: _MemoryRecentCitiesRepository(),
          favoriteCitiesRepository: favorites,
        ),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Roma');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('8 km/h'), findsOneWidget);
      expect(find.text('RAFFICHE'), findsNothing);
      await tester.tap(find.text('PREVISIONI'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final heading = find.text('ANDAMENTO ORARIO');
      final weekly = find.text('PROSSIMI 7 GIORNI');
      expect(
        tester.widget<Text>(heading).style,
        tester.widget<Text>(weekly).style,
      );
      expect(tester.getTopLeft(heading).dx, tester.getTopLeft(weekly).dx);
      expect(
        tester.getBottomLeft(heading).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const ValueKey('chart-metric'))).dy,
        ),
      );
      final plot = find.byKey(const ValueKey('forecast-plot'));
      final dates = MaterialLocalizations.of(tester.element(plot));
      expect(
        find.text('${dates.formatMediumDate(DateTime(2026, 8, 18))}\n10:00'),
        findsOneWidget,
      );
      expect(
        find.text('${dates.formatMediumDate(DateTime(2026, 8, 19))}\n00:00'),
        findsOneWidget,
      );
      await tester.ensureVisible(plot);
      await tester.pump();
      await tester.drag(plot, const Offset(120, 0));
      await tester.pump();
      expect(service.last, isNull);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('chart-reading'))).data,
        contains('00:00'),
      );
      await tester.drag(
        find.byKey(const ValueKey('weather-location-label')),
        const Offset(-200, 0),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(service.last?.stableKey, second.stableKey);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('le vignette indicano Recenti e Preferiti una sola volta', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final hints = _MemoryV5FeatureHintsRepository();
    final ready = ValueNotifier(true);
    final replay = ValueNotifier(0);
    addTearDown(ready.dispose);
    addTearDown(replay.dispose);
    final recent = _RegressionRecentRepository();
    final favorites = _MemoryFavoriteCitiesRepository()
      ..cities = [_weather.savedLocation];

    Widget app() => MaterialApp(
      home: WeatherScreen(
        weatherService: _ForecastWeatherService(),
        recentCitiesRepository: recent,
        favoriteCitiesRepository: favorites,
        v5FeatureHintsRepository: hints,
        featureHintsReady: ready,
        featureHintsReplay: replay,
        showContextHints: true,
        languageMode: AppLanguageMode.italian,
        onLanguageChanged: (_) {},
        onShowWhatsNew: () {},
      ),
    );

    await tester.pumpWidget(app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('v5-hint-recentCities')), findsOneWidget);
    expect(find.byKey(const ValueKey('manage-recent-cities')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byKey(const ValueKey('v5-hint-recentCities')), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('v5-hint-dismiss-recentCities')),
    );
    await tester.tap(
      find.byKey(const ValueKey('v5-hint-dismiss-recentCities')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const ValueKey('v5-hint-favoriteCities')),
      findsOneWidget,
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('v5-hint-dismiss-favoriteCities')),
    );
    await tester.tap(
      find.byKey(const ValueKey('v5-hint-dismiss-favoriteCities')),
    );
    await tester.pump();
    expect(hints.seen, {
      V5FeatureHint.recentCities,
      V5FeatureHint.favoriteCities,
    });

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app());
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('v5-hint-recentCities')), findsNothing);
    expect(find.byKey(const ValueKey('v5-hint-favoriteCities')), findsNothing);
    replay.value++;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('v5-hint-recentCities')), findsOneWidget);
  });

  testWidgets('Ieri oggi e domani non inventa la media mancante', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final startupHint = _MemoryStartupCityHintRepository()..seen = true;
    final weather = _weather.copyWith(
      todayMeanTemperature: 24.5,
      tomorrowMeanTemperature: 23.5,
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('it'),
        home: WeatherScreen(
          weatherService: _ForecastWeatherService(weather: weather),
          recentCitiesRepository: _MemoryRecentCitiesRepository(),
          favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
          startupCityHintRepository: startupHint,
          languageMode: AppLanguageMode.italian,
          onLanguageChanged: (_) {},
          onShowWhatsNew: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('v5-hint-todayTomorrow')), findsNothing);
    await tester.tap(
      find
          .descendant(
            of: find.byKey(const ValueKey('weather-view-selector')),
            matching: find.byType(Text),
          )
          .last,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const ValueKey('three-day-mean-comparison')),
      findsOneWidget,
    );
    expect(find.text('TOMORROW'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.byKey(const ValueKey('v5-hint-todayTomorrow')), findsNothing);
  });

  for (final language in ['it', 'en']) {
    testWidgets('V6 guida dopo V5 con zoom 200% $language', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final hints = _MemoryV5FeatureHintsRepository()
        ..seen.addAll(V5FeatureHint.values.where((h) => h.version == 'v5'));
      final ready = ValueNotifier(true);
      addTearDown(ready.dispose);
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(language),
          supportedLocales: const [Locale('it'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: WeatherScreen(
            weatherService: _ForecastWeatherService(),
            recentCitiesRepository: _MemoryRecentCitiesRepository(),
            favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
            startupCityHintRepository: _MemoryStartupCityHintRepository()
              ..seen = true,
            v5FeatureHintsRepository: hints,
            featureHintsReady: ready,
            showContextHints: true,
            languageMode: AppLanguageMode.system,
            onLanguageChanged: (_) {},
            onShowWhatsNew: () {},
          ),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
      }

      await settle();
      await tester.enterText(find.byType(TextField), 'Roma');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle();
      Future<void> dismiss(V5FeatureHint hint) async {
        final button = find.byKey(ValueKey('v6-hint-dismiss-${hint.name}'));
        expect(button, findsOneWidget);
        await tester.ensureVisible(button);
        await tester.pump();
        await tester.tap(button);
        await settle();
        expect(hints.seen, contains(hint));
        expect(button, findsNothing);
      }

      await dismiss(V5FeatureHint.dayBrief);
      await dismiss(V5FeatureHint.precipitation);
      final tabs = find.descendant(
        of: find.byKey(const ValueKey('weather-view-selector')),
        matching: find.byType(Text),
      );
      await tester.tap(tabs.last);
      await settle();
      await dismiss(V5FeatureHint.chart);
      await tester.tap(tabs.first);
      await settle();
      expect(find.byKey(const ValueKey('v6-hint-dayBrief')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('rimuove un solo recente lasciando gli altri', (tester) async {
    final recent = _RegressionRecentRepository()
      ..cities = [
        _weather.savedLocation,
        SavedLocation.legacy('Milano, Lombardia, Italia'),
      ];
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: recent,
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        weatherService: _ForecastWeatherService(),
      ),
    );
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('manage-recent-cities')),
    );
    await tester.tap(find.byKey(const ValueKey('manage-recent-cities')));
    await tester.pump();
    await tester.tap(
      find.byKey(ValueKey('remove-recent-${_weather.savedLocation.stableKey}')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('save-recent-order')));
    await tester.pump();
    expect(recent.cities.map((city) => city.label), [
      'Milano, Lombardia, Italia',
    ]);
  });

  testWidgets('riordina i Recenti e ne salva al massimo cinque', (
    tester,
  ) async {
    final recent = _RegressionRecentRepository()
      ..cities = [
        for (final name in [
          'Roma',
          'Milano',
          'Torino',
          'Bologna',
          'Firenze',
          'Napoli',
        ])
          SavedLocation.legacy('$name, Italia'),
      ];
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: recent,
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
      ),
    );
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('manage-recent-cities')),
    );
    await tester.tap(find.byKey(const ValueKey('manage-recent-cities')));
    await tester.pump();
    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    expect(list.itemCount, 5);
    list.onReorderItem!(0, 4);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('save-recent-order')));
    await tester.pump();
    expect(recent.cities.map((city) => city.name), [
      'Milano',
      'Torino',
      'Bologna',
      'Firenze',
      'Roma',
    ]);
    expect(recent.cities, hasLength(5));
  });

  testWidgets('salva il nuovo ordine dei preferiti', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final favorites = _MemoryFavoriteCitiesRepository()
      ..cities = [
        _weather.savedLocation,
        SavedLocation.legacy('Milano, Lombardia, Italia'),
      ];
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: favorites,
        weatherService: _ForecastWeatherService(),
      ),
    );
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('reorder-favorites')));
    await tester.tap(find.byKey(const ValueKey('reorder-favorites')));
    await tester.pump();
    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    list.onReorderItem!(0, 1);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('save-favorites-order')));
    await tester.pump();
    expect(favorites.cities.map((city) => city.name), ['Milano', 'Roma']);
  });

  testWidgets('mostra solo le tre medie giornaliere senza differenze', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final weather = _weather.copyWith(
      yesterdayMeanTemperature: 21.5,
      todayMeanTemperature: 22.6,
      tomorrowMeanTemperature: 23.7,
      todayPrecipitationProbability: 88,
    );
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        weatherService: _ForecastWeatherService(weather: weather),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.tap(find.text('Cerca'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('PREVISIONI'));
    await tester.tap(find.text('PREVISIONI'));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('three-day-mean-comparison')),
      findsOneWidget,
    );
    final comparison = tester.getRect(
      find.byKey(const ValueKey('three-day-mean-comparison')),
    );
    expect(comparison.width, greaterThan(320));
    expect(comparison.height, lessThan(150));
    expect(comparison.height, lessThan(comparison.width));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('three-day-mean-comparison')),
        matching: find.byIcon(Icons.info_outline_rounded),
      ),
      findsOneWidget,
    );
    expect(find.text('21,5 °C'), findsOneWidget);
    expect(find.text('22,6 °C'), findsOneWidget);
    expect(find.text('23,7 °C'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('three-day-mean-comparison')),
        matching: find.text('Temperatura media'),
      ),
      findsNWidgets(3),
    );
    expect(find.text('Stima del modello'), findsNothing);
    expect(find.text('Previsione'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('daily-mean-info')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const ValueKey('daily-mean-info-dialog')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('daily-mean-info-dialog')),
        matching: find.textContaining('Open-Meteo'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Chiudi'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('−1'), findsNothing);
    expect(find.textContaining('Prob.'), findsNothing);
  });

  testWidgets('senza scelta iniziale resta sulla ricerca', (tester) async {
    final startup = _MemoryStartupCityRepository();
    final service = _StartupWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: WeatherScreen(
          weatherService: service,
          recentCitiesRepository: _MemoryRecentCitiesRepository(),
          favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
          startupCityRepository: startup,
          languageMode: AppLanguageMode.italian,
          onLanguageChanged: (_) {},
          onShowWhatsNew: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(startup.city, isNull);
    expect(service.savedRequests, 0);
    expect(find.byKey(const ValueKey('current-weather-view')), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('la città di avvio si apre e può essere disattivata', (
    tester,
  ) async {
    final startup = _MemoryStartupCityRepository()
      ..city = _weather.savedLocation;
    final hint = _MemoryStartupCityHintRepository();
    final service = _StartupWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: WeatherScreen(
          weatherService: service,
          recentCitiesRepository: _MemoryRecentCitiesRepository(),
          favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
          startupCityRepository: startup,
          startupCityHintRepository: hint,
          showContextHints: true,
          languageMode: AppLanguageMode.italian,
          onLanguageChanged: (_) {},
          onShowWhatsNew: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(service.savedRequests, 1);
    expect(find.byKey(const ValueKey('current-weather-view')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('startup-city-hint-dialog')),
      findsNothing,
    );
    final toggle = find.byKey(const ValueKey('startup-city-toggle'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pump();
    expect(startup.city, isNull);
  });

  testWidgets('la vignetta spiega e imposta la città una sola volta', (
    tester,
  ) async {
    final startup = _MemoryStartupCityRepository();
    final hint = _MemoryStartupCityHintRepository();
    final service = _ForecastWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: WeatherScreen(
          weatherService: service,
          recentCitiesRepository: _MemoryRecentCitiesRepository(),
          favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
          startupCityRepository: startup,
          startupCityHintRepository: hint,
          showContextHints: true,
          languageMode: AppLanguageMode.italian,
          onLanguageChanged: (_) {},
          onShowWhatsNew: () {},
        ),
      ),
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('startup-city-hint-dialog')),
      findsNothing,
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.byKey(const ValueKey('startup-city-hint-dialog')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('startup-city-toggle')).hitTestable(),
      findsNothing,
    );
    final buttonBounds = tester.getRect(
      find.byKey(const ValueKey('startup-city-toggle')),
    );
    final hintBounds = tester.getRect(
      find.byKey(const ValueKey('startup-city-hint-dialog')),
    );
    expect(hintBounds.top, greaterThan(buttonBounds.bottom));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(
      find.byKey(const ValueKey('startup-city-hint-dialog')),
      findsOneWidget,
    );
    expect(startup.city, isNull);
    await tester.ensureVisible(
      find.byKey(const ValueKey('startup-city-hint-select')),
    );
    await tester.tap(find.byKey(const ValueKey('startup-city-hint-select')));
    await tester.pump();
    expect(startup.city?.stableKey, _weather.savedLocation.stableKey);
    expect(hint.seen, isTrue);
    expect(
      find.byKey(const ValueKey('startup-city-hint-dialog')),
      findsNothing,
    );
  });

  testWidgets('chiudere la vignetta non seleziona una città', (tester) async {
    final startup = _MemoryStartupCityRepository();
    final hint = _MemoryStartupCityHintRepository();
    final service = _ForecastWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: WeatherScreen(
          weatherService: service,
          recentCitiesRepository: _MemoryRecentCitiesRepository(),
          favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
          startupCityRepository: startup,
          startupCityHintRepository: hint,
          showContextHints: true,
          languageMode: AppLanguageMode.italian,
          onLanguageChanged: (_) {},
          onShowWhatsNew: () {},
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.byKey(const ValueKey('startup-city-hint-dialog')),
      findsOneWidget,
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('startup-city-hint-dismiss')),
    );
    await tester.tap(find.byKey(const ValueKey('startup-city-hint-dismiss')));
    await tester.pump();
    expect(hint.seen, isTrue);
    expect(startup.city, isNull);
    expect(
      find.byKey(const ValueKey('startup-city-hint-dialog')),
      findsNothing,
    );
  });

  for (final size in [const Size(320, 568), const Size(640, 360)]) {
    for (final english in [false, true]) {
      testWidgets('flussi V3 con font 2x su $size inglese=$english', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final service = _ForecastWeatherService(
          weather: _weather.copyWith(
            airQuality: const AirQualitySummary(
              europeanAqi: 32,
              usAqi: 70,
              pm25: 7.4,
              pm10: 15.2,
              uvIndex: 5.1,
              grassPollen: 12.5,
            ),
          ),
        );
        addTearDown(service.dispose);
        await tester.pumpWidget(
          WeatherApp(
            initialLanguageMode: english
                ? AppLanguageMode.english
                : AppLanguageMode.italian,
            weatherService: service,
            recentCitiesRepository: _MemoryRecentCitiesRepository(),
            favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
          ),
        );
        await tester.pump();
        await tester.ensureVisible(find.byType(TextField));
        await tester.enterText(find.byType(TextField), 'Roma');
        await tester.ensureVisible(find.text(english ? 'Search' : 'Cerca'));
        await tester.tap(find.text(english ? 'Search' : 'Cerca'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: 'Meteo attuale');
        for (final panel in ['air-quality', 'pollen']) {
          final open = find.byKey(ValueKey('$panel-details-button'));
          await tester.ensureVisible(open);
          await tester.tap(open);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull, reason: panel);
          final close = find.byKey(ValueKey('$panel-details-close'));
          expect(close.hitTestable(), findsOneWidget);
          await tester.tap(close);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
        }
        final forecast = find.text(english ? 'FORECAST' : 'PREVISIONI');
        await tester.ensureVisible(forecast);
        await tester.tap(forecast);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: 'Previsioni');
        await tester.ensureVisible(find.text('Mercoledì'));
        await tester.tap(find.text('Mercoledì'));
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: 'Dettagli');
        expect(
          find.byKey(const ValueKey('daily-details-page')),
          findsOneWidget,
        );
        final hourly = find.byKey(const ValueKey('daily-view-hourly'));
        await tester.scrollUntilVisible(
          hourly,
          180,
          scrollable: find
              .descendant(
                of: find.byKey(const ValueKey('daily-details-scroll')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.tap(hourly);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull, reason: 'Ore dei dettagli');
        expect(
          find.byKey(const ValueKey('daily-details-back')).hitTestable(),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
  for (final favorites in [false, true]) {
    testWidgets(
      '${favorites ? "Preferiti" : "Recenti"} disponibili prima della traduzione di rete',
      (tester) async {
        final service = _RegressionDeferredAllLocalization();
        addTearDown(service.dispose);
        final recent = _RegressionRecentRepository();
        final saved = _MemoryFavoriteCitiesRepository()
          ..cities = List.of(recent.cities);
        await tester.pumpWidget(
          WeatherApp(
            weatherService: service,
            recentCitiesRepository: favorites
                ? _MemoryRecentCitiesRepository()
                : recent,
            favoriteCitiesRepository: favorites
                ? saved
                : _MemoryFavoriteCitiesRepository(),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(service.pending.isCompleted, isFalse);
        expect(find.text('Milano, Lombardia, Italia'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        service.pending.complete(_localizedMilano);
        await tester.pump();
      },
    );
  }
  testWidgets(
    'una cancellazione dei recenti fallita ripristina le città e avvisa',
    (tester) async {
      final recent = _FailedClearRecentRepository();
      final service = _ForecastWeatherService();
      addTearDown(service.dispose);
      await tester.pumpWidget(
        WeatherApp(
          recentCitiesRepository: recent,
          favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
          weatherService: service,
        ),
      );
      await tester.pump();
      final clear = find.text('Cancella');
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      await tester.pump();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Roma, Lazio, Italia'), findsOneWidget);
      expect(recent.cities, hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  for (final page in ['details', 'favorites']) {
    testWidgets(
      'cambio lingua di sistema chiude la pagina $page nella vecchia lingua',
      (tester) async {
        tester.platformDispatcher.localesTestValue = const [Locale('it', 'IT')];
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final favorites = _MemoryFavoriteCitiesRepository()
          ..cities = [_weather.savedLocation];
        final service = _FavoritesOverviewWeatherService();
        addTearDown(service.dispose);
        await tester.pumpWidget(
          WeatherApp(
            initialLanguageMode: AppLanguageMode.system,
            recentCitiesRepository: _MemoryRecentCitiesRepository(),
            favoriteCitiesRepository: favorites,
            weatherService: service,
          ),
        );
        await tester.pump();
        if (page == 'details') {
          await tester.enterText(find.byType(TextField), 'Roma');
          await tester.tap(find.text('Cerca'));
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(find.text('PREVISIONI'));
          await tester.pump(const Duration(milliseconds: 300));
          await tester.ensureVisible(find.text('Mercoledì'));
          await tester.tap(find.text('Mercoledì'));
        } else {
          await tester.ensureVisible(
            find.byKey(const ValueKey('favorites-overview')),
          );
          await tester.tap(find.byKey(const ValueKey('favorites-overview')));
        }
        await tester.pump(const Duration(milliseconds: 400));
        tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byKey(const ValueKey('daily-details-page')), findsNothing);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Search').hitTestable(), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'widget usa la data del provider anche dopo un tick e cancella quella assente',
    (tester) async {
      final sent = <Map<dynamic, dynamic>>[];
      const channel = MethodChannel('weatherapp/widget');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        sent.add(call.arguments as Map<dynamic, dynamic>);
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final weather = _weather.copyWith(
        updatedAt: DateTime.utc(2026, 9, 12, 9, 0),
      );
      await const WeatherWidgetService().update(
        weather.copyWith(localNow: DateTime.utc(2026, 9, 13)),
      );
      expect(sent.single['updatedAtCompact'], '12/09/2026 09:00');
      expect(sent.single['weatherCode'], weather.weatherCode);
      expect(sent.single['city'], weather.city);
      await const WeatherWidgetService().update(
        weather.copyWith(updatedAt: null),
      );
      expect(sent.last['updatedAtCompact'], isNull);
    },
  );

  for (final size in [const Size(360, 640), const Size(640, 360)]) {
    testWidgets('panoramica preferiti leggibile con font 2x su $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final favorites = _MemoryFavoriteCitiesRepository()
        ..cities = [_weather.savedLocation];
      final service = _FavoritesOverviewWeatherService();
      addTearDown(service.dispose);
      await tester.pumpWidget(
        WeatherApp(
          recentCitiesRepository: _MemoryRecentCitiesRepository(),
          favoriteCitiesRepository: favorites,
          weatherService: service,
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('favorites-overview')),
      );
      await tester.tap(find.byKey(const ValueKey('favorites-overview')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final summary = find.byKey(
        ValueKey('favorite-summary-${_weather.savedLocation.stableKey}'),
      );
      final title = find.descendant(
        of: summary,
        matching: find.text(_weather.savedLocation.label),
      );
      expect(
        tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
        isFalse,
      );
      expect(find.text('Chiudi').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('Recenti tradotti deduplicati subito conservano le coordinate', (
    tester,
  ) async {
    final recent = _RegressionRecentRepository()
      ..cities = [
        const SavedLocation(
          name: 'Roma',
          country: 'Italy',
          countryCode: 'IT',
          latitude: 41.9,
          longitude: 12.5,
          label: 'Roma, Lazio, Italy',
          languageCode: 'en',
        ),
        const SavedLocation(
          sourceId: 3169070,
          name: 'Rome',
          country: 'Italy',
          countryCode: 'IT',
          latitude: 41.8919,
          longitude: 12.5113,
          label: 'Rome, Lazio, Italy',
          languageCode: 'en',
        ),
      ];
    final service = _SameCityLocalizationService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: recent,
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        weatherService: service,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Roma, Lazio, Italia'), findsOneWidget);
    expect(recent.cities, hasLength(1));
    expect(recent.cities.single.latitude, 41.9);
    expect(recent.cities.single.longitude, 12.5);
    expect(recent.cities.single.sourceId, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('a mezzanotte il riepilogo esclude i giorni ormai trascorsi', () {
    final service = WeatherService(now: () => DateTime.utc(2026, 8, 18, 22));
    addTearDown(service.dispose);
    final updated = service.refreshLiveFields(_weather);
    expect(updated.localNow.day, 19);
    expect(updated.dailyForecast.map((day) => day.date?.day), [20]);
    expect(
      updated.hourlyForecast.every((hour) => hour.localDateTime.hour > 0),
      isTrue,
    );
  });
  for (final now in [
    DateTime(2026, 8, 31, 23, 59),
    DateTime(2026, 12, 31, 23, 59),
    DateTime(2028, 2, 28, 23, 59),
    DateTime(2026, 10, 24, 23, 59),
  ]) {
    testWidgets('Vedi domani usa la data della città a fine $now', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final tomorrow = DateTime.utc(now.year, now.month, now.day + 1);
      final day = DailyForecast(
        date: tomorrow,
        dayLabel: 'Giorno successivo',
        dateLabel: '${tomorrow.day}/${tomorrow.month}/${tomorrow.year}',
        minimumTemperature: 20,
        maximumTemperature: 30,
        precipitationProbability: 10,
        description: 'Sereno',
        iconUrl: 'assets/weather_icons/day/113.png',
      );
      final weather = _weather.copyWith(
        localNow: now,
        hourlyForecast: [],
        // L'ordine del provider non decide quale giorno aprire.
        dailyForecast: [_weather.dailyForecast.first, day],
      );
      await tester.pumpWidget(
        WeatherApp(
          now: () => DateTime.utc(2030, 1, 1),
          recentCitiesRepository: _MemoryRecentCitiesRepository(),
          favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
          weatherService: _ForecastWeatherService(weather: weather),
        ),
      );
      await tester.enterText(find.byType(TextField), 'Roma');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('PREVISIONI'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.ensureVisible(find.byKey(const ValueKey('view-tomorrow')));
      await tester.tap(find.byKey(const ValueKey('view-tomorrow')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Giorno successivo, ${day.dateLabel}'), findsOneWidget);
      expect(find.byKey(const ValueKey('daily-forecast')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('daily-details-back')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.byKey(const ValueKey('forecast-weather-view')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('localizzazione tardiva conserva un Preferito appena aggiunto', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final favorites = _MemoryFavoriteCitiesRepository()
      ..cities = [SavedLocation.legacy('Milano, Lombardia, Italia')];
    final service = _RegressionLateLocalizationService();
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: favorites,
        weatherService: service,
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('favorite-toggle')));
    await tester.pump();
    expect(favorites.cities.first.name, 'Roma');
    service.pending.complete(_localizedMilano);
    await tester.pump();
    expect(favorites.cities.map((c) => c.name), ['Roma', 'Milano']);
    expect(find.byTooltip('Rimuovi dai preferiti'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('localizzazione tardiva non ripristina un Preferito rimosso', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final favorites = _MemoryFavoriteCitiesRepository()
      ..cities = [_weather.savedLocation];
    final service = _RegressionDeferredAllLocalization();
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: favorites,
        weatherService: service,
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // Anche prima del caricamento della lista, il repository resta autorevole.
    await tester.tap(find.byKey(const ValueKey('favorite-toggle')));
    await tester.pump();
    expect(favorites.cities, isEmpty);
    service.pending.complete(_weather.savedLocation);
    await tester.pump();
    expect(favorites.cities, isEmpty);
    expect(find.byTooltip('Aggiungi ai preferiti'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('localizzazione tardiva non ripristina Recenti cancellati', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final recent = _RegressionRecentRepository();
    final service = _RegressionLateLocalizationService();
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: recent,
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        weatherService: service,
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Cambia città'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final clear = find.text('Cancella');
    await tester.ensureVisible(clear);
    await tester.tap(clear);
    await tester.pump();
    expect(recent.cities, isEmpty);
    service.pending.complete(_localizedMilano);
    await tester.pump();
    expect(recent.cities, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  for (final minute in [0, 59]) {
    testWidgets('Vedi domani alle 23:$minute apre solo il dettaglio', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final weather = _weather.copyWith(
        localNow: DateTime(2026, 8, 18, 23, minute),
        hourlyForecast: [],
      );
      await tester.pumpWidget(
        WeatherApp(
          recentCitiesRepository: _MemoryRecentCitiesRepository(),
          favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
          weatherService: _ForecastWeatherService(weather: weather),
        ),
      );
      await tester.enterText(find.byType(TextField), 'Roma');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('PREVISIONI'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.ensureVisible(find.byKey(const ValueKey('view-tomorrow')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('view-tomorrow')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('daily-details-page')), findsOneWidget);
      expect(find.byKey(const ValueKey('daily-forecast')), findsNothing);
      expect(find.text('Mercoledì, 19 agosto'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets('Vedi domani non deve aprire dopodomani se domani manca', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final weather = _weather.copyWith(
      localNow: DateTime(2026, 8, 18, 23, 59),
      hourlyForecast: [],
      dailyForecast: [
        DailyForecast(
          date: DateTime(2026, 8, 20),
          dayLabel: 'Giovedì',
          dateLabel: '20 agosto',
          minimumTemperature: 20,
          maximumTemperature: 30,
          precipitationProbability: 10,
          description: 'Sereno',
          iconUrl: 'assets/weather_icons/day/113.png',
        ),
      ],
    );
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        weatherService: _ForecastWeatherService(weather: weather),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('PREVISIONI'));
    await tester.pump(const Duration(milliseconds: 400));
    final button = find.byKey(const ValueKey('view-tomorrow'));
    if (button.evaluate().isNotEmpty) {
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
    final wrongDay = find.text('Giovedì, 20 agosto').evaluate().isNotEmpty;
    await tester.pumpWidget(const SizedBox.shrink());
    expect(
      wrongDay,
      isFalse,
      reason: 'Vedi domani ha aperto il 20 agosto pur essendo il 18 agosto.',
    );
  });
  testWidgets('errore suggerimenti tardivo non cancella il meteo caricato', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _RegressionLateSuggestionService();
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        weatherService: service,
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('current-weather-view')), findsOneWidget);
    service.pending.completeError(const WeatherConnectionException());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final stillVisible = find
        .byKey(const ValueKey('current-weather-view'))
        .evaluate()
        .isNotEmpty;
    await tester.pumpWidget(const SizedBox.shrink());
    expect(
      stillVisible,
      isTrue,
      reason:
          'Un errore tardivo dei suggerimenti ha cancellato il meteo già caricato.',
    );
  });
  testWidgets('localizzazione tardiva non perde una città appena cercata', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _RegressionRecentRepository();
    final service = _RegressionLateLocalizationService();
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: repository,
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        weatherService: service,
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.cities.any((c) => c.name == 'Roma'), isTrue);
    service.pending.complete(
      const SavedLocation(
        sourceId: 3173435,
        name: 'Milano',
        country: 'Italia',
        countryCode: 'IT',
        timezoneId: 'Europe/Rome',
        latitude: 45.46,
        longitude: 9.19,
        label: 'Milano, Lombardia, Italia',
        languageCode: 'it',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final preserved = repository.cities.any((c) => c.name == 'Roma');
    await tester.pumpWidget(const SizedBox.shrink());
    expect(
      preserved,
      isTrue,
      reason:
          'La localizzazione della lista precedente ha sovrascritto la nuova ricerca.',
    );
  });
  testWidgets('mostra previsioni orarie, giornaliere e gestisce i preferiti', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final favorites = _MemoryFavoriteCitiesRepository();

    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: favorites,
        weatherService: _ForecastWeatherService(
          weather: _weather.copyWith(windGust: 14, apparentTemperature: 29),
        ),
      ),
    );

    expect(find.text('Seul'), findsOneWidget);
    expect(find.text('Seoul'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.tap(find.text('Cerca'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const ValueKey('weather-view-selector')), findsOneWidget);
    final locationTitle = tester.widget<Text>(
      find.byKey(const ValueKey('weather-location-label')),
    );
    expect(locationTitle.maxLines, isNull);
    expect(locationTitle.overflow, isNull);
    expect(find.text('ADESSO'), findsOneWidget);
    expect(find.text('PREVISIONI'), findsOneWidget);
    expect(find.byKey(const ValueKey('current-weather-view')), findsOneWidget);
    expect(find.text('INFORMAZIONI AGGIUNTIVE'), findsOneWidget);
    expect(find.text('TEMPERATURA PERCEPITA'), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text('INFORMAZIONI AGGIUNTIVE')).dy,
      lessThan(tester.getTopLeft(find.text('TEMPERATURA PERCEPITA')).dy),
    );
    expect(find.text('FUSO ORARIO'), findsOneWidget);
    expect(find.text('VENTO ATTUALE'), findsOneWidget);
    expect(find.text('8 km/h'), findsOneWidget);
    expect(find.text('Raffiche fino a 14 km/h'), findsOneWidget);
    expect(find.textContaining('34 km/h'), findsNothing);
    expect(find.text('RAFFICHE'), findsNothing);
    final left = tester.getTopLeft(find.text('FUSO ORARIO')).dx;
    expect(tester.getTopLeft(find.text('METEO AGGIORNATO')).dx, left);
    expect(tester.getTopLeft(find.text(_weather.updatedAtLabel)).dx, left);
    expect(find.text('Europe/Rome · UTC+02:00'), findsOneWidget);
    expect(find.text('TEMPERATURA E METEO ATTUALI'), findsOneWidget);
    expect(find.text('PROSSIME 24 ORE'), findsNothing);
    expect(find.byKey(const ValueKey('hourly-forecast')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('favorite-toggle')));
    await tester.pump();
    expect(favorites.cities.map((city) => city.label), ['Roma, Lazio, Italia']);
    expect(find.byTooltip('Rimuovi dai preferiti'), findsOneWidget);

    await tester.tap(find.text('PREVISIONI'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const ValueKey('current-weather-view')), findsNothing);
    expect(find.text('TEMPERATURA E METEO ATTUALI'), findsNothing);
    expect(find.text('PROSSIME 24 ORE'), findsOneWidget);
    expect(
      find.text('Ora locale della città · Previsione parziale'),
      findsOneWidget,
    );
    expect(find.text('PROSSIMA'), findsOneWidget);
    expect(find.text('Sereno'), findsWidgets);
    expect(find.text('Prevalentemente sereno'), findsOneWidget);
    final longDescriptionFinder = find.descendant(
      of: find.byKey(const ValueKey('hourly-card-2026-08-18T11:00:00.000')),
      matching: find.text('Prevalentemente sereno'),
    );
    final longHourlyDescription = tester.widget<Text>(longDescriptionFinder);
    expect(longHourlyDescription.maxLines, isNull);
    expect(longHourlyDescription.overflow, isNull);
    expect(
      find.byKey(const ValueKey('hourly-card-2026-08-19T00:00:00.000')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('hourly-forecast')), findsOneWidget);
    expect(find.byKey(const ValueKey('precipitation-timeline')), findsNothing);
    expect(find.text('PROSSIME 48 ORE'), findsNothing);
    expect(find.text('PROSSIMI 7 GIORNI'), findsOneWidget);
    expect(find.byKey(const ValueKey('daily-forecast')), findsOneWidget);
    expect(find.text('Mattina'), findsOneWidget);
    expect(find.text('Sera'), findsOneWidget);
    expect(find.text('06–12'), findsOneWidget);
    expect(find.text('18–24'), findsOneWidget);
    expect(find.text('Notte/mattina'), findsNothing);
    expect(find.text('Pomeriggio/sera'), findsNothing);
    expect(find.textContaining('possibil'), findsNothing);
    expect(find.text('max 10%'), findsOneWidget);
    expect(find.text('Oggi'), findsNothing);

    await tester.ensureVisible(find.text('Mercoledì'));
    await tester.pump();
    await tester.tap(find.text('Mercoledì'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('daily-details-page')), findsOneWidget);
    expect(find.byKey(const ValueKey('daily-details-back')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('daily-details-atmosphere')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('daily-details-background')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('daily-details-heading-card')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('daily-details-sky-band')), findsNothing);
    final location = tester.widget<Text>(
      find.byKey(const ValueKey('daily-details-location')),
    );
    expect(location.style?.fontSize, 15);
    expect(location.style?.fontWeight, FontWeight.w800);
    expect(location.style?.color, const Color(0xFFE5EEFF));
    expect(find.byKey(const ValueKey('daily-details-close')), findsNothing);
    expect(find.text('DETTAGLI GIORNALIERI'), findsNothing);
    expect(find.text('COME SARÀ LA GIORNATA'), findsOneWidget);
    expect(find.text('Mercoledì, 19 agosto'), findsOneWidget);
    expect(find.text('Temperatura percepita'), findsOneWidget);
    expect(find.text('Accumulo previsto'), findsOneWidget);
    expect(find.text('Velocità massima a 10 m'), findsOneWidget);
    expect(find.text('Picco breve massimo a 10 m'), findsOneWidget);
    expect(find.textContaining('Evento possibile'), findsNothing);
    expect(find.text('max 10%'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('daily-details-view-switcher')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('daily-summary-content')), findsOneWidget);
    expect(find.byKey(const ValueKey('daily-hourly-content')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('daily-view-hourly')));
    await tester.pump();
    final outgoingSummary = find.byKey(const ValueKey('daily-summary-content'));
    final incomingHourly = find.byKey(const ValueKey('daily-hourly-content'));
    expect(outgoingSummary, findsOneWidget);
    expect(incomingHourly, findsOneWidget);
    expect(
      (tester.getTopLeft(outgoingSummary).dy -
              tester.getTopLeft(incomingHourly).dy)
          .abs(),
      lessThan(.5),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('daily-summary-content')), findsNothing);
    expect(find.byKey(const ValueKey('daily-hourly-content')), findsOneWidget);
    expect(
      find.text('Dalla mezzanotte alla fine della giornata'),
      findsNothing,
    );
    await tester.drag(
      find.byKey(const ValueKey('daily-details-scroll')),
      const Offset(0, -1100),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const ValueKey('daily-hour-period-morning')),
      findsOneWidget,
    );
    final morningBackground = tester.widget<ColoredBox>(
      find.byKey(const ValueKey('daily-details-background')),
    );
    expect(morningBackground.color, const Color(0xFF58AFE3));

    final eveningPeriod = find.byKey(
      const ValueKey('daily-hour-period-evening'),
    );
    await tester.scrollUntilVisible(
      eveningPeriod,
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(eveningPeriod);
    await tester.pump(const Duration(milliseconds: 600));
    final eveningBackground = tester.widget<ColoredBox>(
      find.byKey(const ValueKey('daily-details-background')),
    );
    expect(eveningBackground.color, morningBackground.color);
    expect(
      find.byKey(const ValueKey('daily-hour-2026-08-19T18:00:00.000')),
      findsOneWidget,
    );

    final backButton = find.byKey(const ValueKey('daily-details-back'));
    final backPositionBeforeScroll = tester.getTopLeft(backButton);
    await tester.drag(
      find.byKey(const ValueKey('daily-details-scroll')),
      const Offset(0, -500),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(backButton, findsOneWidget);
    expect(tester.getTopLeft(backButton), backPositionBeforeScroll);

    await tester.tap(backButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('daily-details-page')), findsNothing);
    expect(find.byKey(const ValueKey('daily-forecast')), findsOneWidget);

    await tester.tap(find.text('ADESSO'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('current-weather-view')), findsOneWidget);
    expect(find.byKey(const ValueKey('hourly-forecast')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a fine giornata mostra la mezzanotte di domani', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final lateWeather = _weather.copyWith(
      localNow: DateTime(2026, 8, 18, 23, 30),
      hourlyForecast: [
        HourlyForecast(
          localDateTime: DateTime(2026, 8, 19),
          timeLabel: '00:00',
          windGust: 70,
          temperature: 24,
          precipitationProbability: 5,
          description: 'Sereno',
          iconUrl: 'assets/weather_icons/night/113.png',
        ),
      ],
    );

    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        weatherService: _ForecastWeatherService(weather: lateWeather),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.tap(find.text('Cerca'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('PREVISIONI'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const ValueKey('hourly-forecast')), findsOneWidget);
    expect(find.byKey(const ValueKey('hourly-forecast-empty')), findsNothing);
    expect(
      find.byKey(const ValueKey('hourly-card-2026-08-19T00:00:00.000')),
      findsOneWidget,
    );
    final reading = find.byKey(const ValueKey('chart-reading'));
    final date = MaterialLocalizations.of(
      tester.element(reading),
    ).formatMediumDate(DateTime(2026, 8, 19));
    expect(tester.widget<Text>(reading).data, contains('$date 00:00'));
    expect(find.text('$date\n00:00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('usa la posizione soltanto dopo il tocco esplicito', (
    tester,
  ) async {
    final service = _LocationWeatherService();
    final location = _FakeDeviceLocationRepository();
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        weatherService: service,
        deviceLocationRepository: location,
      ),
    );

    expect(location.requests, 0);
    await tester.tap(find.byKey(const ValueKey('use-current-location')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(location.requests, 1);
    expect(service.receivedLatitude, closeTo(41.8919, .0001));
    expect(
      find.byKey(const ValueKey('weather-location-label')),
      findsOneWidget,
    );
  });

  testWidgets('confronta i preferiti soltanto quando richiesto', (
    tester,
  ) async {
    final favorites = _MemoryFavoriteCitiesRepository()
      ..cities = [_weather.savedLocation];
    final service = _FavoritesOverviewWeatherService();
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: favorites,
        weatherService: service,
      ),
    );
    await tester.pump();

    expect(service.summaryRequests, 0);
    final favoritesLabelBottom = tester
        .getBottomLeft(find.text('PREFERITI', skipOffstage: false))
        .dy;
    final favoritesStripTop = tester
        .getTopLeft(find.byKey(const ValueKey('favorite-cities-strip')))
        .dy;
    expect(favoritesStripTop - favoritesLabelBottom, lessThanOrEqualTo(12));
    final favoriteChip = find.byKey(
      ValueKey('favorite-city-${_weather.savedLocation.stableKey}'),
    );
    expect(
      tester.getSize(favoriteChip).width,
      tester.getSize(find.byKey(const ValueKey('suggested-city-Roma'))).width,
    );
    final favoriteLabel = find.descendant(
      of: favoriteChip,
      matching: find.text(_weather.savedLocation.label),
    );
    expect(favoriteLabel, findsOneWidget);
    final favoriteLabelWidget = tester.widget<Text>(favoriteLabel);
    expect(
      tester.renderObject<RenderParagraph>(favoriteLabel).didExceedMaxLines,
      isFalse,
    );
    expect(favoriteLabelWidget.style?.fontSize, greaterThanOrEqualTo(11));
    await tester.tap(find.byKey(const ValueKey('favorites-overview')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(service.summaryRequests, 1);
    expect(find.text('Panoramica preferiti'), findsOneWidget);
    expect(find.text('28°C'), findsOneWidget);
    final summary = find.byKey(
      ValueKey('favorite-summary-${_weather.savedLocation.stableKey}'),
    );
    expect(
      find.descendant(of: summary, matching: find.text('Sereno')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: summary, matching: find.text('Sereno · 0%')),
      findsNothing,
    );
  });

  test('converte correttamente la visibilità imperiale in miglia', () {
    final imperialWeather = _weather.copyWith(
      visibility: 12000,
      visibilityUnit: 'm',
      temperatureUnit: '°F',
      windSpeedUnit: 'mph',
      precipitationUnit: 'in',
      snowfallUnit: 'in',
      precipitationProbability: 40,
    );

    expect(formatVisibilityValue(imperialWeather), '7.5 mi');
    expect(
      const AppStrings(Locale('it')).precipitationChance,
      'Probabilità precipitazioni',
    );
  });

  testWidgets('aggiorna il widget solo quando arrivano nuovi dati', (
    tester,
  ) async {
    final widgetRepository = _CountingWeatherWidgetRepository();
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        weatherService: _ForecastWeatherService(),
        weatherWidgetRepository: widgetRepository,
        currentWeatherRefreshTtl: const Duration(hours: 1),
        weatherRefreshTtl: const Duration(hours: 2),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.tap(find.text('Cerca'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(widgetRepository.updates, 1);

    await tester.pump(const Duration(seconds: 3));
    expect(widgetRepository.updates, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'ora ripetuta conserva etichette leggibili e chiavi UTC distinte',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final first = DateTime.utc(2027, 10, 31);
      final second = first.add(const Duration(hours: 1));
      final localHour = DateTime.utc(2027, 10, 31, 2);
      final weather = _weather.copyWith(
        localNow: DateTime.utc(2027, 10, 31, 1, 30),
        hourlyForecast: [
          for (final (instant, offset, temp) in [
            (first, '+02:00', 18),
            (second, '+01:00', 17),
          ])
            HourlyForecast(
              localDateTime: localHour,
              instant: instant,
              timeLabel: '02:00 UTC$offset',
              temperature: temp,
              precipitationProbability: 0,
              description: 'Sereno',
              iconUrl: 'assets/weather_icons/night/113.png',
            ),
        ],
      );
      final service = _ForecastWeatherService(weather: weather);
      addTearDown(service.dispose);
      await tester.pumpWidget(
        WeatherApp(
          weatherService: service,
          recentCitiesRepository: _MemoryRecentCitiesRepository(),
          favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        ),
      );
      await tester.enterText(find.byType(TextField), 'Roma');
      await tester.tap(find.text('Cerca'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('PREVISIONI'));
      await tester.pump(const Duration(milliseconds: 400));
      for (final offset in ['+02:00', '+01:00']) {
        final text = '02:00 UTC$offset';
        final label = find.descendant(
          of: find.byKey(const ValueKey('hourly-forecast')),
          matching: find.text(text),
        );
        expect(label, findsOneWidget);
        final paragraph = tester.renderObject<RenderParagraph>(label);
        expect(paragraph.didExceedMaxLines, isFalse);
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: text.length),
        );
        expect(
          boxes.every((box) => box.right <= paragraph.size.width + .5),
          isTrue,
          reason: 'La scheda deve mostrare l’intero offset $offset',
        );
      }
      expect(
        find.byKey(ValueKey('hourly-card-${first.toIso8601String()}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('hourly-card-${second.toIso8601String()}')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('meteo visibile durante AQI lento e risposta obsoleta ignorata', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _DelayedAirQualityService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        weatherService: service,
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
      ),
    );
    Future<void> openCity(String city) async {
      await tester.enterText(find.byType(TextField), city);
      await tester.tap(find.text('Cerca'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await openCity('Roma');
    expect(find.byKey(const ValueKey('current-weather-view')), findsOneWidget);
    expect(find.byKey(const ValueKey('air-quality-status')), findsOneWidget);
    expect(find.byKey(const ValueKey('air-quality-section')), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    expect(find.byKey(const ValueKey('current-weather-view')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await openCity('Milano');
    final locationTitle = find.byKey(const ValueKey('weather-location-label'));
    expect(
      tester.widget<Text>(locationTitle).data,
      'Milano, Lombardia, Italia',
    );
    expect(service.requests, hasLength(2));
    service.requests.first.complete(
      const AirQualityResult(
        AirQualityStatus.available,
        AirQualitySummary(europeanAqi: 80),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('air-quality-section')), findsNothing);
    expect(
      tester.widget<Text>(locationTitle).data,
      'Milano, Lombardia, Italia',
    );
    service.requests.last.complete(
      const AirQualityResult(
        AirQualityStatus.available,
        AirQualitySummary(europeanAqi: 0),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('air-quality-section')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('mostra qualità dell aria e pollini quando disponibili', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final weather = _weather.copyWith(
      pressure: 1014,
      windDirection: 180,
      airQuality: const AirQualitySummary(
        europeanAqi: 32,
        usAqi: 70,
        pm25: 7.4,
        pm10: 15.2,
        uvIndex: 5.1,
        grassPollen: 12.5,
        mugwortPollen: 0.5,
        updatedAtLabel: '18 agosto 2026, alle 10:00',
      ),
    );
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        weatherService: _ForecastWeatherService(weather: weather),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.tap(find.text('Cerca'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const ValueKey('air-quality-section')), findsOneWidget);
    expect(find.text('DIREZIONE VENTO'), findsNothing);
    expect(find.text('PRESSIONE'), findsNothing);
    expect(
      find.byKey(const ValueKey('air-quality-details-button')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('pollen-details-button')), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('air-quality-details-button')),
    );
    await tester.tap(find.byKey(const ValueKey('air-quality-details-button')));
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      find.byKey(const ValueKey('air-quality-details-dialog')),
      findsOneWidget,
    );
    expect(find.text('AQI europeo'), findsOneWidget);
    expect(find.text('32'), findsOneWidget);
    expect(find.text('Discreta'), findsWidgets);
    expect(find.text('7.4 µg/m³'), findsOneWidget);
    expect(
      find.text('Dati riferiti a 18 agosto 2026, alle 10:00'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('air-quality-details-close')));
    await tester.pump(const Duration(milliseconds: 350));

    await tester.ensureVisible(
      find.byKey(const ValueKey('pollen-details-button')),
    );
    await tester.tap(find.byKey(const ValueKey('pollen-details-button')));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('pollen-details-dialog')), findsOneWidget);
    expect(find.text('12.5 grani/m³'), findsOneWidget);
    expect(find.text('0.5 grani/m³'), findsOneWidget);
    expect(find.byKey(const ValueKey('pollen-details-close')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lo sfondo continua ad animarsi durante lo scorrimento', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        weatherService: _ForecastWeatherService(),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.tap(find.text('Cerca'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final scroll = find.byKey(const ValueKey('weather-details-scroll-current'));
    expect(scroll, findsOneWidget);
    expect(
      tester
          .widget<TickerMode>(
            find.byKey(const ValueKey('scene-animation-ticker-mode')),
          )
          .enabled,
      isTrue,
    );

    final gesture = await tester.startGesture(tester.getCenter(scroll));
    await gesture.moveBy(const Offset(0, -320));
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      tester
          .widget<TickerMode>(
            find.byKey(const ValueKey('scene-animation-ticker-mode')),
          )
          .enabled,
      isTrue,
    );
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
  });

  testWidgets('la descrizione oraria lunga resta completa con testo grande', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        weatherService: _ForecastWeatherService(),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.tap(find.text('Cerca'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('PREVISIONI'));
    await tester.pump(const Duration(milliseconds: 300));

    final description = find.descendant(
      of: find.byKey(const ValueKey('hourly-card-2026-08-18T11:00:00.000')),
      matching: find.text('Prevalentemente sereno'),
    );
    expect(description, findsOneWidget);
    final text = tester.widget<Text>(description);
    expect(text.maxLines, isNull);
    expect(text.overflow, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('le schede mattina e sera non vanno in overflow su telefono', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        favoriteCitiesRepository: _MemoryFavoriteCitiesRepository(),
        weatherService: _ForecastWeatherService(),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.tap(find.text('Cerca'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('PREVISIONI'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Mattina'), findsOneWidget);
    expect(find.text('Sera'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Mercoledì'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('Mercoledì'));
    await tester.pump();
    await tester.tap(find.text('Mercoledì'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('daily-details-page')), findsOneWidget);
    expect(tester.takeException(), isNull);

    final dailyDetailsScrollable = find.descendant(
      of: find.byKey(const ValueKey('daily-details-scroll')),
      matching: find.byType(Scrollable),
    );
    expect(dailyDetailsScrollable, findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('daily-view-hourly')),
      180,
      scrollable: dailyDetailsScrollable,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('daily-view-hourly')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('daily-hour-period-night')),
      140,
      scrollable: dailyDetailsScrollable,
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const ValueKey('daily-hour-period-night')));
    await tester.pump(const Duration(milliseconds: 300));

    final hourlyDetail = find.byKey(
      const ValueKey('daily-hour-2026-08-19T01:00:00.000'),
    );
    await tester.scrollUntilVisible(
      hourlyDetail,
      250,
      scrollable: dailyDetailsScrollable,
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(hourlyDetail, findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('daily-details-page')), findsNothing);
    expect(find.byKey(const ValueKey('daily-forecast')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _FailedClearRecentRepository extends _MemoryRecentCitiesRepository {
  List<SavedLocation> cities = [_weather.savedLocation];
  @override
  Future<List<SavedLocation>> load() async => List.of(cities);
  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> values) async =>
      cities = List.of(values);
  @override
  Future<void> clear() async => throw StateError('Storage unavailable');
}

class _MemoryRecentCitiesRepository implements RecentCitiesRepository {
  @override
  Future<void> clear() async {}

  @override
  Future<List<SavedLocation>> load() async => [];

  @override
  Future<List<SavedLocation>> remember(SavedLocation city) async => [city];

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> cities) async =>
      List.of(cities);
}

class _MemoryFavoriteCitiesRepository implements FavoriteCitiesRepository {
  List<SavedLocation> cities = [];

  @override
  Future<List<SavedLocation>> load() async => List.of(cities);

  @override
  Future<List<SavedLocation>> toggle(SavedLocation city) async {
    cities = cities.any((value) => value.stableKey == city.stableKey)
        ? cities.where((value) => value.stableKey != city.stableKey).toList()
        : [city, ...cities];
    return List.of(cities);
  }

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> values) async {
    cities = List.of(values);
    return List.of(cities);
  }
}

class _ForecastWeatherService extends WeatherService {
  _ForecastWeatherService({WeatherViewModel? weather})
    : weather = weather ?? _weather;

  final WeatherViewModel weather;

  @override
  Future<WeatherViewModel> getWeather(String city) async => weather;

  @override
  WeatherViewModel refreshLiveFields(WeatherViewModel weather) => weather;

  @override
  double celestialOrbTop(WeatherViewModel weather) => .2;
}

class _DelayedAirQualityService extends _ForecastWeatherService {
  final requests = <Completer<AirQualityResult>>[];

  @override
  Future<WeatherViewModel> getWeather(String city) async => city == 'Milano'
      ? _forecastWeatherFor(
          const SavedLocation(
            sourceId: 3173435,
            name: 'Milano',
            country: 'Italia',
            countryCode: 'IT',
            admin1: 'Lombardia',
            latitude: 45.46,
            longitude: 9.19,
            label: 'Milano, Lombardia, Italia',
            languageCode: 'it',
          ),
        )
      : weather;

  @override
  bool canLoadAirQuality(SavedLocation location) => true;

  @override
  Future<AirQualityResult> getAirQualityForSavedLocation(
    SavedLocation location,
  ) {
    final request = Completer<AirQualityResult>();
    requests.add(request);
    return request.future;
  }
}

class _SwipeWeatherService extends _ForecastWeatherService {
  SavedLocation? last;
  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(
    SavedLocation location,
  ) async {
    last = location;
    return weather;
  }
}

class _StartupWeatherService extends _ForecastWeatherService {
  int savedRequests = 0;

  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(
    SavedLocation location,
  ) async {
    savedRequests++;
    return weather;
  }
}

class _MemoryStartupCityRepository implements StartupCityRepository {
  SavedLocation? city;

  @override
  Future<SavedLocation?> load() async => city;

  @override
  Future<void> save(SavedLocation location) async {
    city = location;
  }

  @override
  Future<void> clear() async {
    city = null;
  }
}

class _MemoryStartupCityHintRepository implements StartupCityHintRepository {
  bool seen = false;

  @override
  Future<bool> hasSeenHint() async => seen;

  @override
  Future<void> markHintSeen() async {
    seen = true;
  }
}

class _MemoryV5FeatureHintsRepository implements V5FeatureHintsRepository {
  final Set<V5FeatureHint> seen = {};

  @override
  Future<bool> hasSeen(V5FeatureHint hint) async => seen.contains(hint);

  @override
  Future<void> markSeen(V5FeatureHint hint) async {
    seen.add(hint);
  }
}

class _LocationWeatherService extends _ForecastWeatherService {
  double? receivedLatitude;

  @override
  Future<WeatherViewModel> getWeatherForCoordinates({
    required double latitude,
    required double longitude,
    required String name,
    String country = '',
    String? countryCode,
    String? admin1,
    String? admin2,
  }) async {
    receivedLatitude = latitude;
    return weather;
  }
}

class _FavoritesOverviewWeatherService extends _ForecastWeatherService {
  int summaryRequests = 0;

  @override
  Future<WeatherViewModel> getWeatherSummaryForSavedLocation(
    SavedLocation location,
  ) async {
    summaryRequests++;
    return weather;
  }
}

class _FakeDeviceLocationRepository implements DeviceLocationRepository {
  int requests = 0;

  @override
  Future<DeviceLocation> getCurrentLocation() async {
    requests++;
    return const DeviceLocation(
      latitude: 41.8919,
      longitude: 12.5113,
      name: 'Roma',
      country: 'Italia',
      countryCode: 'IT',
      admin1: 'Lazio',
    );
  }
}

class _CountingWeatherWidgetRepository implements WeatherWidgetRepository {
  int updates = 0;

  @override
  Future<void> update(WeatherViewModel weather) async {
    updates++;
  }
}

final _weather = _forecastWeatherFor();

WeatherViewModel _forecastWeatherFor([SavedLocation? location]) =>
    WeatherViewModel(
      city: location?.name ?? 'Roma',
      country: 'Italia',
      locationLabel: location?.label ?? 'Roma, Lazio, Italia',
      savedLocation:
          location ??
          const SavedLocation(
            sourceId: 3169070,
            name: 'Roma',
            country: 'Italia',
            admin1: 'Lazio',
            countryCode: 'IT',
            latitude: 41.8919,
            longitude: 12.5113,
            label: 'Roma, Lazio, Italia',
            languageCode: 'it',
          ),
      temperature: 28,
      windSpeed: 8,
      humidity: 55,
      cloudCover: 10,
      description: 'Sereno',
      iconUrl: 'assets/weather_icons/day/113.png',
      theme: WeatherTheme.sunny,
      weatherCode: 0,
      utcOffsetSeconds: 7200,
      isDaylight: true,
      sunRise: null,
      sunSet: null,
      moonRise: null,
      moonSet: null,
      sunRiseLabel: '06:20',
      sunSetLabel: '20:05',
      moonRiseLabel: '12:40',
      moonSetLabel: '22:30',
      localNow: DateTime(2026, 8, 18, 10, 20),
      localDateTime: '18 agosto 2026, 10:20:00',
      updatedAtLabel: '18 agosto 2026, alle 10:15',
      timezoneLabel: 'Europe/Rome · UTC+02:00',
      hourlyForecast: [
        HourlyForecast(
          localDateTime: DateTime(2026, 8, 18, 10),
          timeLabel: '10:00',
          windGust: 34,
          temperature: 28,
          precipitationProbability: 5,
          description: 'Sereno',
          iconUrl: 'assets/weather_icons/day/113.png',
        ),
        HourlyForecast(
          localDateTime: DateTime(2026, 8, 18, 11),
          timeLabel: '11:00',
          temperature: 29,
          precipitationProbability: 10,
          description: 'Prevalentemente sereno',
          iconUrl: 'assets/weather_icons/day/116.png',
        ),
        HourlyForecast(
          localDateTime: DateTime(2026, 8, 19),
          timeLabel: '00:00',
          windGust: 70,
          temperature: 24,
          precipitationProbability: 5,
          description: 'Sereno',
          iconUrl: 'assets/weather_icons/night/113.png',
        ),
      ],
      dailyForecast: [
        DailyForecast(
          dayLabel: 'Mercoledì',
          date: DateTime(2026, 8, 19),
          dateLabel: '19 agosto',
          minimumTemperature: 20,
          maximumTemperature: 31,
          precipitationProbability: 10,
          description: 'Sereno',
          iconUrl: 'assets/weather_icons/day/113.png',
          minimumApparentTemperature: 20,
          maximumApparentTemperature: 32,
          precipitationAmount: 0.2,
          rainAmount: 0.2,
          showersAmount: 0,
          snowfallAmount: 0,
          maximumWindSpeed: 18,
          maximumWindGust: 29,
          uvIndex: 6.5,
          sunriseLabel: '06:20',
          sunsetLabel: '20:05',
          morningForecast: const DailyPeriodForecast(
            label: 'Mattina',
            timeRangeLabel: '06–12',
            minimumTemperature: 20,
            maximumTemperature: 27,
            precipitationProbability: 10,
            description: 'Sereno',
            iconUrl: 'assets/weather_icons/day/113.png',
          ),
          eveningForecast: const DailyPeriodForecast(
            label: 'Sera',
            timeRangeLabel: '18–24',
            minimumTemperature: 24,
            maximumTemperature: 31,
            precipitationProbability: 5,
            description: 'Parzialmente nuvoloso',
            iconUrl: 'assets/weather_icons/night/116.png',
          ),
          hourlyForecast: [
            HourlyForecast(
              localDateTime: DateTime(2026, 8, 19),
              timeLabel: '00:00',
              temperature: 28,
              apparentTemperature: 29,
              humidity: 55,
              cloudCover: 10,
              windSpeed: 8,
              windGust: 14,
              precipitationProbability: 5,
              precipitationAmount: 0,
              description: 'Sereno',
              iconUrl: 'assets/weather_icons/day/113.png',
            ),
            HourlyForecast(
              localDateTime: DateTime(2026, 8, 19, 1),
              timeLabel: '01:00',
              temperature: 29,
              apparentTemperature: 30,
              humidity: 52,
              cloudCover: 20,
              windSpeed: 9,
              windGust: 16,
              precipitationProbability: 10,
              precipitationAmount: 0.2,
              description: 'Parzialmente nuvoloso',
              iconUrl: 'assets/weather_icons/day/116.png',
            ),
            HourlyForecast(
              localDateTime: DateTime(2026, 8, 19, 6),
              timeLabel: '06:00',
              temperature: 21,
              apparentTemperature: 22,
              humidity: 67,
              cloudCover: 22,
              windSpeed: 7,
              windGust: 12,
              precipitationProbability: 5,
              precipitationAmount: 0,
              description: 'Sereno',
              iconUrl: 'assets/weather_icons/day/113.png',
            ),
            HourlyForecast(
              localDateTime: DateTime(2026, 8, 19, 18),
              timeLabel: '18:00',
              temperature: 27,
              apparentTemperature: 28,
              humidity: 60,
              cloudCover: 36,
              windSpeed: 9,
              windGust: 15,
              precipitationProbability: 10,
              precipitationAmount: 0,
              description: 'Parzialmente nuvoloso',
              iconUrl: 'assets/weather_icons/night/116.png',
            ),
          ],
        ),
        DailyForecast(
          dayLabel: 'Giovedì',
          date: DateTime(2026, 8, 20),
          dateLabel: '20 agosto',
          minimumTemperature: 19,
          maximumTemperature: 29,
          precipitationProbability: 35,
          description: 'Pioggia',
          iconUrl: 'assets/weather_icons/day/302.png',
        ),
      ],
    );

class _RegressionLateSuggestionService extends _ForecastWeatherService {
  final pending = Completer<List<CitySuggestion>>();
  @override
  Future<List<CitySuggestion>> searchCities(String query) => pending.future;
}

const _localizedMilano = SavedLocation(
  sourceId: 3173435,
  name: 'Milano',
  country: 'Italia',
  countryCode: 'IT',
  timezoneId: 'Europe/Rome',
  latitude: 45.46,
  longitude: 9.19,
  label: 'Milano, Lombardia, Italia',
  languageCode: 'it',
);

class _RegressionDeferredAllLocalization extends _ForecastWeatherService {
  final pending = Completer<SavedLocation>();
  @override
  Future<SavedLocation> localizeSavedLocation(SavedLocation location) =>
      pending.future;
}

class _RegressionLateLocalizationService extends _ForecastWeatherService {
  final pending = Completer<SavedLocation>();
  @override
  Future<List<CitySuggestion>> searchCities(String query) async => [];
  @override
  Future<SavedLocation> localizeSavedLocation(SavedLocation location) =>
      location.name == 'Milano' ? pending.future : Future.value(location);
}

class _RegressionRecentRepository implements RecentCitiesRepository {
  List<SavedLocation> cities = [
    SavedLocation.legacy('Milano, Lombardia, Italia'),
  ];
  @override
  Future<List<SavedLocation>> load() async => List.of(cities);
  @override
  Future<List<SavedLocation>> remember(SavedLocation city) async {
    cities = [city, ...cities.where((c) => c.stableKey != city.stableKey)];
    return List.of(cities);
  }

  @override
  Future<void> clear() async {
    cities = [];
  }

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> values) async {
    cities = List.of(values);
    return List.of(cities);
  }
}

class _SameCityLocalizationService extends _ForecastWeatherService {
  @override
  Future<SavedLocation> localizeSavedLocation(SavedLocation location) async =>
      SavedLocation(
        sourceId: location.sourceId,
        name: 'Roma',
        country: 'Italia',
        countryCode: 'IT',
        admin1: 'Lazio',
        timezoneId: 'Europe/Rome',
        latitude: location.latitude,
        longitude: location.longitude,
        label: 'Roma, Lazio, Italia',
        languageCode: 'it',
      );
}
