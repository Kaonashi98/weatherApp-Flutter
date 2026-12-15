import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/main.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/app_language_store.dart';
import 'package:weather_app_flutter/services/favorite_cities_store.dart';
import 'package:weather_app_flutter/services/recent_cities_store.dart';
import 'package:weather_app_flutter/services/weather_units_store.dart';
import 'package:weather_app_flutter/services/whats_new_store.dart';
import 'package:weather_app_flutter/services/v5_feature_hints_store.dart';
import 'package:weather_app_flutter/widgets/astronomy_event_icon.dart';

import 'italian_phone.dart';

void main() {
  useItalianPhone();
  for (final (phone, italian) in [
    ('it', true),
    ('en', false),
    ('fr', false),
    ('de', false),
    ('ar', false),
    ('zh', false),
    ('ja', false),
    ('es', false),
  ]) {
    testWidgets('avvio e novità V6 con lingua principale $phone', (
      tester,
    ) async {
      tester.platformDispatcher.localesTestValue = [
        Locale(phone, phone == 'it' ? 'CH' : 'IT'),
        Locale(italian ? 'en' : 'it'),
      ];
      await tester.pumpWidget(
        WeatherApp(
          whatsNewRepository: _UnseenWhatsNewRepository(),
          recentCitiesRepository: _EmptyRecentCitiesRepository(),
          favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
          weatherUnitsRepository: _MetricUnitsRepository(),
        ),
      );
      expect(find.text(italian ? 'Cerca' : 'Search'), findsOneWidget);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.text(italian ? 'Novità della V6' : 'What’s new in V6'),
        findsOneWidget,
      );
      expect(find.text(italian ? 'Continua' : 'Continue'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('la guida V5 inizia all’avvio e prosegue vicino ai controlli', (
    tester,
  ) async {
    await tester.pumpWidget(
      WeatherApp(
        whatsNewRepository: _UnseenWhatsNewRepository(),
        v5FeatureHintsRepository: _UnseenV5FeatureHintsRepository(),
        recentCitiesRepository: _OneRecentCitiesRepository(),
        favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
        appLanguageRepository: _ItalianLanguageRepository(),
        weatherUnitsRepository: _MetricUnitsRepository(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('whats-new-dialog')), findsOneWidget);
    expect(find.byKey(const ValueKey('v5-hint-recentCities')), findsNothing);
    expect(find.text('Continua'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('close-whats-new')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('v5-hint-recentCities')), findsOneWidget);
  });

  for (final size in [const Size(360, 640), const Size(915, 412)]) {
    testWidgets('novità V6 accessibili su $size con font 2x', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        WeatherApp(
          whatsNewRepository: _UnseenWhatsNewRepository(),
          recentCitiesRepository: _EmptyRecentCitiesRepository(),
          favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
          appLanguageRepository: _ItalianLanguageRepository(),
          weatherUnitsRepository: _MetricUnitsRepository(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const ValueKey('whats-new-dialog')), findsOneWidget);
      expect(find.text('Novità della V6'), findsOneWidget);
      expect(find.text('Novità della V4'), findsNothing);
      expect(tester.takeException(), isNull);
      final close = find.byKey(const ValueKey('close-whats-new'));
      expect(close.hitTestable(), findsOneWidget);
      await tester.tap(close);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const ValueKey('whats-new-dialog')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Da V5 a V6 il riepilogo compare una sola volta', (tester) async {
    final history = _UnseenWhatsNewRepository()..seen = '1.5.1';
    Future<void> launch() async {
      await tester.pumpWidget(
        WeatherApp(
          key: UniqueKey(),
          whatsNewRepository: history,
          recentCitiesRepository: _EmptyRecentCitiesRepository(),
          favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
          appLanguageRepository: _ItalianLanguageRepository(),
          weatherUnitsRepository: _MetricUnitsRepository(),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();
    }

    await launch();
    expect(find.text('Novità della V6'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('close-whats-new')));
    await tester.pumpAndSettle();
    expect(history.seen, '1.6.0');
    await launch();
    expect(find.byKey(const ValueKey('whats-new-dialog')), findsNothing);
  });

  testWidgets('cronologia V1-V6 raggiungibile con testo grande', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      WeatherApp(
        whatsNewRepository: _UnseenWhatsNewRepository(),
        recentCitiesRepository: _EmptyRecentCitiesRepository(),
        favoriteCitiesRepository: _EmptyFavoriteCitiesRepository(),
        appLanguageRepository: _ItalianLanguageRepository(),
        weatherUnitsRepository: _MetricUnitsRepository(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.byKey(const ValueKey('close-whats-new')));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('whats-new-dialog')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('settings-button')));
    await tester.pumpAndSettle();
    expect(find.text('Impostazioni'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('show-whats-new-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('show-whats-new-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('release-history')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('release-V5')),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.byKey(const ValueKey('release-V5')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('release-V1')),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.byKey(const ValueKey('release-V1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disegna quattro icone astronomiche distinte', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Row(
          children: [
            AstronomyEventIcon(event: AstronomyEventType.sunrise),
            AstronomyEventIcon(event: AstronomyEventType.sunset),
            AstronomyEventIcon(event: AstronomyEventType.moonrise),
            AstronomyEventIcon(event: AstronomyEventType.moonset),
          ],
        ),
      ),
    );
    expect(find.byType(AstronomyEventIcon), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });
}

class _UnseenWhatsNewRepository implements WhatsNewRepository {
  @override
  Future<String?> loadLastSeenVersion() async => seen;

  String? seen;

  @override
  Future<void> saveLastSeenVersion(String version) async {
    seen = version;
  }
}

class _EmptyRecentCitiesRepository implements RecentCitiesRepository {
  @override
  Future<void> clear() async {}

  @override
  Future<List<SavedLocation>> load() async => const [];

  @override
  Future<List<SavedLocation>> remember(SavedLocation city) async => [city];

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> cities) async =>
      cities;
}

class _OneRecentCitiesRepository extends _EmptyRecentCitiesRepository {
  @override
  Future<List<SavedLocation>> load() async => [
    SavedLocation.legacy('Roma, Lazio, Italia'),
  ];
}

class _UnseenV5FeatureHintsRepository implements V5FeatureHintsRepository {
  @override
  Future<bool> hasSeen(V5FeatureHint hint) async => false;

  @override
  Future<void> markSeen(V5FeatureHint hint) async {}
}

class _EmptyFavoriteCitiesRepository implements FavoriteCitiesRepository {
  @override
  Future<List<SavedLocation>> load() async => const [];

  @override
  Future<List<SavedLocation>> toggle(SavedLocation city) async => [city];

  @override
  Future<List<SavedLocation>> replaceAll(List<SavedLocation> cities) async =>
      cities;
}

class _ItalianLanguageRepository implements AppLanguageRepository {
  @override
  Future<AppLanguageMode> load() async => AppLanguageMode.italian;

  @override
  Future<void> save(AppLanguageMode mode) async {}
}

class _MetricUnitsRepository implements WeatherUnitsRepository {
  @override
  Future<WeatherUnitSystem> load() async => WeatherUnitSystem.metric;

  @override
  Future<void> save(WeatherUnitSystem units) async {}
}
