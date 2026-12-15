import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app_flutter/models/weather_models.dart';
import 'package:weather_app_flutter/widgets/weather_scene.dart';

void main() {
  dynamic painter(WidgetTester tester) => tester
      .widget<CustomPaint>(find.byKey(const ValueKey('drifting-clouds-layer')))
      .painter;

  dynamic rainPainter(WidgetTester tester) => tester
      .widget<CustomPaint>(find.byKey(const ValueKey('rain-particles')))
      .painter;

  testWidgets('le 108 gocce del temporale scorrono con un solo batch grafico', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WeatherScene(
          theme: WeatherTheme.stormy,
          cloudCover: 100,
          windSpeed: 65,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final dynamic before = rainPainter(tester);
    final ui.Image image = before.atlas.image as ui.Image;
    await tester.pump(const Duration(milliseconds: 120));
    final dynamic after = rainPainter(tester);
    expect(after.progress, greaterThan(before.progress));
    expect(identical(after.atlas.image, image), isTrue);
    expect(after.atlas.sources.length, 108 * 4);
    final canvas = _FrameCanvas();
    after.paint(canvas, const Size(412, 915));
    expect(canvas.atlases, 1);
    expect(canvas.lines, 0);
    expect(image.width * image.height * 4, lessThanOrEqualTo(16 * 1024 * 1024));
    await tester.pumpWidget(const SizedBox.shrink());
    expect(image.debugDisposed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'pioggia aggiorna vento, intensita e orientamento senza texture obsolete',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Future<void> scene(int wind, int code, WeatherTheme theme) =>
          tester.pumpWidget(
            MaterialApp(
              home: WeatherScene(
                theme: theme,
                windSpeed: wind,
                weatherCode: code,
              ),
            ),
          );
      await scene(5, 51, WeatherTheme.rainy);
      final dynamic first = rainPainter(tester);
      final ui.Image original = first.atlas.image as ui.Image;
      final int initialCount = first.atlas.sources.length as int;
      await scene(65, 65, WeatherTheme.rainy);
      final dynamic second = rainPainter(tester);
      final ui.Image rain = second.atlas.image as ui.Image;
      expect(original.debugDisposed, isTrue);
      expect(second.atlas.sources.length, greaterThan(initialCount));
      expect(second.atlas.windSpeed, 65);
      await tester.binding.setSurfaceSize(const Size(915, 412));
      await tester.pump();
      final dynamic rotated = rainPainter(tester);
      expect(rain.debugDisposed, isTrue);
      expect(rotated.atlas.height, 412);
      final ui.Image rotatedRain = rotated.atlas.image as ui.Image;
      await scene(65, 95, WeatherTheme.stormy);
      expect(rotatedRain.debugDisposed, isTrue);
      expect(rainPainter(tester).atlas.sources.length, 108 * 4);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('le nuvole riutilizzano le sfumature durante il movimento', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WeatherScene(theme: WeatherTheme.stormy, cloudCover: 100),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final dynamic before = painter(tester);
    final ui.Image image = before.atlas.image as ui.Image;
    await tester.pump(const Duration(milliseconds: 200));
    final dynamic after = painter(tester);
    expect(after.progress, greaterThan(before.progress));
    expect(identical(after.atlas.image, image), isTrue);

    // Il costo di un fotogramma è limitato a dieci sprite: nessuna delle
    // 180 ovali sfumate deve essere ridisegnata mentre l'utente scorre.
    final canvas = _FrameCanvas();
    after.paint(canvas, const Size(412, 915));
    expect(canvas.images, inInclusiveRange(1, 10));
    expect(canvas.ovals, 0);
    expect(image.width * image.height * 4, lessThanOrEqualTo(18 * 1024 * 1024));
    await tester.pumpWidget(const SizedBox.shrink());
    expect(image.debugDisposed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'copertura e densita aggiornano la texture e liberano la precedente',
    (tester) async {
      Future<void> scene(int cover, double ratio) => tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(devicePixelRatio: ratio),
            child: WeatherScene(theme: WeatherTheme.cloudy, cloudCover: cover),
          ),
        ),
      );
      await scene(40, 1);
      final dynamic first = painter(tester);
      final ui.Image original = first.atlas.image as ui.Image;
      await scene(100, 1);
      final dynamic second = painter(tester);
      final ui.Image overcast = second.atlas.image as ui.Image;
      expect(
        (second.clouds as List).length,
        greaterThan((first.clouds as List).length),
      );
      expect(original.debugDisposed, isTrue);
      expect(identical(original, overcast), isFalse);
      await scene(100, 3.5);
      final ui.Image highDensity = painter(tester).atlas.image as ui.Image;
      expect(overcast.debugDisposed, isTrue);
      expect(highDensity.width, overcast.width * 2);
      expect(
        highDensity.width * highDensity.height * 4,
        lessThanOrEqualTo(18 * 1024 * 1024),
      );
      await scene(100, 4);
      expect(identical(painter(tester).atlas.image, highDensity), isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(highDensity.debugDisposed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}

class _FrameCanvas implements Canvas {
  int images = 0;
  int ovals = 0;
  int atlases = 0;
  int lines = 0;
  @override
  void drawImageRect(ui.Image image, Rect src, Rect dst, Paint paint) =>
      images++;
  @override
  void drawOval(Rect rect, Paint paint) => ovals++;
  @override
  void drawCircle(Offset center, double radius, Paint paint) {}
  @override
  void drawLine(Offset start, Offset end, Paint paint) => lines++;
  @override
  void drawRawAtlas(
    ui.Image atlas,
    Float32List transforms,
    Float32List rects,
    Int32List? colors,
    BlendMode? blendMode,
    Rect? cullRect,
    Paint paint,
  ) => atlases++;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
