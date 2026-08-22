import 'dart:math';

import 'package:flutter/material.dart';

import '../models/weather_models.dart';

class WeatherScene extends StatelessWidget {
  const WeatherScene({
    super.key,
    required this.theme,
    this.orbTop = 0.07,
    this.animationsEnabled = true,
    this.isDaylight,
    this.cloudCover = 0,
  });

  final WeatherTheme theme;
  final double orbTop;
  final bool animationsEnabled;
  final bool? isDaylight;
  final int cloudCover;

  static const _assetBase = 'assets/condizioni_atmosferiche';

  @override
  Widget build(BuildContext context) {
    final isNight =
        theme == WeatherTheme.night ||
        theme == WeatherTheme.partlyCloudyNight ||
        theme == WeatherTheme.cloudyNight ||
        theme == WeatherTheme.sunsetGlow;
    final daylight = isDaylight ?? !isNight;
    final spec = _ThemeSpec.fromTheme(theme, isDaylight: daylight);
    final showSun =
        theme == WeatherTheme.sunny ||
        theme == WeatherTheme.partlyCloudy ||
        theme == WeatherTheme.sunrise ||
        theme == WeatherTheme.sunset;
    final showMoon = isNight;
    final showStars =
        theme == WeatherTheme.night ||
        theme == WeatherTheme.partlyCloudyNight ||
        theme == WeatherTheme.cloudyNight ||
        theme == WeatherTheme.sunsetGlow;
    final clouds = _CloudBank.forTheme(theme, cloudCover: cloudCover);

    final media = MediaQuery.of(context);
    final compactNight = showMoon && media.size.width <= 620;
    final minOrbTop = media.padding.top + (showSun ? 8 : 12);
    final orbTopPx = compactNight
        ? max(6.0, media.padding.top - 10)
        : max(minOrbTop, media.size.height * orbTop - (showSun ? 20 : 0));

    return AnimatedContainer(
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: spec.gradient,
        ),
      ),
      child: TickerMode(
        key: const ValueKey('scene-animation-ticker-mode'),
        enabled: animationsEnabled,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (spec.backgroundAsset != null)
              AnimatedOpacity(
                duration: const Duration(milliseconds: 650),
                opacity: spec.assetOpacity,
                child: Image.asset(
                  '$_assetBase/${spec.backgroundAsset}',
                  fit: BoxFit.cover,
                  color: spec.tint,
                  colorBlendMode: spec.tint == null
                      ? BlendMode.srcOver
                      : BlendMode.modulate,
                ),
              ),
            if (showStars)
              _StarsLayer(
                key: ValueKey('stars-$theme'),
                dense: theme == WeatherTheme.night,
                dim:
                    theme != WeatherTheme.night &&
                    theme != WeatherTheme.sunsetGlow,
              ),
            if (theme == WeatherTheme.night || theme == WeatherTheme.sunsetGlow)
              _TwinklingStarsLayer(
                intensity: theme == WeatherTheme.sunsetGlow ? .56 : 1,
              ),
            if (showMoon) const _MoonlightHaze(),
            if (showSun || showMoon)
              AnimatedPositioned(
                key: ValueKey(showMoon ? 'moon-position' : 'sun-position'),
                duration: const Duration(milliseconds: 650),
                right: showSun ? -64 : (compactNight ? 72 : 18),
                top: orbTopPx,
                child: _CelestialOrb(
                  key: ValueKey(showMoon ? 'moon' : 'sun'),
                  asset: showMoon ? 'luna.png' : 'sole_senzasfondo.png',
                  glowColor: showMoon
                      ? Colors.white
                      : theme == WeatherTheme.sunrise ||
                            theme == WeatherTheme.sunset
                      ? const Color(0xFFFFB74D)
                      : const Color(0xFFFFE082),
                  showRays: showSun,
                  warmRays:
                      theme == WeatherTheme.sunrise ||
                      theme == WeatherTheme.sunset,
                ),
              ),
            if (clouds != null)
              _DriftingCloudsLayer(
                key: ValueKey('clouds-$theme'),
                bank: clouds,
              ),
            if (theme == WeatherTheme.rainy) const _RainLayer(),
            if (theme == WeatherTheme.stormy) const _RainLayer(heavy: true),
            if (theme == WeatherTheme.snowy) const _SnowLayer(),
            if (theme == WeatherTheme.foggy || theme == WeatherTheme.snowy)
              _FogLayer(heavy: theme == WeatherTheme.foggy),
            if (theme == WeatherTheme.stormy) const _LightningLayer(),
            Container(
              color: Colors.black.withValues(alpha: spec.overlayOpacity),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeSpec {
  const _ThemeSpec({
    required this.gradient,
    required this.assetOpacity,
    required this.overlayOpacity,
    this.backgroundAsset,
    this.tint,
  });

  final List<Color> gradient;
  final String? backgroundAsset;
  final double assetOpacity;
  final double overlayOpacity;
  final Color? tint;

  factory _ThemeSpec.fromTheme(WeatherTheme theme, {required bool isDaylight}) {
    switch (theme) {
      case WeatherTheme.sunny:
        return const _ThemeSpec(
          gradient: [Color(0xFF7DD3FC), Color(0xFF38BDF8), Color(0xFF0284C7)],
          backgroundAsset: 'cielo_sereno.png',
          assetOpacity: 0.45,
          overlayOpacity: 0,
        );
      case WeatherTheme.partlyCloudy:
        return const _ThemeSpec(
          gradient: [Color(0xFFFDE68A), Color(0xFF60A5FA), Color(0xFF0284C7)],
          backgroundAsset: 'nuvole.png',
          assetOpacity: 0.7,
          overlayOpacity: 0,
        );
      case WeatherTheme.cloudy:
        return const _ThemeSpec(
          gradient: [Color(0xFF64748B), Color(0xFF94A3B8), Color(0xFFCBD5E1)],
          backgroundAsset: 'nuvole.png',
          assetOpacity: 0.72,
          overlayOpacity: 0.02,
        );
      case WeatherTheme.rainy:
        return _ThemeSpec(
          gradient: isDaylight
              ? const [Color(0xFF52677C), Color(0xFF315B77), Color(0xFF174B66)]
              : const [Color(0xFF050B18), Color(0xFF122847), Color(0xFF103D52)],
          backgroundAsset: 'pioggia.png',
          assetOpacity: 1,
          overlayOpacity: isDaylight ? 0.02 : 0.12,
        );
      case WeatherTheme.snowy:
        return _ThemeSpec(
          gradient: isDaylight
              ? const [Color(0xFFC7D2FE), Color(0xFFE0F2FE), Color(0xFFF8FAFC)]
              : const [Color(0xFF111827), Color(0xFF334155), Color(0xFF94A3B8)],
          backgroundAsset: 'neve.png',
          assetOpacity: isDaylight ? 0.72 : 0.58,
          overlayOpacity: isDaylight ? 0 : 0.12,
        );
      case WeatherTheme.stormy:
        return const _ThemeSpec(
          gradient: [Color(0xFF020617), Color(0xFF111827), Color(0xFF312E81)],
          backgroundAsset: 'temporale.png',
          assetOpacity: 0.98,
          overlayOpacity: 0.12,
        );
      case WeatherTheme.foggy:
        return _ThemeSpec(
          gradient: isDaylight
              ? const [Color(0xFF64748B), Color(0xFFCBD5E1), Color(0xFFF1F5F9)]
              : const [Color(0xFF0F172A), Color(0xFF334155), Color(0xFF64748B)],
          backgroundAsset: 'nebbia.png',
          assetOpacity: isDaylight ? 0.74 : 0.58,
          overlayOpacity: isDaylight ? 0.03 : 0.14,
        );
      case WeatherTheme.sunrise:
        return const _ThemeSpec(
          gradient: [
            Color(0xFF214B8F),
            Color(0xFFE7A4BD),
            Color(0xFFFFD08A),
            Color(0xFFFF8F5D),
          ],
          backgroundAsset: 'cielo_alba.png',
          assetOpacity: 0.86,
          overlayOpacity: 0,
        );
      case WeatherTheme.sunset:
        return const _ThemeSpec(
          gradient: [
            Color(0xFF2D1B55),
            Color(0xFF71365F),
            Color(0xFFD05243),
            Color(0xFFFF8A2A),
          ],
          backgroundAsset: 'cielo_tramonto.png',
          assetOpacity: 0.88,
          overlayOpacity: 0.04,
        );
      case WeatherTheme.sunsetGlow:
        return const _ThemeSpec(
          gradient: [
            Color(0xFF01040E),
            Color(0xFF09152F),
            Color(0xFF241B46),
            Color(0xFF71354F),
          ],
          backgroundAsset: 'cielo_tramonto.png',
          assetOpacity: 0.38,
          overlayOpacity: 0.05,
        );
      case WeatherTheme.night:
        return const _ThemeSpec(
          gradient: [
            Color(0xFF01040E),
            Color(0xFF07152D),
            Color(0xFF172554),
            Color(0xFF24205B),
          ],
          backgroundAsset: 'cielo_stellato.png',
          assetOpacity: 0.5,
          overlayOpacity: 0.01,
        );
      case WeatherTheme.partlyCloudyNight:
      case WeatherTheme.cloudyNight:
        return const _ThemeSpec(
          gradient: [Color(0xFF020617), Color(0xFF172033), Color(0xFF334155)],
          backgroundAsset: 'nuvole.png',
          assetOpacity: 0.85,
          overlayOpacity: 0.22,
          tint: Color(0xFF9CA3AF),
        );
      case WeatherTheme.standard:
        return const _ThemeSpec(
          gradient: [Color(0xFF2563EB), Color(0xFF0891B2), Color(0xFF0F766E)],
          assetOpacity: 0,
          overlayOpacity: 0,
        );
    }
  }
}

class _CelestialOrb extends StatefulWidget {
  const _CelestialOrb({
    super.key,
    required this.asset,
    required this.glowColor,
    required this.showRays,
    this.warmRays = false,
  });

  final String asset;
  final Color glowColor;
  final bool showRays;
  final bool warmRays;

  @override
  State<_CelestialOrb> createState() => _CelestialOrbState();
}

class _CelestialOrbState extends State<_CelestialOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 36),
    );
    // La luna non cambia aspetto: lasciarla senza ticker evita ridisegni
    // continui nella scena notturna.
    if (widget.showRays) _controller.repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compactMoon =
        !widget.showRays && MediaQuery.sizeOf(context).width <= 620;
    final size = widget.showRays ? 280.0 : (compactMoon ? 104.0 : 118.0);
    final orb = _buildOrb(size, .82);
    return IgnorePointer(
      child: SizedBox(
        width: size,
        height: size,
        child: widget.showRays
            ? AnimatedBuilder(
                animation: _controller,
                builder: (_, __) {
                  final t = _controller.value;
                  final pulse = 0.72 + 0.28 * (0.5 + 0.5 * sin(t * pi * 2 * 3));
                  return _buildOrb(size, pulse, rotation: t * 2 * pi);
                },
              )
            : orb,
      ),
    );
  }

  Widget _buildOrb(double size, double pulse, {double rotation = 0}) {
    return Stack(
      alignment: Alignment.center,
      children: [
        if (widget.showRays)
          CustomPaint(
            size: Size.square(size),
            painter: _SunRaysPainter(
              rotation: rotation,
              pulse: pulse,
              warm: widget.warmRays,
            ),
          ),
        Container(
          width: widget.showRays ? 168 : size * .82,
          height: widget.showRays ? 168 : size * .82,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: widget.glowColor.withValues(
                  alpha: widget.showRays ? 0.22 + 0.16 * pulse : 0.24,
                ),
                blurRadius: widget.showRays ? 28 + 12 * pulse : 28,
                spreadRadius: widget.showRays ? 6 + 4 * pulse : 5,
              ),
            ],
          ),
          child: Image.asset(
            'assets/condizioni_atmosferiche/${widget.asset}',
            fit: BoxFit.contain,
          ),
        ),
      ],
    );
  }
}

class _MoonlightHaze extends StatelessWidget {
  const _MoonlightHaze();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(.46, -.92),
              radius: .72,
              colors: [
                const Color(0xFFBFDBFE).withValues(alpha: .18),
                const Color(0xFF60A5FA).withValues(alpha: .055),
                Colors.transparent,
              ],
              stops: const [0, .38, 1],
            ),
          ),
        ),
      ),
    );
  }
}

class _SunRaysPainter extends CustomPainter {
  const _SunRaysPainter({
    required this.rotation,
    required this.pulse,
    required this.warm,
  });

  final double rotation;
  final double pulse;
  final bool warm;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final color = warm ? const Color(0xFFFFB74D) : const Color(0xFFFFE082);
    final paint = Paint()..style = PaintingStyle.fill;
    const rayCount = 12;

    for (var i = 0; i < rayCount; i++) {
      final long = i.isEven;
      final inner = long ? 52.0 : 58.0;
      final outer = (long ? 148.0 : 118.0) + 8 * pulse;
      final halfWidth = long ? 9.0 : 5.5;
      paint.color = color.withValues(alpha: (long ? 0.16 : 0.1) * pulse);
      final path = Path()
        ..moveTo(inner, -halfWidth * 0.2)
        ..lineTo(outer, -halfWidth)
        ..lineTo(outer, halfWidth)
        ..lineTo(inner, halfWidth * 0.2)
        ..close();
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(rotation + i * (2 * pi / rayCount));
      canvas.drawPath(path, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _SunRaysPainter oldDelegate) =>
      oldDelegate.rotation != rotation ||
      oldDelegate.pulse != pulse ||
      oldDelegate.warm != warm;
}

class _CloudBank {
  const _CloudBank({
    required this.count,
    required this.opacity,
    required this.speed,
    required this.color,
    required this.night,
  });

  final int count;
  final double opacity;
  final double speed;
  final Color color;
  final bool night;

  static _CloudBank? forTheme(WeatherTheme theme, {required int cloudCover}) {
    switch (theme) {
      case WeatherTheme.sunrise:
      case WeatherTheme.sunset:
      case WeatherTheme.sunsetGlow:
        if (cloudCover <= 15) return null;
        final coverage = (cloudCover.clamp(16, 100) / 100).toDouble();
        return _CloudBank(
          count: 2 + (coverage * 5).round(),
          opacity: 0.2 + coverage * 0.22,
          speed: 0.2,
          color: theme == WeatherTheme.sunrise
              ? const Color(0xFFFFE4D6)
              : const Color(0xFFE9D5FF),
          night: theme == WeatherTheme.sunsetGlow,
        );
      case WeatherTheme.partlyCloudy:
        return const _CloudBank(
          count: 5,
          opacity: 0.42,
          speed: 0.42,
          color: Color(0xFFF8FAFC),
          night: false,
        );
      case WeatherTheme.cloudy:
        return const _CloudBank(
          count: 8,
          opacity: 0.5,
          speed: 0.26,
          color: Color(0xFFE2E8F0),
          night: false,
        );
      case WeatherTheme.partlyCloudyNight:
        return const _CloudBank(
          count: 5,
          opacity: 0.28,
          speed: 0.22,
          color: Color(0xFF94A3B8),
          night: true,
        );
      case WeatherTheme.cloudyNight:
        return const _CloudBank(
          count: 7,
          opacity: 0.36,
          speed: 0.18,
          color: Color(0xFF64748B),
          night: true,
        );
      case WeatherTheme.rainy:
        return const _CloudBank(
          count: 6,
          opacity: 0.32,
          speed: 0.3,
          color: Color(0xFF94A3B8),
          night: true,
        );
      case WeatherTheme.stormy:
        return const _CloudBank(
          count: 8,
          opacity: 0.4,
          speed: 0.48,
          color: Color(0xFF475569),
          night: true,
        );
      case WeatherTheme.snowy:
        return const _CloudBank(
          count: 5,
          opacity: 0.34,
          speed: 0.16,
          color: Color(0xFFF1F5F9),
          night: false,
        );
      case WeatherTheme.foggy:
        return const _CloudBank(
          count: 4,
          opacity: 0.22,
          speed: 0.12,
          color: Color(0xFFE2E8F0),
          night: false,
        );
      default:
        return null;
    }
  }
}

class _DriftCloud {
  const _DriftCloud({
    required this.y,
    required this.phase,
    required this.speed,
    required this.scale,
    required this.opacity,
    required this.puffSeed,
  });

  final double y;
  final double phase;
  final double speed;
  final double scale;
  final double opacity;
  final int puffSeed;

  factory _DriftCloud.generate(Random random, int index, _CloudBank bank) {
    return _DriftCloud(
      y:
          0.22 +
          (index / max(1, bank.count - 1)) * 0.38 +
          random.nextDouble() * 0.06,
      phase: random.nextDouble(),
      speed: bank.speed * (0.65 + random.nextDouble() * 0.7),
      scale: 0.7 + random.nextDouble() * 0.9,
      opacity: bank.opacity * (0.55 + random.nextDouble() * 0.45),
      puffSeed: random.nextInt(1 << 16),
    );
  }
}

class _DriftingCloudsLayer extends StatefulWidget {
  const _DriftingCloudsLayer({super.key, required this.bank});

  final _CloudBank bank;

  @override
  State<_DriftingCloudsLayer> createState() => _DriftingCloudsLayerState();
}

class _DriftingCloudsLayerState extends State<_DriftingCloudsLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_DriftCloud> _clouds;

  @override
  void initState() {
    super.initState();
    final random = Random(
      widget.bank.count * 17 + (widget.bank.opacity * 100).round(),
    );
    _clouds = List.generate(
      widget.bank.count,
      (index) => _DriftCloud.generate(random, index, widget.bank),
    );
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 40),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, __) => CustomPaint(
            painter: _CloudsPainter(
              progress: _controller.value,
              clouds: _clouds,
              color: widget.bank.color,
            ),
          ),
        ),
      ),
    );
  }
}

class _CloudsPainter extends CustomPainter {
  const _CloudsPainter({
    required this.progress,
    required this.clouds,
    required this.color,
  });

  final double progress;
  final List<_DriftCloud> clouds;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()..style = PaintingStyle.fill;
    final span = size.width + 280;

    for (final cloud in clouds) {
      final cycle = (cloud.phase + progress * cloud.speed) % 1.0;
      final x = cycle * span - 140;
      final y = cloud.y * size.height;
      paint.color = color.withValues(alpha: cloud.opacity);
      _drawCloud(canvas, Offset(x, y), cloud.scale, cloud.puffSeed, paint);
    }
  }

  void _drawCloud(
    Canvas canvas,
    Offset center,
    double scale,
    int seed,
    Paint paint,
  ) {
    final random = Random(seed);
    final width = (150 + random.nextDouble() * 70) * scale;
    final height = (46 + random.nextDouble() * 18) * scale;
    canvas.drawOval(
      Rect.fromCenter(center: center, width: width, height: height),
      paint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: center + Offset(-width * 0.18, -height * 0.08),
        width: width * 0.55,
        height: height * 0.85,
      ),
      paint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: center + Offset(width * 0.16, -height * 0.1),
        width: width * 0.5,
        height: height * 0.8,
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _CloudsPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class _RainStreak {
  const _RainStreak({
    required this.x,
    required this.phase,
    required this.speed,
    required this.length,
    required this.width,
    required this.opacity,
    required this.slant,
  });

  final double x;
  final double phase;
  final double speed;
  final double length;
  final double width;
  final double opacity;
  final double slant;

  factory _RainStreak.generate(Random random, {required bool heavy}) {
    final depth = pow(random.nextDouble(), 1.55).toDouble();
    final speed = 0.5 + depth * 0.7 + random.nextDouble() * 0.18;
    return _RainStreak(
      x: random.nextDouble(),
      phase: random.nextDouble(),
      speed: heavy ? speed * 1.15 : speed,
      length: 0.045 + depth * 0.07 + random.nextDouble() * 0.02,
      width: 0.45 + depth * (heavy ? 0.95 : 0.7),
      opacity: 0.04 + depth * (heavy ? 0.22 : 0.16),
      slant: 0.06 + random.nextDouble() * 0.04,
    );
  }
}

class _RainSplash {
  const _RainSplash({
    required this.x,
    required this.y,
    required this.phase,
    required this.speed,
    required this.size,
    required this.opacity,
  });

  final double x;
  final double y;
  final double phase;
  final double speed;
  final double size;
  final double opacity;

  factory _RainSplash.generate(Random random, {required bool heavy}) {
    return _RainSplash(
      x: random.nextDouble(),
      y: random.nextDouble(),
      phase: random.nextDouble(),
      speed: 0.7 + random.nextDouble() * 0.8,
      size: (heavy ? 3.2 : 2.4) + random.nextDouble() * 2.2,
      opacity: 0.16 + random.nextDouble() * 0.18,
    );
  }
}

class _RainLayer extends StatefulWidget {
  const _RainLayer({this.heavy = false});

  final bool heavy;

  @override
  State<_RainLayer> createState() => _RainLayerState();
}

class _RainLayerState extends State<_RainLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_RainStreak> _streaks;
  late final List<_RainSplash> _splashes;

  @override
  void initState() {
    super.initState();
    final random = Random(7);
    // L'immagine di fondo contiene già una trama di pioggia: un numero più
    // contenuto di elementi animati mantiene la profondità senza saturare la
    // GPU durante lo scroll dei pannelli traslucidi.
    final streakCount = widget.heavy ? 96 : 68;
    _streaks = List.generate(
      streakCount,
      (_) => _RainStreak.generate(random, heavy: widget.heavy),
    );
    _splashes = List.generate(
      widget.heavy ? 14 : 8,
      (_) => _RainSplash.generate(random, heavy: widget.heavy),
    );
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.heavy ? 1200 : 1500),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        key: const ValueKey('rain-repaint-boundary'),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, __) {
            // La pioggia resta fluida a 30 fps, mentre scroll e interfaccia
            // possono usare tutti i frame disponibili del display.
            final rainFramesPerCycle = widget.heavy ? 36 : 45;
            final progress =
                (_controller.value * rainFramesPerCycle).floor() /
                rainFramesPerCycle;
            return CustomPaint(
              painter: _RainPainter(
                progress: progress,
                streaks: _streaks,
                splashes: _splashes,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RainPainter extends CustomPainter {
  const _RainPainter({
    required this.progress,
    required this.streaks,
    required this.splashes,
  });

  final double progress;
  final List<_RainStreak> streaks;
  final List<_RainSplash> splashes;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final travel = size.height + 90;
    final farPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final nearPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (final streak in streaks) {
      final cycle = (progress * streak.speed + streak.phase) % 1.0;
      final length = streak.length * size.height;
      final y = cycle * travel - length;
      final x =
          (streak.x * size.width + cycle * streak.slant * size.height * 0.22) %
              (size.width + 48) -
          24;
      final start = Offset(x, y);
      final end = Offset(x + length * streak.slant, y + length);
      final paint = streak.opacity < 0.12 ? farPaint : nearPaint;
      paint
        ..color = const Color(0xFFE8F1FA).withValues(
          alpha: streak.opacity < 0.12 ? streak.opacity * 0.78 : streak.opacity,
        )
        ..strokeWidth = streak.opacity < 0.12
            ? streak.width * 0.82
            : streak.width;
      canvas.drawLine(start, end, paint);
    }

    final splashFill = Paint()..style = PaintingStyle.fill;
    final splashStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;

    for (final splash in splashes) {
      final cycle = (progress * splash.speed + splash.phase) % 1.0;
      if (cycle > 0.16) continue;
      final t = cycle / 0.16;
      final center = Offset(
        splash.x * size.width,
        size.height * (0.82 + splash.y * 0.14),
      );
      final radius = splash.size * (0.35 + t * 1.7);
      final alpha = splash.opacity * (1 - t);
      splashStroke.color = Colors.white.withValues(alpha: alpha);
      canvas.drawOval(
        Rect.fromCenter(
          center: center,
          width: radius * 2.4,
          height: radius * 0.55,
        ),
        splashStroke,
      );
      splashFill.color = Colors.white.withValues(alpha: alpha * 0.55);
      canvas.drawCircle(center, splash.size * 0.18 * (1 - t), splashFill);
    }
  }

  @override
  bool shouldRepaint(covariant _RainPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _SnowLayer extends StatefulWidget {
  const _SnowLayer();

  @override
  State<_SnowLayer> createState() => _SnowLayerState();
}

class _SnowLayerState extends State<_SnowLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, __) =>
            CustomPaint(painter: _SnowPainter(_controller.value)),
      ),
    );
  }
}

class _SnowPainter extends CustomPainter {
  const _SnowPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < 90; i++) {
      final depth = 0.35 + (i % 5) * 0.13;
      final x =
          (i * 53.0 + sin(progress * pi * 2 + i) * (18 + depth * 16)) %
          size.width;
      final y =
          (i * 61.0 + progress * (size.height + 80) * (0.55 + depth)) %
              (size.height + 80) -
          40;
      paint.color = Colors.white.withValues(alpha: 0.4 + depth * 0.5);
      canvas.drawCircle(Offset(x, y), 1.1 + depth * 2.4, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _FogLayer extends StatefulWidget {
  const _FogLayer({this.heavy = false});

  final bool heavy;

  @override
  State<_FogLayer> createState() => _FogLayerState();
}

class _FogLayerState extends State<_FogLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration(seconds: widget.heavy ? 22 : 28),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, __) => CustomPaint(
            painter: _FogPainter(
              progress: _controller.value,
              heavy: widget.heavy,
            ),
          ),
        ),
      ),
    );
  }
}

class _FogPainter extends CustomPainter {
  const _FogPainter({required this.progress, required this.heavy});

  final double progress;
  final bool heavy;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bands = heavy ? 5 : 3;
    final paint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < bands; i++) {
      final phase = (progress * (0.35 + i * 0.12) + i * 0.27) % 1.0;
      final x = phase * (size.width + 220) - 110;
      final y = size.height * (0.42 + i * 0.12);
      final alpha = (heavy ? 0.16 : 0.1) + i * 0.03;
      paint.color = Colors.white.withValues(alpha: alpha);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x, y),
          width: size.width * (0.7 + i * 0.08),
          height: 70 + i * 18.0,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FogPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.heavy != heavy;
}

class _LightningLayer extends StatefulWidget {
  const _LightningLayer();

  @override
  State<_LightningLayer> createState() => _LightningLayerState();
}

class _LightningLayerState extends State<_LightningLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  )..repeat();
  late final List<List<Offset>> _bolts;

  @override
  void initState() {
    super.initState();
    final random = Random(21);
    _bolts = List.generate(2, (_) {
      final points = <Offset>[Offset(0.62 + random.nextDouble() * 0.18, 0.02)];
      var x = points.first.dx;
      var y = points.first.dy;
      for (var i = 0; i < 7; i++) {
        x += (random.nextDouble() - 0.5) * 0.12;
        y += 0.07 + random.nextDouble() * 0.05;
        points.add(Offset(x.clamp(0.08, 0.92), y));
      }
      return points;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, __) {
          final t = _controller.value;
          final flash = (t > 0.78 && t < 0.83) || (t > 0.86 && t < 0.9);
          final intensity = flash
              ? (t < 0.83 ? (t - 0.78) / 0.05 : (0.9 - t) / 0.04)
              : 0.0;
          if (intensity <= 0) return const SizedBox.expand();
          return CustomPaint(
            painter: _LightningPainter(
              intensity: intensity.clamp(0.0, 1.0),
              bolts: _bolts,
            ),
          );
        },
      ),
    );
  }
}

class _LightningPainter extends CustomPainter {
  const _LightningPainter({required this.intensity, required this.bolts});

  final double intensity;
  final List<List<Offset>> bolts;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Colors.white.withValues(alpha: 0.1 * intensity),
    );
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFFDBEAFE).withValues(alpha: 0.35 * intensity);
    final core = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white.withValues(alpha: 0.9 * intensity);

    for (final bolt in bolts) {
      final path = Path()
        ..moveTo(bolt.first.dx * size.width, bolt.first.dy * size.height);
      for (final point in bolt.skip(1)) {
        path.lineTo(point.dx * size.width, point.dy * size.height);
      }
      canvas.drawPath(path, glow);
      canvas.drawPath(path, core);
    }
  }

  @override
  bool shouldRepaint(covariant _LightningPainter oldDelegate) =>
      oldDelegate.intensity != intensity;
}

class _StarsLayer extends StatefulWidget {
  const _StarsLayer({super.key, this.dense = true, this.dim = false});

  final bool dense;
  final bool dim;

  @override
  State<_StarsLayer> createState() => _StarsLayerState();
}

class _StarsLayerState extends State<_StarsLayer> {
  late final List<_Star> _stars;

  @override
  void initState() {
    super.initState();
    final random = Random(42);
    final count = widget.dense ? 112 : 36;
    _stars = List.generate(count, (index) {
      final magnitude = pow(random.nextDouble(), 2.1).toDouble();
      // Una parte delle stelle resta nella fascia superiore non coperta dal
      // pannello meteo; le altre danno profondità al resto del cielo.
      final topBand = index < (widget.dense ? 42 : 12);
      return _Star(
        x: random.nextDouble(),
        y: topBand
            ? 0.012 + random.nextDouble() * 0.075
            : 0.07 + random.nextDouble() * 0.62,
        radius: 0.42 + magnitude * 1.62,
        phase: random.nextDouble(),
        speed: 0.35 + random.nextDouble() * 1.8,
        speedB: 0.7 + random.nextDouble() * 2.4,
        warmth: random.nextDouble(),
        bright: magnitude > 0.72,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _StarsPainter(progress: .37, stars: _stars, dim: widget.dim),
        ),
      ),
    );
  }
}

class _TwinklingStarsLayer extends StatefulWidget {
  const _TwinklingStarsLayer({this.intensity = 1});

  final double intensity;

  @override
  State<_TwinklingStarsLayer> createState() => _TwinklingStarsLayerState();
}

class _TwinklingStarsLayerState extends State<_TwinklingStarsLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        key: const ValueKey('twinkling-stars-repaint-boundary'),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, __) {
            // Dieci fasi al secondo sono sufficienti per una variazione lenta
            // della luce e riducono i ridisegni rispetto ai 60 fps del display.
            final progress = (_controller.value * 80).floor() / 80;
            return CustomPaint(
              key: const ValueKey('twinkling-stars-layer'),
              painter: _TwinklingStarsPainter(
                progress,
                intensity: widget.intensity,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TwinklingStarsPainter extends CustomPainter {
  const _TwinklingStarsPainter(this.progress, {required this.intensity});

  final double progress;
  final double intensity;

  static const _stars = [
    (x: .145, y: .054, phase: .02, size: 1.0, warm: .18),
    (x: .705, y: .041, phase: .38, size: .92, warm: .72),
    (x: .765, y: .062, phase: .71, size: .78, warm: .42),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final fill = Paint()..style = PaintingStyle.fill;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (final star in _stars) {
      final waveA = .5 + .5 * sin((progress + star.phase) * pi * 2);
      final waveB =
          .5 + .5 * sin((progress * 1.73 + star.phase * 2.1) * pi * 2);
      final brightness = (.16 + .84 * (waveA * .72 + waveB * .28)).clamp(
        0.0,
        1.0,
      );
      final center = Offset(star.x * size.width, star.y * size.height);
      final color = Color.lerp(
        const Color(0xFFDCEBFF),
        const Color(0xFFFFF1D6),
        star.warm,
      )!;

      fill.color = color.withValues(
        alpha: (.055 + brightness * .10) * intensity,
      );
      canvas.drawCircle(center, (5.2 + brightness * 3.0) * star.size, fill);
      fill.color = color.withValues(
        alpha: (.22 + brightness * .68) * intensity,
      );
      canvas.drawCircle(center, (.9 + brightness * 1.05) * star.size, fill);

      if (brightness < .48) continue;
      final flare = ((brightness - .48) / .52).clamp(0.0, 1.0);
      final vertical = (3.8 + flare * 6.5) * star.size;
      final horizontal = vertical * .68;
      stroke
        ..strokeWidth = .55 + flare * .35
        ..color = color.withValues(alpha: (.16 + flare * .56) * intensity);
      canvas.drawLine(
        Offset(center.dx, center.dy - vertical),
        Offset(center.dx, center.dy + vertical),
        stroke,
      );
      canvas.drawLine(
        Offset(center.dx - horizontal, center.dy),
        Offset(center.dx + horizontal, center.dy),
        stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TwinklingStarsPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.intensity != intensity;
}

class _Star {
  const _Star({
    required this.x,
    required this.y,
    required this.radius,
    required this.phase,
    required this.speed,
    required this.speedB,
    required this.warmth,
    required this.bright,
  });

  final double x;
  final double y;
  final double radius;
  final double phase;
  final double speed;
  final double speedB;
  final double warmth;
  final bool bright;
}

class _StarsPainter extends CustomPainter {
  const _StarsPainter({
    required this.progress,
    required this.stars,
    required this.dim,
  });

  final double progress;
  final List<_Star> stars;
  final bool dim;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()..style = PaintingStyle.fill;
    final dimFactor = dim ? 0.42 : 1.0;

    for (final star in stars) {
      final horizon = star.y;
      final scintillation = 0.18 + horizon * 0.55;
      final waveA =
          0.5 + 0.5 * sin((progress * star.speed + star.phase) * 2 * pi);
      final waveB =
          0.5 +
          0.5 * sin((progress * star.speedB + star.phase * 1.37) * 2 * pi);
      final twinkle =
          (1 - scintillation) + scintillation * (0.55 * waveA + 0.45 * waveB);
      final alpha = (0.22 + 0.78 * twinkle) * dimFactor;
      if (alpha < 0.05) continue;

      final center = Offset(star.x * size.width, star.y * size.height);
      final color = Color.lerp(
        const Color(0xFFDBEAFE),
        const Color(0xFFFFF1D6),
        star.warmth,
      )!;
      paint.color = color.withValues(alpha: alpha);
      canvas.drawCircle(center, star.radius * (0.75 + 0.35 * twinkle), paint);

      if (star.bright && twinkle > 0.78 && !dim) {
        final spike = 3.2 + star.radius * 3.4 * ((twinkle - 0.78) / 0.22);
        paint
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 0.7
          ..color = color.withValues(alpha: alpha * 0.55);
        canvas.drawLine(
          Offset(center.dx, center.dy - spike),
          Offset(center.dx, center.dy + spike),
          paint,
        );
        canvas.drawLine(
          Offset(center.dx - spike * 0.7, center.dy),
          Offset(center.dx + spike * 0.7, center.dy),
          paint,
        );
        paint.style = PaintingStyle.fill;
      }
    }

    _paintMeteor(canvas, size, paint, dimFactor);
  }

  void _paintMeteor(Canvas canvas, Size size, Paint paint, double dimFactor) {
    if (dimFactor < 0.8) return;
    const start = 0.81;
    const end = 0.9;
    if (progress < start || progress > end) return;
    final t = (progress - start) / (end - start);
    final fade = t < 0.15 ? t / 0.15 : (t > 0.7 ? (1 - t) / 0.3 : 1.0);
    final head = Offset(
      size.width * (0.12 + t * 0.46),
      size.height * (0.14 + t * 0.22),
    );
    final tail = Offset(head.dx - 42 - t * 18, head.dy - 18 - t * 10);
    paint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.4
      ..color = Colors.white.withValues(alpha: 0.55 * fade);
    canvas.drawLine(tail, head, paint);
    paint
      ..style = PaintingStyle.fill
      ..color = Colors.white.withValues(alpha: 0.85 * fade);
    canvas.drawCircle(head, 1.4, paint);
  }

  @override
  bool shouldRepaint(covariant _StarsPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.dim != dim;
}
