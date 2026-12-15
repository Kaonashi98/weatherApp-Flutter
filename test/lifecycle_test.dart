import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/main.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/recent_cities_store.dart';
import 'package:weather_app_flutter/services/weather_service.dart';

import 'italian_phone.dart';

void main() {
  useItalianPhone();
  for (final phase in ['current', 'full']) {
    testWidgets(
      'refresh obsoleto $phase non blocca gli aggiornamenti della nuova ricerca',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final service = _SessionRefreshService(phase);
        addTearDown(service.dispose);
        await tester.pumpWidget(
          WeatherApp(
            weatherService: service,
            recentCitiesRepository: _MemoryRecentCitiesRepository(),
            currentWeatherRefreshTtl: phase == 'current'
                ? const Duration(seconds: 2)
                : const Duration(hours: 1),
            weatherRefreshTtl: phase == 'full'
                ? const Duration(seconds: 2)
                : const Duration(hours: 2),
          ),
        );
        await tester.enterText(find.byType(TextField), 'Roma');
        await tester.tap(find.text('Cerca'));
        await tester.pump(const Duration(seconds: 2));
        expect(service.pending, hasLength(1));
        await tester.tap(find.text('Cambia città'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.enterText(find.byType(TextField), 'Milano');
        await tester.tap(find.text('Cerca'));
        await tester.pump(const Duration(seconds: 2));
        final callsWhileOldPending = service.pending.length;
        service.pending.first.complete(_sample);
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        expect(callsWhileOldPending, 2);
        expect(
          service.pending,
          hasLength(2),
          reason:
              'la fine della prima richiesta non deve cancellare la seconda',
        );
        service.pending.last.complete(_sample);
        await tester.pump();
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'un aggiornamento manuale annullato non mostra errori sulla nuova ricerca',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _SessionRefreshService('full');
      addTearDown(service.dispose);
      await tester.pumpWidget(
        WeatherApp(
          weatherService: service,
          recentCitiesRepository: _MemoryRecentCitiesRepository(),
        ),
      );
      await tester.enterText(find.byType(TextField), 'Roma');
      await tester.tap(find.text('Cerca'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('refresh-weather-button')));
      await tester.pump();
      await tester.tap(find.text('Cambia città'));
      await tester.pump(const Duration(milliseconds: 300));
      service.pending.single.completeError(const WeatherConnectionException());
      await tester.pump();
      expect(find.byType(SnackBar), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'refresh corrente a cavallo di mezzanotte aggiorna anche le previsioni',
    (tester) async {
      final service = _CurrentRolloverWeatherService();
      addTearDown(service.dispose);
      await tester.pumpWidget(
        WeatherApp(
          recentCitiesRepository: _MemoryRecentCitiesRepository(),
          weatherService: service,
          now: () => service.localTime,
          currentWeatherRefreshTtl: const Duration(seconds: 2),
        ),
      );
      await tester.enterText(find.byType(TextField), 'Roma');
      await tester.tap(find.text('Cerca'));
      await tester.pump(const Duration(seconds: 2));
      expect(service.currentSavedLocationRefreshCount, 1);
      service.localTime = DateTime.utc(2026, 9, 12, 0, 1);
      service.current.complete(_sample.copyWith(localNow: service.localTime));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(service.savedLocationRefreshCount, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final resume in [false, true]) {
    for (final fails in [false, true]) {
      testWidgets(
        'cambio data locale aggiorna tutto (ripresa: $resume, errore: $fails)',
        (tester) async {
          final service = _RolloverWeatherService(fails: fails);
          addTearDown(service.dispose);
          await tester.pumpWidget(
            WeatherApp(
              recentCitiesRepository: _MemoryRecentCitiesRepository(),
              weatherService: service,
              now: () => service.localTime,
            ),
          );
          await tester.enterText(find.byType(TextField), 'Roma');
          await tester.tap(find.text('Cerca'));
          await tester.pump(const Duration(milliseconds: 400));
          expect(service.savedLocationRefreshCount, 0);
          if (resume) {
            await _changeLifecycle(tester, const [
              AppLifecycleState.inactive,
              AppLifecycleState.hidden,
              AppLifecycleState.paused,
            ]);
          }
          service.localTime = DateTime.utc(2026, 9, 12, 0, 1);
          if (resume) {
            await _changeLifecycle(tester, const [
              AppLifecycleState.hidden,
              AppLifecycleState.inactive,
              AppLifecycleState.resumed,
            ]);
          }
          await tester.pump(const Duration(seconds: 2));
          await tester.pump();
          expect(service.savedLocationRefreshCount, 1);
          await tester.pump(const Duration(seconds: 10));
          expect(
            service.savedLocationRefreshCount,
            1,
            reason: 'un errore non deve generare una richiesta a ogni secondo',
          );
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }

  for (final phase in ['initial', 'current', 'full']) {
    for (final fails in [false, true]) {
      if (phase == 'current' && !fails) continue;
      testWidgets(
        '$phase concluso in background (errore: $fails) lascia i timer spenti',
        (tester) async {
          final service = _DeferredPhaseWeatherService(phase);
          addTearDown(service.dispose);
          await tester.pumpWidget(
            WeatherApp(
              recentCitiesRepository: _MemoryRecentCitiesRepository(),
              weatherService: service,
              currentWeatherRefreshTtl: phase == 'current'
                  ? const Duration(seconds: 1)
                  : const Duration(hours: 1),
              weatherRefreshTtl: phase == 'full'
                  ? const Duration(seconds: 1)
                  : const Duration(hours: 2),
            ),
          );
          await tester.enterText(find.byType(TextField), 'Roma');
          await tester.testTextInput.receiveAction(TextInputAction.search);
          await tester.pump();
          await tester.pump(const Duration(seconds: 2));
          expect(service.deferredCalls, 1);
          await _changeLifecycle(tester, const [
            AppLifecycleState.inactive,
            AppLifecycleState.hidden,
            AppLifecycleState.paused,
          ]);
          if (fails) {
            service.pending.completeError(const WeatherConnectionException());
          } else {
            service.pending.complete(_sample);
          }
          await tester.pump();
          final ticks = service.refreshCount;
          await tester.pump(const Duration(minutes: 3));
          await tester.pump(const Duration(minutes: 3));
          expect(service.refreshCount, ticks);
          expect(service.deferredCalls, 1);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }
  testWidgets('refresh in volo non riattiva timer in background', (
    tester,
  ) async {
    final service = _RegressionDelayedService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        weatherService: service,
        currentWeatherRefreshTtl: const Duration(seconds: 1),
        weatherRefreshTtl: const Duration(hours: 1),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.tap(find.text('Cerca'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 1));
    expect(service.currentSavedLocationRefreshCount, 1);
    await _changeLifecycle(tester, const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    service.pending.complete(_sample);
    await tester.pump();
    final before = service.refreshCount;
    await tester.pump(const Duration(seconds: 5));
    final after = service.refreshCount;
    final networkCalls = service.currentSavedLocationRefreshCount;
    await tester.pumpWidget(const SizedBox.shrink());
    expect(
      after,
      before,
      reason:
          'Un refresh concluso dopo il passaggio in background ha riavviato orologio e richieste. Chiamate rete: $networkCalls',
    );
  });
  testWidgets('l\'orologio si ferma in background e riprende al ritorno', (
    tester,
  ) async {
    final service = _CountingWeatherService();
    addTearDown(service.dispose);

    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        weatherService: service,
      ),
    );

    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Cerca'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Roma, Lazio, Italia'), findsWidgets);

    await tester.pump(const Duration(seconds: 3));
    final ticksWhileVisible = service.refreshCount;
    expect(ticksWhileVisible, greaterThan(0));

    // Sequenza reale con cui Android manda l'app in background.
    await _changeLifecycle(tester, const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    await tester.pump(const Duration(seconds: 5));
    expect(
      service.refreshCount,
      ticksWhileVisible,
      reason: 'l\'orologio ha continuato a girare con l\'app in background',
    );

    // Sequenza reale del ritorno in primo piano.
    await _changeLifecycle(tester, const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await tester.pump(const Duration(seconds: 2));
    expect(
      service.refreshCount,
      greaterThan(ticksWhileVisible),
      reason: 'l\'orologio non è ripartito al ritorno in primo piano',
    );

    // Evita che il timer resti attivo oltre la fine del test.
    await _changeLifecycle(tester, const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
  });

  testWidgets(
    'sul telefono il ritorno di sistema riporta alla ricerca invece di uscire',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final service = _CountingWeatherService();
      addTearDown(service.dispose);

      await tester.pumpWidget(
        WeatherApp(
          recentCitiesRepository: _MemoryRecentCitiesRepository(),
          weatherService: service,
        ),
      );

      await tester.enterText(find.byType(TextField), 'Roma');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Cerca'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Cambia città'), findsOneWidget);

      await _simulateSystemBack();
      await tester.pumpAndSettle();

      expect(
        find.text('Cambia città'),
        findsNothing,
        reason: 'il pannello meteo è rimasto aperto',
      );
      expect(find.text('CITTÀ SUGGERITE'), findsOneWidget);
    },
  );

  testWidgets('non chiude il servizio meteo ricevuto dall\'esterno', (
    tester,
  ) async {
    final service = _CountingWeatherService();
    addTearDown(service.dispose);

    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        weatherService: service,
      ),
    );
    await tester.pumpWidget(const SizedBox());

    expect(service.disposed, isFalse);
  });

  testWidgets('mantiene i dati e segnala un refresh automatico fallito', (
    tester,
  ) async {
    final service = _FailingRefreshWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        weatherService: service,
        weatherRefreshTtl: const Duration(seconds: 1),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Cerca'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Roma, Lazio, Italia'), findsWidgets);

    await tester.pump(const Duration(seconds: 2));

    expect(service.savedLocationRefreshCount, 1);
    expect(find.text('Roma, Lazio, Italia'), findsWidgets);
    expect(find.byKey(const ValueKey('stale-weather-notice')), findsOneWidget);
  });

  testWidgets('al rientro pianifica soltanto il TTL residuo', (tester) async {
    var now = DateTime(2026, 8, 24, 10);
    final service = _SuccessfulRefreshWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        weatherService: service,
        now: () => now,
        weatherRefreshTtl: const Duration(seconds: 10),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Cerca'));
    await tester.pump(const Duration(milliseconds: 400));
    await _changeLifecycle(tester, const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    now = now.add(const Duration(seconds: 9));
    await _changeLifecycle(tester, const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);

    await tester.pump(const Duration(seconds: 2));

    expect(service.savedLocationRefreshCount, 1);
  });

  testWidgets('aggiorna il meteo attuale ogni minuto senza riscaricare tutto', (
    tester,
  ) async {
    final service = _CountingWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        weatherService: service,
        currentWeatherRefreshTtl: const Duration(seconds: 1),
        weatherRefreshTtl: const Duration(hours: 1),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Cerca'));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump();

    expect(service.currentSavedLocationRefreshCount, 1);
    expect(service.savedLocationRefreshCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('se il refresh corrente fallisce segnala i dati non recenti', (
    tester,
  ) async {
    final service = _FailingCurrentRefreshWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        weatherService: service,
        currentWeatherRefreshTtl: const Duration(seconds: 1),
        weatherRefreshTtl: const Duration(hours: 1),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Cerca'));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump();

    expect(service.currentSavedLocationRefreshCount, 1);
    expect(find.byKey(const ValueKey('stale-weather-notice')), findsOneWidget);
  });

  testWidgets('il pulsante Aggiorna forza il refresh completo', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _ChangingFullRefreshWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        weatherService: service,
        currentWeatherRefreshTtl: const Duration(hours: 1),
        weatherRefreshTtl: const Duration(hours: 1),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Cerca'));
    await tester.pump(const Duration(milliseconds: 400));

    final refreshButton = find.byKey(const ValueKey('refresh-weather-button'));
    final badge = tester.widget<Container>(
      find.byKey(const ValueKey('current-condition-badge')),
    );
    final badgeBorder = (badge.decoration! as BoxDecoration).border! as Border;
    final button = tester.widget<OutlinedButton>(refreshButton);
    expect(badgeBorder.top.width, 1.4);
    expect(button.style?.side?.resolve({})?.width, 1.4);
    expect(button.style?.minimumSize?.resolve({})?.height, 36);
    await tester.ensureVisible(refreshButton);
    await tester.pump();
    await tester.tap(refreshButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(service.savedLocationRefreshCount, 1);
    expect(find.text('Meteo aggiornato'), findsOneWidget);
    expect(
      tester.widget<SnackBar>(find.byType(SnackBar)).duration,
      const Duration(seconds: 2),
    );
    expect(find.text('Pioggia debole'), findsOneWidget);
    expect(find.text('31°C', findRichText: true), findsOneWidget);
    await tester.tap(find.text('PREVISIONI'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Pioggia moderata'), findsWidgets);
    expect(find.text('Martedì'), findsOneWidget);
    expect(find.text('18 agosto'), findsOneWidget);
    expect(find.text('Roma, Lazio, Italia'), findsWidgets);
  });

  testWidgets('il refresh minuto resta fermo in background', (tester) async {
    final service = _CountingWeatherService();
    addTearDown(service.dispose);
    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository(),
        weatherService: service,
        currentWeatherRefreshTtl: const Duration(seconds: 1),
        weatherRefreshTtl: const Duration(hours: 1),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Roma');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Cerca'));
    await tester.pump(const Duration(milliseconds: 400));
    await _changeLifecycle(tester, const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);

    await tester.pump(const Duration(seconds: 2));
    expect(service.currentSavedLocationRefreshCount, 0);

    await _changeLifecycle(tester, const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump();
    expect(service.currentSavedLocationRefreshCount, 1);
  });
}

/// Invia lo stesso messaggio di piattaforma che il motore Flutter riceve dal
/// gesto di ritorno di Android.
Future<void> _simulateSystemBack() {
  return TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        'flutter/navigation',
        const JSONMessageCodec().encodeMessage(<String, dynamic>{
          'method': 'popRoute',
        }),
        (ByteData? _) {},
      );
}

Future<void> _changeLifecycle(
  WidgetTester tester,
  List<AppLifecycleState> states,
) async {
  for (final state in states) {
    tester.binding.handleAppLifecycleStateChanged(state);
    await tester.pump();
  }
}

class _CountingWeatherService extends WeatherService {
  int refreshCount = 0;
  int currentSavedLocationRefreshCount = 0;
  int savedLocationRefreshCount = 0;
  bool disposed = false;

  @override
  Future<List<CitySuggestion>> searchCities(String query) async => const [];

  @override
  Future<WeatherViewModel> getWeather(String city) async => _sample;

  @override
  Future<WeatherViewModel> getCurrentWeatherForSavedLocation(
    SavedLocation location,
    WeatherViewModel previous,
  ) async {
    currentSavedLocationRefreshCount++;
    return previous.copyWith(temperature: previous.temperature + 1);
  }

  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(
    SavedLocation location,
  ) async {
    savedLocationRefreshCount++;
    return _sample;
  }

  @override
  WeatherViewModel refreshLiveFields(WeatherViewModel weather) {
    refreshCount++;
    return weather;
  }

  @override
  double celestialOrbTop(WeatherViewModel weather) => 0.2;

  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}

class _RolloverWeatherService extends _CountingWeatherService {
  _RolloverWeatherService({required this.fails});
  final bool fails;
  DateTime localTime = DateTime.utc(2026, 9, 11, 23, 59);

  @override
  Future<WeatherViewModel> getWeather(String city) async =>
      _sample.copyWith(localNow: localTime);

  @override
  WeatherViewModel refreshLiveFields(WeatherViewModel weather) =>
      weather.copyWith(localNow: localTime);

  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(
    SavedLocation location,
  ) async {
    savedLocationRefreshCount++;
    if (fails) throw const WeatherConnectionException();
    return _sample.copyWith(localNow: localTime);
  }
}

class _CurrentRolloverWeatherService extends _RolloverWeatherService {
  _CurrentRolloverWeatherService() : super(fails: false);
  final current = Completer<WeatherViewModel>();
  @override
  Future<WeatherViewModel> getCurrentWeatherForSavedLocation(
    SavedLocation location,
    WeatherViewModel previous,
  ) {
    currentSavedLocationRefreshCount++;
    return current.future;
  }
}

class _SessionRefreshService extends _CountingWeatherService {
  _SessionRefreshService(this.phase);
  final String phase;
  final pending = <Completer<WeatherViewModel>>[];
  Future<WeatherViewModel> _request() {
    final result = Completer<WeatherViewModel>();
    pending.add(result);
    return result.future;
  }

  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(SavedLocation location) =>
      _request();
  @override
  Future<WeatherViewModel> getCurrentWeatherForSavedLocation(
    SavedLocation location,
    WeatherViewModel previous,
  ) => _request();
}

class _FailingRefreshWeatherService extends _CountingWeatherService {
  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(
    SavedLocation location,
  ) async {
    savedLocationRefreshCount++;
    throw const WeatherConnectionException();
  }
}

class _FailingCurrentRefreshWeatherService extends _CountingWeatherService {
  @override
  Future<WeatherViewModel> getCurrentWeatherForSavedLocation(
    SavedLocation location,
    WeatherViewModel previous,
  ) async {
    currentSavedLocationRefreshCount++;
    throw const WeatherConnectionException();
  }
}

class _ChangingFullRefreshWeatherService extends _CountingWeatherService {
  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(
    SavedLocation location,
  ) async {
    savedLocationRefreshCount++;
    return _sample.copyWith(
      temperature: 31,
      cloudCover: 82,
      description: 'Pioggia debole',
      iconUrl: 'assets/weather_icons/day/302.png',
      theme: WeatherTheme.rainy,
      weatherCode: 61,
      hourlyForecast: [
        HourlyForecast(
          localDateTime: DateTime(2026, 8, 17, 18),
          timeLabel: '18:00',
          temperature: 29,
          precipitationProbability: 70,
          description: 'Pioggia moderata',
          iconUrl: 'assets/weather_icons/day/302.png',
        ),
      ],
      dailyForecast: const [
        DailyForecast(
          dayLabel: 'Martedì',
          dateLabel: '18 agosto',
          minimumTemperature: 23,
          maximumTemperature: 30,
          precipitationProbability: 80,
          description: 'Temporale',
          iconUrl: 'assets/weather_icons/day/389.png',
        ),
      ],
    );
  }
}

class _SuccessfulRefreshWeatherService extends _CountingWeatherService {
  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(
    SavedLocation location,
  ) async {
    savedLocationRefreshCount++;
    return _sample;
  }
}

final _sample = WeatherViewModel(
  city: 'Roma',
  country: 'Italia',
  locationLabel: 'Roma, Lazio, Italia',
  savedLocation: const SavedLocation(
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
  temperature: 24,
  windSpeed: 9,
  humidity: 52,
  cloudCover: 10,
  description: 'Sereno',
  iconUrl: 'assets/weather_icons/day/113.png',
  theme: WeatherTheme.sunny,
  weatherCode: 0,
  utcOffsetSeconds: 7200,
  isDaylight: true,
  sunRise: '2026-08-17T06:00:00+02:00',
  sunSet: '2026-08-17T20:00:00+02:00',
  moonRise: null,
  moonSet: null,
  sunRiseLabel: '06:00',
  sunSetLabel: '20:00',
  moonRiseLabel: 'Non disponibile',
  moonSetLabel: 'Non disponibile',
  localNow: DateTime(2026, 8, 17, 17, 24, 31),
  localDateTime: '17 agosto 2026, 17:24:31',
  updatedAtLabel: '17 agosto 2026, alle 17:15',
);

class _MemoryRecentCitiesRepository implements RecentCitiesRepository {
  List<SavedLocation> cities = [];

  @override
  Future<void> clear() async => cities = [];

  @override
  Future<List<SavedLocation>> load() async => List.of(cities);

  @override
  Future<List<SavedLocation>> remember(SavedLocation city) async {
    cities = [
      city,
      ...cities.where((value) => value.stableKey != city.stableKey),
    ];
    return List.of(cities);
  }

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> values) async {
    cities = List.of(values);
    return List.of(cities);
  }
}

class _RegressionDelayedService extends _CountingWeatherService {
  final pending = Completer<WeatherViewModel>();
  @override
  Future<WeatherViewModel> getCurrentWeatherForSavedLocation(
    SavedLocation location,
    WeatherViewModel previous,
  ) {
    currentSavedLocationRefreshCount++;
    return pending.future;
  }
}

class _DeferredPhaseWeatherService extends _CountingWeatherService {
  _DeferredPhaseWeatherService(this.phase);
  final String phase;
  final pending = Completer<WeatherViewModel>();
  int deferredCalls = 0;
  Future<WeatherViewModel> _defer() {
    deferredCalls++;
    return pending.future;
  }

  @override
  Future<WeatherViewModel> getWeather(String city) =>
      phase == 'initial' ? _defer() : super.getWeather(city);
  @override
  Future<WeatherViewModel> getCurrentWeatherForSavedLocation(
    SavedLocation location,
    WeatherViewModel previous,
  ) => phase == 'current'
      ? _defer()
      : super.getCurrentWeatherForSavedLocation(location, previous);
  @override
  Future<WeatherViewModel> getWeatherForSavedLocation(SavedLocation location) =>
      phase == 'full' ? _defer() : super.getWeatherForSavedLocation(location);
}
