import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/main.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/recent_cities_store.dart';

/// Combinazioni di schermo e dimensione dei caratteri che l'app deve gestire
/// senza tagliare contenuto: la fascia delle città resta raggiungibile anche
/// sui telefoni compatti e con i font di sistema ingranditi.
void main() {
  const sizes = <Size>[
    Size(360, 640),
    Size(360, 720),
    Size(392, 736),
    Size(412, 915),
    Size(915, 412),
    Size(800, 1280),
  ];
  const textScales = <double>[1.0, 1.3, 1.6, 2.0];

  for (final size in sizes) {
    for (final textScale in textScales) {
      testWidgets('schermo ${size.width.toInt()}x${size.height.toInt()} '
          'con font a ${textScale}x mostra ricerca e città senza tagli', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewPadding);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(
          WeatherApp(
            recentCitiesRepository: _MemoryRecentCitiesRepository([
              'Bisceglie, Puglia, Italia',
            ]),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);

        // Sul telefono il pannello ha altezza fissa: l'azione principale non
        // deve mai finire fuori dalla piega. Nel layout in colonna
        // (tablet e orizzontale) la pagina scorre e la ricerca può stare
        // sotto il bordo inferiore.
        if (size.width <= 620) {
          expect(
            find.byType(TextField).hitTestable(),
            findsOneWidget,
            reason: 'il campo di ricerca non è cliccabile',
          );
          expect(
            find.text('Cerca').hitTestable(),
            findsOneWidget,
            reason: 'il pulsante Cerca non è cliccabile',
          );
        }

        final screen = Rect.fromLTWH(0, 0, size.width, size.height);
        for (final label in const [
          'RECENTI',
          'Roma',
          'Singapore',
          'Sydney',
          'San Francisco',
        ]) {
          final target = find.text(label, skipOffstage: false);
          expect(target, findsOneWidget, reason: 'manca "$label"');
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          final rect = tester.getRect(target);
          expect(
            screen.contains(rect.topLeft) && screen.contains(rect.centerLeft),
            isTrue,
            reason: '"$label" non è raggiungibile: $rect fuori da $screen',
          );
        }

        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final size in const <Size>[
    Size(360, 640),
    Size(392, 736),
    Size(412, 915),
  ]) {
    for (final textScale in const <double>[1.0, 1.6]) {
      testWidgets('schermo ${size.width.toInt()}x${size.height.toInt()} '
          'con font a ${textScale}x regge la tastiera aperta', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewPadding);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.view.resetViewInsets);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(
          WeatherApp(recentCitiesRepository: _MemoryRecentCitiesRepository()),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byType(TextField));
        tester.view.viewInsets = FakeViewPadding(bottom: size.height * 0.45);
        tester.view.padding = const FakeViewPadding(top: 24);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.focusNode?.hasFocus, isTrue);
        expect(find.text('Chiudi'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

class _MemoryRecentCitiesRepository implements RecentCitiesRepository {
  _MemoryRecentCitiesRepository([List<String>? initial])
    : cities = (initial ?? [])
          .asMap()
          .entries
          .map((entry) => _saved(entry.value, entry.key))
          .toList();

  List<SavedLocation> cities;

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

  static SavedLocation _saved(String label, int index) {
    final legacy = SavedLocation.legacy(label);
    return SavedLocation(
      sourceId: index + 1,
      name: legacy.name,
      country: legacy.country,
      admin1: legacy.admin1,
      latitude: 0,
      longitude: 0,
      label: label,
      languageCode: 'it',
    );
  }
}
