import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/weather_models.dart';

class WeatherScene extends StatelessWidget {
  const WeatherScene({
    super.key,
    required this.theme,
    this.orbTop = 0.07,
    this.animationsEnabled = true,
    this.isDaylight,
    this.cloudCover = 0,
    this.weatherCode = 0,
    this.windSpeed = 0,
    this.celestialOrbVisible = true,
    this.celestialOrbOnLeft = false,
    this.cloudLayersVisible = true,
    this.dawnAmount = 0,
    this.sunsetAmount = 0,
    this.twilightAmount = 0,
  });

  final WeatherTheme theme;
  final double orbTop;
  final bool animationsEnabled;
  final bool? isDaylight;
  final int cloudCover;
  final int weatherCode;
  final int windSpeed;
  final bool celestialOrbVisible;
  final bool celestialOrbOnLeft;
  final bool cloudLayersVisible;
  final double dawnAmount;
  final double sunsetAmount;
  final double twilightAmount;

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
    final twilight = twilightAmount.clamp(0.0, 1.0);
    final dawn = dawnAmount.clamp(0.0, 1.0);
    final sunset = sunsetAmount.clamp(0.0, 1.0);
    final nightElementsOpacity = pow(1 - twilight, 2).toDouble();
    final gradient = _skyGradient(spec.gradient, theme, dawn, sunset);
    final crossFadeClearNight = twilight > 0 && theme == WeatherTheme.night;
    final attenuateWeatherTexture =
        twilight > 0 &&
        {
          WeatherTheme.partlyCloudyNight,
          WeatherTheme.cloudyNight,
          WeatherTheme.rainy,
          WeatherTheme.stormy,
          WeatherTheme.snowy,
          WeatherTheme.foggy,
        }.contains(theme);
    final weatherTextureFactor = switch (theme) {
      WeatherTheme.sunny => (cloudCover / 15).clamp(0.0, 1.0),
      WeatherTheme.partlyCloudy ||
      WeatherTheme.partlyCloudyNight => (cloudCover / 65).clamp(.18, 1.0),
      WeatherTheme.cloudy ||
      WeatherTheme.cloudyNight => (cloudCover / 100).clamp(.62, 1.0),
      _ => 1.0,
    };
    final baseAssetOpacity = spec.assetOpacity * weatherTextureFactor;
    final backgroundAssetOpacity = crossFadeClearNight
        ? baseAssetOpacity * (1 - twilight)
        : attenuateWeatherTexture
        ? baseAssetOpacity * (1 - .62 * twilight)
        : baseAssetOpacity;
    final overlayOpacity = spec.overlayOpacity * (1 - .82 * twilight);
    // Il cielo può assumere i colori dell'alba prima dell'evento astronomico,
    // ma il disco solare deve comparire solo quando il provider segnala giorno.
    final showSun =
        daylight &&
        celestialOrbVisible &&
        (theme == WeatherTheme.sunny ||
            theme == WeatherTheme.partlyCloudy ||
            theme == WeatherTheme.sunrise ||
            theme == WeatherTheme.sunset);
    final showMoon = isNight && celestialOrbVisible;
    final showStars =
        theme == WeatherTheme.night ||
        theme == WeatherTheme.partlyCloudyNight ||
        theme == WeatherTheme.cloudyNight ||
        theme == WeatherTheme.sunsetGlow;
    final clouds = _CloudBank.forTheme(
      theme,
      cloudCover: cloudCover,
      windSpeed: windSpeed,
    );

    final media = MediaQuery.of(context);
    final transitionDuration = media.disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 650);
    final compactScene = media.size.width <= 620;
    final minOrbTop = media.padding.top + (showSun ? 8 : 12);
    final orbSize = showSun
        ? (compactScene ? 126.0 : 150.0)
        : (compactScene ? 92.0 : 112.0);
    final orbTopPx = max(minOrbTop, media.size.height * orbTop - orbSize * .10);
    // Sole e Luna condividono una corsia verticale sul lato scelto dalla
    // schermata. Una piccola porzione resta oltre il bordo, come un astro che
    // entra ed esce dall'inquadratura, mentre la quota segue l'ora.
    final orbRightPx = compactScene ? -orbSize * (showMoon ? .18 : .24) : 18.0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: gradient.first.computeLuminance() < .4
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: AnimatedContainer(
        duration: transitionDuration,
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: gradient,
          ),
        ),
        child: TickerMode(
          key: const ValueKey('scene-animation-ticker-mode'),
          enabled: animationsEnabled && !media.disableAnimations,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (spec.backgroundAsset != null)
                AnimatedOpacity(
                  duration: transitionDuration,
                  opacity: backgroundAssetOpacity,
                  child: Image.asset(
                    '$_assetBase/${spec.backgroundAsset}',
                    fit: BoxFit.cover,
                    color: spec.tint,
                    colorBlendMode: spec.tint == null
                        ? BlendMode.srcOver
                        : BlendMode.modulate,
                  ),
                ),
              if (crossFadeClearNight)
                AnimatedOpacity(
                  key: const ValueKey('twilight-sky-layer'),
                  duration: transitionDuration,
                  opacity: .72 * twilight,
                  child: Image.asset(
                    '$_assetBase/cielo_tramonto.png',
                    fit: BoxFit.cover,
                  ),
                ),
              if (showStars)
                _StarsLayer(
                  key: ValueKey('stars-$theme'),
                  dense: theme == WeatherTheme.night,
                  dim:
                      theme != WeatherTheme.night &&
                      theme != WeatherTheme.sunsetGlow,
                  opacity: nightElementsOpacity,
                ),
              if (theme == WeatherTheme.night ||
                  theme == WeatherTheme.sunsetGlow)
                _TwinklingStarsLayer(
                  intensity:
                      (theme == WeatherTheme.sunsetGlow ? .56 : 1) *
                      nightElementsOpacity,
                ),
              if (showSun || showMoon)
                AnimatedPositioned(
                  key: ValueKey(showMoon ? 'moon-position' : 'sun-position'),
                  duration: const Duration(seconds: 1),
                  curve: Curves.linear,
                  left: celestialOrbOnLeft ? orbRightPx : null,
                  right: celestialOrbOnLeft ? null : orbRightPx,
                  top: orbTopPx,
                  child: _CelestialOrb(
                    key: ValueKey(showMoon ? 'moon' : 'sun'),
                    asset: showMoon
                        ? 'luna_realistica_dettagliata.png'
                        : 'sole_senzasfondo.png',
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
                    opacity: showMoon ? nightElementsOpacity : 1,
                  ),
                ),
              if (cloudLayersVisible && clouds != null)
                _DriftingCloudsLayer(
                  key: ValueKey('clouds-$theme'),
                  bank: clouds,
                ),
              if (theme == WeatherTheme.rainy)
                _RainLayer(
                  key: const ValueKey('rainy-layer'),
                  intensity: _precipitationIntensity(weatherCode),
                  windSpeed: windSpeed,
                ),
              if (theme == WeatherTheme.stormy)
                _RainLayer(
                  key: const ValueKey('storm-rain-layer'),
                  intensity: 1,
                  windSpeed: windSpeed,
                  heavy: true,
                ),
              if (theme == WeatherTheme.snowy)
                _SnowLayer(intensity: _snowIntensity(weatherCode)),
              if (theme == WeatherTheme.foggy || theme == WeatherTheme.snowy)
                _FogLayer(heavy: theme == WeatherTheme.foggy),
              if (theme == WeatherTheme.stormy) const _LightningLayer(),
              Container(color: Colors.black.withValues(alpha: overlayOpacity)),
            ],
          ),
        ),
      ),
    );
  }
}

List<Color> _skyGradient(
  List<Color> base,
  WeatherTheme theme,
  double dawnAmount,
  double sunsetAmount,
) {
  var result = _sampleGradient(base, 4);
  if (dawnAmount > 0) {
    result = _blendGradient(result, _dawnPalette(theme), sqrt(dawnAmount));
  }
  if (sunsetAmount > 0) {
    result = _blendGradient(
      result,
      _twilightPalette(theme),
      sqrt(sunsetAmount),
    );
  }
  return result;
}

List<Color> _blendGradient(List<Color> from, List<Color> to, double amount) =>
    List.generate(
      from.length,
      (index) => Color.lerp(from[index], to[index], amount)!,
      growable: false,
    );

List<Color> _sampleGradient(List<Color> colors, int count) {
  if (colors.length == count) return colors;
  return List.generate(count, (index) {
    final position = index / (count - 1) * (colors.length - 1);
    final left = position.floor();
    final right = min(left + 1, colors.length - 1);
    return Color.lerp(colors[left], colors[right], position - left)!;
  }, growable: false);
}

List<Color> _twilightPalette(WeatherTheme theme) {
  switch (theme) {
    case WeatherTheme.rainy:
    case WeatherTheme.stormy:
      return const [
        Color(0xFF17243B),
        Color(0xFF44384E),
        Color(0xFF79505B),
        Color(0xFF9A6257),
      ];
    case WeatherTheme.cloudy:
    case WeatherTheme.cloudyNight:
    case WeatherTheme.foggy:
      return const [
        Color(0xFF35445E),
        Color(0xFF62566E),
        Color(0xFF947078),
        Color(0xFFB98573),
      ];
    case WeatherTheme.snowy:
      return const [
        Color(0xFF3C496B),
        Color(0xFF716783),
        Color(0xFFA9899A),
        Color(0xFFD0A89A),
      ];
    default:
      return const [
        Color(0xFF20345F),
        Color(0xFF5A4675),
        Color(0xFFA65368),
        Color(0xFFE17858),
      ];
  }
}

List<Color> _dawnPalette(WeatherTheme theme) {
  switch (theme) {
    case WeatherTheme.rainy:
    case WeatherTheme.stormy:
      return const [
        Color(0xFF101A31),
        Color(0xFF3B4963),
        Color(0xFF79677B),
        Color(0xFFB78B7D),
      ];
    case WeatherTheme.cloudy:
    case WeatherTheme.cloudyNight:
    case WeatherTheme.foggy:
      return const [
        Color(0xFF24324F),
        Color(0xFF5C5974),
        Color(0xFFA0798B),
        Color(0xFFD9A489),
      ];
    case WeatherTheme.snowy:
      return const [
        Color(0xFF334467),
        Color(0xFF72718F),
        Color(0xFFB59AAA),
        Color(0xFFE1BEA4),
      ];
    default:
      return const [
        Color(0xFF102B5B),
        Color(0xFF5E4E82),
        Color(0xFFC8758B),
        Color(0xFFFFB77B),
      ];
  }
}

double _precipitationIntensity(int code) {
  if ([51, 56].contains(code)) return .3;
  if ([53, 61, 66, 80].contains(code)) return .52;
  if ([55, 57, 63, 67, 81].contains(code)) return .74;
  if ([65, 82].contains(code)) return 1;
  return .58;
}

double _snowIntensity(int code) {
  if ([71, 77, 85].contains(code)) return .42;
  if (code == 73) return .68;
  if ([75, 86].contains(code)) return 1;
  return .62;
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
    this.opacity = 1,
  });

  final String asset;
  final Color glowColor;
  final bool showRays;
  final bool warmRays;
  final double opacity;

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
    final compactScene = MediaQuery.sizeOf(context).width <= 620;
    final size = widget.showRays
        ? (compactScene ? 126.0 : 150.0)
        : (compactMoon ? 92.0 : 112.0);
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
                  return _buildOrb(size, pulse);
                },
              )
            : orb,
      ),
    );
  }

  Widget _buildOrb(double size, double pulse) {
    // La Luna usa un ritaglio aderente al disco: restano visibili i crateri,
    // senza il rettangolo esterno e senza aggiungere un alone artificiale.
    final contrast = widget.showRays ? 1.34 : 1.18;
    final brightness = widget.showRays ? 28.0 : 5.0;
    final coreScale = widget.showRays ? .82 : .96;
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          key: ValueKey(widget.showRays ? 'sun-core' : 'moon-core'),
          width: size * coreScale,
          height: size * coreScale,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: widget.showRays
                ? RadialGradient(
                    colors: [
                      const Color(0xFFFFFFFF).withValues(alpha: .96),
                      const Color(0xFFFFF3B0).withValues(alpha: .88),
                      const Color(0xFFFFD54F).withValues(alpha: .38),
                      Colors.transparent,
                    ],
                    stops: const [0, .28, .68, 1],
                  )
                : null,
            boxShadow: widget.showRays
                ? [
                    BoxShadow(
                      color: widget.glowColor.withValues(
                        alpha: (0.58 + 0.28 * pulse) * widget.opacity,
                      ),
                      blurRadius: 32 + 14 * pulse,
                      spreadRadius: 7 + 4 * pulse,
                    ),
                    BoxShadow(
                      color: Colors.white.withValues(
                        alpha: .30 * widget.opacity,
                      ),
                      blurRadius: 14,
                      spreadRadius: 1,
                    ),
                  ]
                : const [],
          ),
          child: ColorFiltered(
            key: ValueKey(
              widget.showRays
                  ? 'sun-brightness-filter'
                  : 'moon-brightness-filter',
            ),
            colorFilter: ColorFilter.matrix([
              contrast,
              0,
              0,
              0,
              brightness,
              0,
              contrast,
              0,
              0,
              brightness,
              0,
              0,
              contrast,
              0,
              brightness,
              0,
              0,
              0,
              1,
              0,
            ]),
            child: widget.showRays
                ? Image.asset(
                    key: const ValueKey('sun-realistic-image'),
                    'assets/condizioni_atmosferiche/${widget.asset}',
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                    opacity: AlwaysStoppedAnimation(widget.opacity),
                  )
                : ClipOval(
                    key: const ValueKey('moon-realistic-crop'),
                    child: Transform.scale(
                      key: const ValueKey('moon-realistic-scale'),
                      scale: 1.35,
                      child: Image.asset(
                        key: const ValueKey('moon-realistic-image'),
                        'assets/condizioni_atmosferiche/${widget.asset}',
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.high,
                        opacity: AlwaysStoppedAnimation(widget.opacity),
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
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

  static _CloudBank? forTheme(
    WeatherTheme theme, {
    required int cloudCover,
    required int windSpeed,
  }) {
    final coverage = (cloudCover.clamp(0, 100) / 100).toDouble();
    final windFactor = .72 + windSpeed.clamp(0, 65) / 65 * .7;
    switch (theme) {
      case WeatherTheme.sunrise:
      case WeatherTheme.sunset:
      case WeatherTheme.sunsetGlow:
        if (cloudCover <= 15) return null;
        return _CloudBank(
          count: 2 + (coverage * 5).round(),
          opacity: 0.2 + coverage * 0.22,
          speed: 0.2 * windFactor,
          color: theme == WeatherTheme.sunrise
              ? const Color(0xFFFFE4D6)
              : const Color(0xFFE9D5FF),
          night: theme == WeatherTheme.sunsetGlow,
        );
      case WeatherTheme.partlyCloudy:
        return _CloudBank(
          count: max(2, (coverage * 7).round()),
          opacity: .24 + coverage * .28,
          speed: .34 * windFactor,
          color: const Color(0xFFF8FAFC),
          night: false,
        );
      case WeatherTheme.cloudy:
        return _CloudBank(
          count: 5 + (coverage * 4).round(),
          opacity: .36 + coverage * .18,
          speed: .25 * windFactor,
          color: const Color(0xFFE2E8F0),
          night: false,
        );
      case WeatherTheme.partlyCloudyNight:
        return _CloudBank(
          count: max(2, (coverage * 7).round()),
          opacity: .2 + coverage * .2,
          speed: .22 * windFactor,
          color: const Color(0xFF94A3B8),
          night: true,
        );
      case WeatherTheme.cloudyNight:
        return _CloudBank(
          count: 5 + (coverage * 3).round(),
          opacity: .26 + coverage * .14,
          speed: .18 * windFactor,
          color: const Color(0xFF64748B),
          night: true,
        );
      case WeatherTheme.rainy:
        return _CloudBank(
          count: 5 + (coverage * 3).round(),
          opacity: .3 + coverage * .1,
          speed: .28 * windFactor,
          color: const Color(0xFF94A3B8),
          night: true,
        );
      case WeatherTheme.stormy:
        return _CloudBank(
          count: 7 + (coverage * 3).round(),
          opacity: .38 + coverage * .1,
          speed: .42 * windFactor,
          color: const Color(0xFF475569),
          night: true,
        );
      case WeatherTheme.snowy:
        return _CloudBank(
          count: 4 + (coverage * 3).round(),
          opacity: .28 + coverage * .12,
          speed: .15 * windFactor,
          color: const Color(0xFFF1F5F9),
          night: false,
        );
      case WeatherTheme.foggy:
        return _CloudBank(
          count: 4,
          opacity: 0.22,
          speed: .1 * windFactor,
          color: const Color(0xFFE2E8F0),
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
  late List<_DriftCloud> _clouds;
  _CloudAtlas? _atlas;
  double _pixelRatio = 1;
  var _completedCycles = 0;

  @override
  void initState() {
    super.initState();
    _generateClouds();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 40),
    )..addStatusListener(_continueDrift);
    _controller.forward();
  }

  void _generateClouds() {
    final random = Random(
      widget.bank.count * 17 + (widget.bank.opacity * 100).round(),
    );
    _clouds = List.generate(
      widget.bank.count,
      (index) => _DriftCloud.generate(random, index, widget.bank),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Le sfumature sono morbide: oltre 2 pixel per punto non acquistano
    // dettaglio visibile, ma la memoria della texture crescerebbe al quadrato.
    final ratio = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0);
    if (_atlas == null || ratio != _pixelRatio) {
      _pixelRatio = ratio;
      _updateAtlas();
    }
  }

  @override
  void didUpdateWidget(covariant _DriftingCloudsLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.bank;
    final current = widget.bank;
    if (previous.count != current.count ||
        previous.opacity != current.opacity ||
        previous.speed != current.speed ||
        previous.color != current.color) {
      _generateClouds();
      _updateAtlas();
    }
  }

  void _updateAtlas() {
    final previous = _atlas;
    _atlas = _CloudAtlas.create(_clouds, widget.bank.color, _pixelRatio);
    previous?.image.dispose();
  }

  void _continueDrift(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    _completedCycles++;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_continueDrift);
    _controller.dispose();
    _atlas?.image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, __) {
            final progress = _completedCycles + _controller.value;
            return CustomPaint(
              key: const ValueKey('drifting-clouds-layer'),
              painter: _CloudsPainter(
                progress: progress,
                clouds: _clouds,
                atlas: _atlas!,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _CloudsPainter extends CustomPainter {
  const _CloudsPainter({
    required this.progress,
    required this.clouds,
    required this.atlas,
  });

  final double progress;
  final List<_DriftCloud> clouds;
  final _CloudAtlas atlas;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()..filterQuality = FilterQuality.low;
    // Anche le nuvole più grandi devono uscire interamente prima di rientrare
    // dal lato opposto, altrimenti il riciclo risulta visibile come uno scatto.
    final span = size.width + _CloudAtlas.bounds.width;

    for (var index = 0; index < clouds.length; index++) {
      final cloud = clouds[index];
      final cycle = (cloud.phase + progress * cloud.speed) % 1.0;
      final x = cycle * span - _CloudAtlas.bounds.width / 2;
      final y = cloud.y * size.height;
      final destination = _CloudAtlas.bounds.shift(Offset(x, y));
      if (!destination.overlaps(Offset.zero & size)) continue;
      canvas.drawImageRect(
        atlas.image,
        atlas.sources[index],
        destination,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CloudsPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.atlas != atlas;
}

// Conserva esattamente forme, ombre e luci delle nuvole in una sola texture.
// Le 18 ovali sfumate per nuvola vengono rasterizzate una volta, non durante
// ogni fotogramma dello scroll. Rimane soltanto da spostare le immagini.
class _CloudAtlas {
  const _CloudAtlas(this.image, this.sources);

  final ui.Image image;
  final List<Rect> sources;
  static const bounds = Rect.fromLTWH(-224, -136, 448, 240);

  factory _CloudAtlas.create(
    List<_DriftCloud> clouds,
    Color color,
    double pixelRatio,
  ) {
    const columns = 2;
    final rows = (clouds.length / columns).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(pixelRatio);
    final sources = <Rect>[];
    for (var index = 0; index < clouds.length; index++) {
      final cloud = clouds[index];
      final tile = Rect.fromLTWH(
        (index % columns) * bounds.width,
        (index ~/ columns) * bounds.height,
        bounds.width,
        bounds.height,
      );
      sources.add(
        Rect.fromLTRB(
          tile.left * pixelRatio,
          tile.top * pixelRatio,
          tile.right * pixelRatio,
          tile.bottom * pixelRatio,
        ),
      );
      canvas.save();
      canvas.clipRect(tile);
      canvas.translate(tile.left - bounds.left, tile.top - bounds.top);
      _drawCloud(
        canvas,
        Offset.zero,
        cloud.scale,
        cloud.puffSeed,
        Paint()..color = color.withValues(alpha: cloud.opacity),
      );
      canvas.restore();
    }
    final picture = recorder.endRecording();
    try {
      return _CloudAtlas(
        picture.toImageSync(
          (columns * bounds.width * pixelRatio).ceil(),
          (rows * bounds.height * pixelRatio).ceil(),
        ),
        sources,
      );
    } finally {
      picture.dispose();
    }
  }

  static void _drawCloud(
    Canvas canvas,
    Offset center,
    double scale,
    int seed,
    Paint paint,
  ) {
    final random = Random(seed);
    final width = (150 + random.nextDouble() * 70) * scale;
    final height = (46 + random.nextDouble() * 18) * scale;
    final puffs = <Rect>[
      Rect.fromCenter(center: center, width: width, height: height),
      for (var index = 0; index < 6; index++)
        Rect.fromCenter(
          center:
              center +
              Offset(
                width * (-.36 + index * .145),
                -height * (.08 + random.nextDouble() * .34),
              ),
          width: width * (.26 + random.nextDouble() * .2),
          height: height * (.62 + random.nextDouble() * .55),
        ),
    ];

    final baseColor = paint.color;
    final shadowPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = const Color(0xFF0F172A).withValues(alpha: baseColor.a * .18)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 7 * scale);
    for (final puff in puffs) {
      canvas.drawOval(puff.shift(Offset(0, height * .12)), shadowPaint);
    }

    final bodyPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = baseColor
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.8 * scale);
    for (final puff in puffs) {
      canvas.drawOval(puff, bodyPaint);
    }

    final highlightPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = Color.lerp(
        baseColor,
        Colors.white,
        .48,
      )!.withValues(alpha: baseColor.a * .34)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3.2 * scale);
    for (final puff in puffs.skip(1).take(4)) {
      canvas.drawOval(
        Rect.fromCenter(
          center: puff.center.translate(0, -puff.height * .16),
          width: puff.width * .72,
          height: puff.height * .42,
        ),
        highlightPaint,
      );
    }
  }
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
  const _RainLayer({
    super.key,
    required this.intensity,
    required this.windSpeed,
    this.heavy = false,
  });

  final double intensity;
  final int windSpeed;
  final bool heavy;

  @override
  State<_RainLayer> createState() => _RainLayerState();
}

class _RainLayerState extends State<_RainLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_RainStreak> _streaks;
  late final List<_RainSplash> _splashes;
  _RainAtlas? _atlas;

  @override
  void initState() {
    super.initState();
    final random = Random(7);
    // L'immagine di fondo contiene già una trama di pioggia: un numero più
    // contenuto di elementi animati mantiene la profondità senza saturare la
    // GPU durante lo scroll dei pannelli traslucidi.
    final streakCount = widget.heavy ? 108 : 84;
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
    _atlas?.image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        if (!height.isFinite || height <= 0) return const SizedBox.shrink();
        final previous = _atlas;
        if (previous == null ||
            previous.height != height ||
            previous.requestedRatio != ratio ||
            previous.intensity != widget.intensity ||
            previous.windSpeed != widget.windSpeed) {
          _atlas = _RainAtlas.create(
            _streaks,
            height: height,
            pixelRatio: ratio,
            intensity: widget.intensity,
            windSpeed: widget.windSpeed,
          );
          previous?.image.dispose();
        }
        return IgnorePointer(
          child: RepaintBoundary(
            key: const ValueKey('rain-repaint-boundary'),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (_, __) => CustomPaint(
                key: const ValueKey('rain-particles'),
                painter: _RainPainter(
                  progress: _controller.value,
                  streaks: _streaks,
                  splashes: _splashes,
                  intensity: widget.intensity,
                  windSpeed: widget.windSpeed,
                  atlas: _atlas!,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// Una sola chiamata di disegno per tutte le gocce. L'atlante conserva le
// larghezze, le opacità e le inclinazioni originali, senza ridurre la pioggia.
class _RainAtlas {
  _RainAtlas({
    required this.image,
    required this.sources,
    required this.height,
    required this.requestedRatio,
    required this.pixelRatio,
    required this.intensity,
    required this.windSpeed,
  }) : transforms = Float32List(sources.length);

  final ui.Image image;
  final Float32List sources;
  final Float32List transforms;
  final double height;
  final double requestedRatio;
  final double pixelRatio;
  final double intensity;
  final int windSpeed;
  static const padding = 2.0;

  factory _RainAtlas.create(
    List<_RainStreak> streaks, {
    required double height,
    required double pixelRatio,
    required double intensity,
    required int windSpeed,
  }) {
    final effectiveIntensity = intensity.clamp(.2, 1.0);
    final visible = max(16, (streaks.length * effectiveIntensity).round());
    final windSlant = .62 + windSpeed.clamp(0, 70) / 70 * 1.2;
    final tileWidth =
        (streaks
                    .take(visible)
                    .map((s) => s.length * height * s.slant * windSlant)
                    .reduce(max) +
                padding * 2)
            .ceil();
    final tileHeight =
        (streaks.take(visible).map((s) => s.length * height).reduce(max) +
                padding * 2)
            .ceil();
    final columns = sqrt(visible * tileHeight / tileWidth).ceil();
    final rows = (visible / columns).ceil();
    // Anche su finestre molto alte la texture resta entro 16 MiB.
    final ratio = min(
      pixelRatio,
      2048 / max(columns * tileWidth, rows * tileHeight),
    );
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(ratio);
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final sources = Float32List(visible * 4);
    for (var index = 0; index < visible; index++) {
      final streak = streaks[index];
      final x = (index % columns) * tileWidth.toDouble();
      final y = (index ~/ columns) * tileHeight.toDouble();
      sources.setRange(index * 4, index * 4 + 4, [
        x * ratio,
        y * ratio,
        (x + tileWidth) * ratio,
        (y + tileHeight) * ratio,
      ]);
      paint
        ..color = const Color(0xFFE8F1FA).withValues(
          alpha:
              (streak.opacity < .12 ? streak.opacity * .78 : streak.opacity) *
              (.62 + effectiveIntensity * .38),
        )
        ..strokeWidth = streak.opacity < .12
            ? streak.width * .82
            : streak.width;
      final start = Offset(x + padding, y + padding);
      final length = streak.length * height;
      canvas.drawLine(
        start,
        start + Offset(length * streak.slant * windSlant, length),
        paint,
      );
    }
    final picture = recorder.endRecording();
    try {
      return _RainAtlas(
        image: picture.toImageSync(
          (columns * tileWidth * ratio).ceil(),
          (rows * tileHeight * ratio).ceil(),
        ),
        sources: sources,
        height: height,
        requestedRatio: pixelRatio,
        pixelRatio: ratio,
        intensity: intensity,
        windSpeed: windSpeed,
      );
    } finally {
      picture.dispose();
    }
  }
}

class _RainPainter extends CustomPainter {
  const _RainPainter({
    required this.progress,
    required this.streaks,
    required this.splashes,
    required this.intensity,
    required this.windSpeed,
    required this.atlas,
  });

  final double progress;
  final List<_RainStreak> streaks;
  final List<_RainSplash> splashes;
  final double intensity;
  final int windSpeed;
  final _RainAtlas atlas;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final travel = size.height + 90;
    final effectiveIntensity = intensity.clamp(.2, 1.0);
    final visibleStreaks = atlas.sources.length ~/ 4;
    for (var index = 0; index < visibleStreaks; index++) {
      final streak = streaks[index];
      final cycle = (progress * streak.speed + streak.phase) % 1.0;
      final length = streak.length * size.height;
      final y = cycle * travel - length;
      final x =
          (streak.x * size.width + cycle * streak.slant * size.height * 0.22) %
              (size.width + 48) -
          24;
      final offset = index * 4;
      atlas.transforms[offset] = 1 / atlas.pixelRatio;
      atlas.transforms[offset + 1] = 0;
      atlas.transforms[offset + 2] = x - _RainAtlas.padding;
      atlas.transforms[offset + 3] = y - _RainAtlas.padding;
    }
    canvas.drawRawAtlas(
      atlas.image,
      atlas.transforms,
      atlas.sources,
      null,
      null,
      null,
      Paint()..filterQuality = FilterQuality.low,
    );

    final splashFill = Paint()..style = PaintingStyle.fill;
    final splashStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;

    final visibleSplashes = (splashes.length * effectiveIntensity).round();
    for (final splash in splashes.take(visibleSplashes)) {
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
      oldDelegate.progress != progress ||
      oldDelegate.intensity != intensity ||
      oldDelegate.windSpeed != windSpeed ||
      oldDelegate.atlas != atlas;
}

class _SnowLayer extends StatefulWidget {
  const _SnowLayer({required this.intensity});

  final double intensity;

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
      child: RepaintBoundary(
        key: const ValueKey('snow-repaint-boundary'),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, __) => CustomPaint(
            painter: _SnowPainter(
              _controller.value,
              intensity: widget.intensity,
            ),
          ),
        ),
      ),
    );
  }
}

class _SnowPainter extends CustomPainter {
  const _SnowPainter(this.progress, {required this.intensity});

  final double progress;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    final flakeCount = 32 + (intensity.clamp(0.0, 1.0) * 72).round();
    for (var i = 0; i < flakeCount; i++) {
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
      oldDelegate.progress != progress || oldDelegate.intensity != intensity;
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
    duration: const Duration(seconds: 11),
  )..repeat();
  late final List<_LightningStrike> _strikes;

  @override
  void initState() {
    super.initState();
    final random = Random(21);
    _strikes = List.generate(
      3,
      (index) => _LightningStrike.generate(random, index),
    );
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
          var intensity = 0.0;
          var strikeIndex = 0;

          void considerStrike(int index, double candidate) {
            if (candidate <= intensity) return;
            intensity = candidate;
            strikeIndex = index;
          }

          considerStrike(
            0,
            max(
              _lightningPulse(t, .170, .182),
              _lightningPulse(t, .188, .197) * .34,
            ),
          );
          considerStrike(
            1,
            max(
              _lightningPulse(t, .531, .544),
              _lightningPulse(t, .551, .559) * .25,
            ),
          );
          considerStrike(2, _lightningPulse(t, .879, .890) * .78);

          if (intensity <= 0) return const SizedBox.expand();
          return CustomPaint(
            key: const ValueKey('lightning-strike'),
            painter: _LightningPainter(
              intensity: intensity.clamp(0.0, 1.0),
              strike: _strikes[strikeIndex],
            ),
          );
        },
      ),
    );
  }
}

double _lightningPulse(double value, double start, double end) {
  if (value <= start || value >= end) return 0;
  final progress = (value - start) / (end - start);
  if (progress < .2) {
    return Curves.easeOutCubic.transform(progress / .2);
  }
  final fade = 1 - ((progress - .2) / .8);
  return pow(fade.clamp(0.0, 1.0), 2.2).toDouble();
}

class _LightningStrike {
  const _LightningStrike({required this.main, required this.branches});

  factory _LightningStrike.generate(Random random, int index) {
    const origins = [.30, .57, .77];
    final main = <Offset>[Offset(origins[index], .006)];
    var x = main.first.dx;
    var y = main.first.dy;

    // Several tight zig-zags remain visible in the narrow strip of sky above
    // the weather panel. The remainder continues naturally behind the panel.
    for (var i = 0; i < 13; i++) {
      final upperSky = i < 5;
      final direction = (i + index).isEven ? 1.0 : -1.0;
      final lateral = upperSky
          ? .026 + random.nextDouble() * .028
          : .018 + random.nextDouble() * .055;
      x += direction * lateral + (random.nextDouble() - .5) * .016;
      y += upperSky
          ? .009 + random.nextDouble() * .004
          : .065 + random.nextDouble() * .035;
      main.add(Offset(x.clamp(.08, .92), y.clamp(0.0, .96)));
    }

    final branches = <List<Offset>>[];
    for (final branchStart in [2, 4, 7]) {
      final branch = <Offset>[main[branchStart]];
      var branchX = branch.first.dx;
      var branchY = branch.first.dy;
      final direction = (branchStart + index).isEven ? 1.0 : -1.0;
      final segments = branchStart < 5 ? 3 : 2;
      for (var i = 0; i < segments; i++) {
        branchX += direction * (.024 + random.nextDouble() * .032);
        branchY += branchStart < 5
            ? .008 + random.nextDouble() * .006
            : .035 + random.nextDouble() * .025;
        branch.add(Offset(branchX.clamp(.06, .94), branchY.clamp(0.0, .97)));
      }
      branches.add(branch);
    }
    return _LightningStrike(main: main, branches: branches);
  }

  final List<Offset> main;
  final List<List<Offset>> branches;
}

class _LightningPainter extends CustomPainter {
  const _LightningPainter({required this.intensity, required this.strike});

  final double intensity;
  final _LightningStrike strike;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final origin = Offset(
      strike.main.first.dx * size.width,
      strike.main.first.dy * size.height,
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = const Color(0xFFE8F3FF).withValues(alpha: .055 * intensity),
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          center: Alignment(strike.main.first.dx * 2 - 1, -.92),
          radius: .72,
          colors: [
            const Color(0xFFCFE8FF).withValues(alpha: .24 * intensity),
            const Color(0xFF93C5FD).withValues(alpha: .07 * intensity),
            Colors.transparent,
          ],
          stops: const [0, .35, 1],
        ).createShader(Offset.zero & size),
    );

    final outerGlow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9)
      ..color = const Color(0xFF93C5FD).withValues(alpha: .46 * intensity);
    final innerGlow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFFDCEEFF).withValues(alpha: .72 * intensity);
    final core = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white.withValues(alpha: .98 * intensity);

    Path pathFor(List<Offset> points) {
      final path = Path()
        ..moveTo(points.first.dx * size.width, points.first.dy * size.height);
      for (final point in points.skip(1)) {
        path.lineTo(point.dx * size.width, point.dy * size.height);
      }
      return path;
    }

    final mainPath = pathFor(strike.main);
    canvas.drawPath(mainPath, outerGlow);
    canvas.drawPath(mainPath, innerGlow);
    canvas.drawPath(mainPath, core);

    for (final branch in strike.branches) {
      final branchPath = pathFor(branch);
      canvas.drawPath(
        branchPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
          ..color = const Color(0xFFAED7FF).withValues(alpha: .32 * intensity),
      );
      canvas.drawPath(
        branchPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.25
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white.withValues(alpha: .72 * intensity),
      );
    }

    canvas.drawCircle(
      origin,
      4 + 5 * intensity,
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
        ..color = Colors.white.withValues(alpha: .55 * intensity),
    );
  }

  @override
  bool shouldRepaint(covariant _LightningPainter oldDelegate) =>
      oldDelegate.intensity != intensity || oldDelegate.strike != strike;
}

class _StarsLayer extends StatefulWidget {
  const _StarsLayer({
    super.key,
    this.dense = true,
    this.dim = false,
    this.opacity = 1,
  });

  final bool dense;
  final bool dim;
  final double opacity;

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
      var x = random.nextDouble();
      var y = topBand
          ? 0.012 + random.nextDouble() * 0.075
          : 0.07 + random.nextDouble() * 0.62;
      const animatedStars = [
        Offset(.245, .054),
        Offset(.705, .041),
        Offset(.765, .062),
      ];
      for (var attempt = 0; attempt < 8; attempt++) {
        final overlaps = animatedStars.any(
          (star) => (Offset(x, y) - star).distance < .038,
        );
        if (!overlaps) break;
        x = random.nextDouble();
        y = topBand
            ? 0.012 + random.nextDouble() * 0.075
            : 0.07 + random.nextDouble() * 0.62;
      }
      return _Star(
        x: x,
        y: y,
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
          key: const ValueKey('static-stars-layer'),
          painter: _StarsPainter(
            progress: .37,
            stars: _stars,
            dim: widget.dim,
            opacity: widget.opacity,
          ),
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
    (x: .245, y: .054, phase: .02, size: 1.0, warm: .18),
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
    required this.opacity,
  });

  final double progress;
  final List<_Star> stars;
  final bool dim;
  final double opacity;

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
      final alpha = (0.22 + 0.78 * twinkle) * dimFactor * opacity;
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

    _paintMeteor(canvas, size, paint, dimFactor * opacity);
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
      oldDelegate.progress != progress ||
      oldDelegate.dim != dim ||
      oldDelegate.opacity != opacity;
}
