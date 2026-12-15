import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/main.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/services/recent_cities_store.dart';

/// Combinazioni di schermo e dimensione dei caratteri che l'app deve gestire
/// senza tagliare contenuto: la fascia delle città resta raggiungibile anche
/// sui telefoni compatti e con i font di sistema ingranditi.
import 'italian_phone.dart';

void main() {
  useItalianPhone();
  testWidgets('Recenti e Città suggerite restano vicini', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository([
          'Londra, Inghilterra, Regno Unito',
        ]),
      ),
    );
    await tester.pumpAndSettle();

    final manage = find.byKey(const ValueKey('manage-recent-cities'));
    final suggested = find.text('CITTÀ SUGGERITE');
    expect(manage, findsOneWidget);
    expect(suggested, findsOneWidget);
    expect(
      tester.getTopLeft(suggested).dy - tester.getBottomLeft(manage).dy,
      lessThanOrEqualTo(8),
    );
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('Recenti mostrano le etichette complete con font ${scale}x', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      const labels = [
        'Apia, Tuamasaga, Samoa',
        'Dacca, divisione di Dacca, Bangladesh',
        'San Francisco, California, Stati Uniti',
      ];
      await tester.pumpWidget(
        WeatherApp(
          recentCitiesRepository: _MemoryRecentCitiesRepository(labels),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in labels) {
        final text = find.text(label);
        await tester.ensureVisible(text);
        await tester.pumpAndSettle();
        final paragraph = tester.renderObject<RenderParagraph>(text);
        expect(
          paragraph.didExceedMaxLines,
          isFalse,
          reason: 'Etichetta troncata nei Recenti: $label',
        );
        final end = paragraph.getBoxesForSelection(
          TextSelection(
            baseOffset: label.length - 1,
            extentOffset: label.length,
          ),
        );
        expect(
          end,
          isNotEmpty,
          reason: 'Ultimo carattere non visibile: $label',
        );
        final lastCharacter = paragraph.localToGlobal(
          end.last.toRect().bottomRight,
        );
        final strip = tester.getRect(
          find.byKey(const ValueKey('recent-cities-strip')),
        );
        expect(
          strip.contains(lastCharacter),
          isTrue,
          reason: 'Ultimo carattere fuori dal riquadro: $label',
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  const sizes = <Size>[
    Size(320, 568),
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
          final searchButton = tester.getRect(
            find.byKey(const ValueKey('search-button')),
          );
          final locationButton = tester.getRect(
            find.byKey(const ValueKey('use-current-location')),
          );
          expect(locationButton.center.dx, closeTo(searchButton.center.dx, 1));
          if (searchButton.width > 200) {
            expect(locationButton.width, closeTo(searchButton.width, 1));
            expect(
              locationButton.top - searchButton.bottom,
              lessThanOrEqualTo(6),
            );
          }
        }

        final screen = Rect.fromLTWH(0, 0, size.width, size.height);
        for (final label in const [
          'RECENTI',
          'Roma',
          'Singapore',
          'Sydney',
          'San Francisco',
          'Dubai',
          'Mumbai',
          'Il Cairo',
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

        final suggestedCitiesGrid = find.byKey(
          const ValueKey('suggested-cities-grid'),
        );
        final lastSuggestedCity = find.byKey(
          const ValueKey('suggested-city-Sydney'),
        );
        expect(suggestedCitiesGrid, findsOneWidget);
        expect(lastSuggestedCity, findsOneWidget);
        expect(
          (tester.getRect(suggestedCitiesGrid).right -
                  tester.getRect(lastSuggestedCity).right)
              .abs(),
          lessThan(1),
          reason: 'l’ultima riga non usa tutta la larghezza disponibile',
        );

        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final size in const <Size>[
    Size(320, 568),
    Size(360, 640),
    Size(392, 736),
    Size(412, 915),
  ]) {
    for (final textScale in const <double>[1.0, 1.6, 2.0]) {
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

  testWidgets('il layout mobile usa distanze verticali compatte', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);

    await tester.pumpWidget(
      WeatherApp(
        recentCitiesRepository: _MemoryRecentCitiesRepository([
          'Bisceglie, Puglia, Italia',
        ]),
      ),
    );
    await tester.pumpAndSettle();

    final labelRow = tester.getRect(
      find.byKey(const ValueKey('city-label-row')),
    );
    final field = tester.getRect(find.byType(TextField));
    final button = tester.getRect(find.byKey(const ValueKey('search-button')));

    expect(field.top - labelRow.bottom, closeTo(4, .01));
    expect(button.top - field.bottom, closeTo(6, .01));
    expect(tester.takeException(), isNull);
  });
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
