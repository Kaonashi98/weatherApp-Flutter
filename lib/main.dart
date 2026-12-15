import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/app_strings.dart';
import 'screens/weather_screen.dart';
import 'services/app_language_store.dart';
import 'services/favorite_cities_store.dart';
import 'services/device_location_service.dart';
import 'services/recent_cities_store.dart';
import 'services/weather_service.dart';
import 'services/weather_cache_store.dart';
import 'services/weather_units_store.dart';
import 'services/weather_widget_service.dart';
import 'services/startup_city_store.dart';
import 'services/startup_city_hint_store.dart';
import 'services/v5_feature_hints_store.dart';
import 'services/whats_new_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(await WeatherApp.forStartup(AppLanguageStore()));
}

class WeatherApp extends StatefulWidget {
  const WeatherApp({
    super.key,
    this.recentCitiesRepository,
    this.weatherService,
    this.favoriteCitiesRepository,
    this.appLanguageRepository,
    this.weatherUnitsRepository,
    this.deviceLocationRepository,
    this.weatherWidgetRepository,
    this.weatherCacheRepository,
    this.startupCityRepository,
    this.startupCityHintRepository,
    this.v5FeatureHintsRepository,
    this.whatsNewRepository,
    this.initialLanguageMode = AppLanguageMode.system,
    this.languageLoaded = false,
    this.now,
    this.currentWeatherRefreshTtl = const Duration(minutes: 15),
    this.weatherRefreshTtl = const Duration(minutes: 30),
  });

  final RecentCitiesRepository? recentCitiesRepository;
  final WeatherService? weatherService;
  final FavoriteCitiesRepository? favoriteCitiesRepository;
  final AppLanguageRepository? appLanguageRepository;
  final WeatherUnitsRepository? weatherUnitsRepository;
  final DeviceLocationRepository? deviceLocationRepository;
  final WeatherWidgetRepository? weatherWidgetRepository;
  final WeatherCacheRepository? weatherCacheRepository;
  final StartupCityRepository? startupCityRepository;
  final StartupCityHintRepository? startupCityHintRepository;
  final V5FeatureHintsRepository? v5FeatureHintsRepository;
  final WhatsNewRepository? whatsNewRepository;
  final AppLanguageMode initialLanguageMode;
  final bool languageLoaded;

  // Resolve a saved override before the first frame and any startup requests.
  static Future<WeatherApp> forStartup(
    AppLanguageRepository repository, {
    RecentCitiesRepository? recentCitiesRepository,
  }) async {
    var mode = AppLanguageMode.system;
    try {
      mode = await repository.load();
    } catch (_) {
      // Unavailable preferences must not prevent startup.
    }
    return WeatherApp(
      recentCitiesRepository: recentCitiesRepository,
      appLanguageRepository: repository,
      initialLanguageMode: mode,
      languageLoaded: true,
    );
  }

  final DateTime Function()? now;
  final Duration currentWeatherRefreshTtl;
  final Duration weatherRefreshTtl;

  @override
  State<WeatherApp> createState() => _WeatherAppState();
}

class _WeatherAppState extends State<WeatherApp> {
  late final AppLanguageRepository _appLanguageRepository;
  late AppLanguageMode _languageMode;
  int _languageLoadId = 0;
  Future<void> _languageSaveTail = Future.value();
  final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
  final _navigatorKey = GlobalKey<NavigatorState>();
  final ValueNotifier<bool> _featureHintsReady = ValueNotifier(false);
  final ValueNotifier<int> _featureHintsReplay = ValueNotifier(0);
  late final WhatsNewRepository _whatsNewRepository;
  bool _whatsNewStarted = false;
  static const _whatsNewVersion = '1.6.0';

  @override
  void initState() {
    super.initState();
    _languageMode = widget.initialLanguageMode;
    _appLanguageRepository = widget.appLanguageRepository ?? AppLanguageStore();
    _whatsNewRepository = widget.whatsNewRepository ?? WhatsNewStore();
    if (widget.languageLoaded) {
      unawaited(
        WeatherWidgetService.setLanguage(_languageMode.locale?.languageCode),
      );
    } else {
      _loadLanguage();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_whatsNewStarted) return;
    _whatsNewStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_showWhatsNewOnStartup());
    });
  }

  Future<void> _showWhatsNewOnStartup() async {
    try {
      if (!mounted) return;
      final lastSeen = await _whatsNewRepository.loadLastSeenVersion();
      if (!mounted || lastSeen == _whatsNewVersion) return;
      await _showWhatsNew();
      if (mounted) {
        await _whatsNewRepository.saveLastSeenVersion(_whatsNewVersion);
      }
    } catch (_) {
      // I prompt informativi non devono mai impedire l'avvio dell'app.
    } finally {
      if (mounted) _featureHintsReady.value = true;
    }
  }

  Future<void> _showWhatsNew() async {
    final navigatorContext = _navigatorKey.currentContext;
    if (navigatorContext == null) return;
    _featureHintsReady.value = false;
    try {
      await showDialog<void>(
        context: navigatorContext,
        barrierDismissible: false,
        builder: (dialogContext) {
          final strings = dialogContext.strings;
          final features = <(IconData, String)>[
            (Icons.wb_twilight_rounded, strings.releaseNotesV6[0]),
            (Icons.show_chart_rounded, strings.releaseNotesV6[1]),
            (Icons.swipe_rounded, strings.releaseNotesV6[2]),
            (Icons.widgets_outlined, strings.releaseNotesV6[3]),
          ];
          return AlertDialog(
            key: const ValueKey('whats-new-dialog'),
            scrollable: true,
            title: Row(
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  color: Color(0xFF2563EB),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    strings.text('Novità della V6', 'What’s new in V6'),
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                for (final feature in features) ...[
                  Row(
                    children: [
                      Icon(
                        feature.$1,
                        size: 19,
                        color: const Color(0xFF1D4ED8),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(feature.$2)),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
            actionsAlignment: MainAxisAlignment.center,
            actions: [
              FilledButton(
                key: const ValueKey('close-whats-new'),
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(strings.text('Continua', 'Continue')),
              ),
            ],
          );
        },
      );
    } finally {
      if (mounted) _featureHintsReady.value = true;
    }
  }

  Future<void> _showReleaseHistory() async {
    final navigatorContext = _navigatorKey.currentContext;
    if (navigatorContext == null) return;
    await showModalBottomSheet<void>(
      context: navigatorContext,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final strings = sheetContext.strings;
        return FractionallySizedBox(
          heightFactor: .82,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                key: const ValueKey('release-history'),
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF2563EB), Color(0xFF0891B2)],
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.auto_awesome_rounded,
                          color: Colors.white,
                          size: 23,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          strings.releaseHistory,
                          style: Theme.of(sheetContext).textTheme.headlineSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w900,
                                color: const Color(0xFF0F172A),
                              ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    strings.releaseHistoryDescription,
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const ValueKey('replay-v5-guides'),
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _featureHintsReplay.value++;
                      },
                      icon: const Icon(Icons.help_outline_rounded),
                      label: Text(strings.replayV5Guides),
                    ),
                  ),
                  const SizedBox(height: 18),
                  for (final (version, items) in <(String, List<String>)>[
                    ('V6', strings.releaseNotesV6),
                    ('V5', strings.releaseNotesV5),
                    ('V4', strings.releaseNotesV4),
                    ('V3', strings.releaseNotesV3),
                    ('V2', strings.releaseNotesV2),
                    ('V1', strings.releaseNotesV1),
                  ])
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      color: Colors.white,
                      elevation: 0,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: version == 'V6'
                              ? const Color(0xFFB5CFFF)
                              : const Color(0xFFE0E9F7),
                        ),
                      ),
                      child: ExpansionTile(
                        key: ValueKey('release-$version'),
                        initiallyExpanded: version == 'V6',
                        tilePadding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          16,
                          0,
                          16,
                          14,
                        ),
                        shape: const Border(),
                        collapsedShape: const Border(),
                        leading: Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: version == 'V6'
                                ? const Color(0xFFDBEAFE)
                                : const Color(0xFFF0F5FC),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Text(
                            version,
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: version == 'V6'
                                  ? const Color(0xFF1D4ED8)
                                  : const Color(0xFF334155),
                            ),
                          ),
                        ),
                        title: Text(
                          strings.releaseNotesCount(items.length),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        children: [
                          for (final item in items) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.only(top: 2),
                                    child: Icon(
                                      Icons.check_circle_rounded,
                                      color: Color(0xFF2563EB),
                                      size: 19,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      item,
                                      style: const TextStyle(
                                        color: Color(0xFF334155),
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _featureHintsReady.dispose();
    _featureHintsReplay.dispose();
    super.dispose();
  }

  Future<void> _loadLanguage() async {
    final requestId = ++_languageLoadId;
    try {
      final mode = await _appLanguageRepository.load();
      if (mounted && requestId == _languageLoadId) {
        setState(() => _languageMode = mode);
      }
    } catch (_) {
      // The system language remains a safe default if local storage fails.
    }
  }

  void _setLanguage(AppLanguageMode mode) {
    final requestId = ++_languageLoadId;
    if (_languageMode != mode) setState(() => _languageMode = mode);
    unawaited(WeatherWidgetService.setLanguage(mode.locale?.languageCode));
    _languageSaveTail = _languageSaveTail
        .then((_) => _appLanguageRepository.save(mode))
        .catchError((_) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || requestId != _languageLoadId) return;
            final messenger = _scaffoldMessengerKey.currentState;
            if (messenger == null) return;
            messenger
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(messenger.context.strings.settingsSaveFailed),
                ),
              );
          });
          WidgetsBinding.instance.ensureVisualUpdate();
        });
    unawaited(_languageSaveTail);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF2563EB),
      brightness: Brightness.light,
    );
    return MaterialApp(
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _scaffoldMessengerKey,
      title: 'WeatherApp',
      debugShowCheckedModeBanner: false,
      locale: _languageMode.locale,
      // A secondary Italian locale must not override a non-Italian primary.
      localeListResolutionCallback: (locales, _) =>
          locales?.firstOrNull?.languageCode == 'it'
          ? const Locale('it')
          : const Locale('en'),
      supportedLocales: const [Locale('en'), Locale('it')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        fontFamily: 'Roboto',
        splashFactory: InkSparkle.splashFactory,
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: Color(0xFFF7F9FF),
          surfaceTintColor: Colors.transparent,
          elevation: 18,
          modalElevation: 24,
          showDragHandle: true,
          dragHandleColor: Color(0xFF94A3B8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: const Color(0xFFF8FAFF),
          surfaceTintColor: Colors.transparent,
          elevation: 20,
          shadowColor: const Color(0xFF0F172A).withValues(alpha: .28),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF172554),
          contentTextStyle: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white.withValues(alpha: .88),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: Color(0x263B82F6)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: Color(0x263B82F6)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.6),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF2563EB),
            foregroundColor: Colors.white,
            elevation: 4,
            shadowColor: const Color(0xFF1D4ED8).withValues(alpha: .28),
            textStyle: const TextStyle(fontWeight: FontWeight.w900),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
        chipTheme: const ChipThemeData(
          backgroundColor: Color(0xFFEAF2FF),
          selectedColor: Color(0xFFDCEAFE),
          side: BorderSide(color: Color(0x243B82F6)),
          shape: StadiumBorder(),
          labelStyle: TextStyle(
            color: Color(0xFF1E40AF),
            fontWeight: FontWeight.w800,
          ),
          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        ),
        radioTheme: RadioThemeData(
          fillColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? const Color(0xFF2563EB)
                : const Color(0xFF64748B),
          ),
        ),
      ),
      home: WeatherScreen(
        recentCitiesRepository: widget.recentCitiesRepository,
        weatherService: widget.weatherService,
        favoriteCitiesRepository: widget.favoriteCitiesRepository,
        weatherUnitsRepository: widget.weatherUnitsRepository,
        deviceLocationRepository: widget.deviceLocationRepository,
        weatherWidgetRepository: widget.weatherWidgetRepository,
        weatherCacheRepository: widget.weatherCacheRepository,
        startupCityRepository: widget.startupCityRepository,
        startupCityHintRepository: widget.startupCityHintRepository,
        v5FeatureHintsRepository: widget.v5FeatureHintsRepository,
        featureHintsReady: _featureHintsReady,
        featureHintsReplay: _featureHintsReplay,
        languageMode: _languageMode,
        onLanguageChanged: _setLanguage,
        onShowWhatsNew: _showReleaseHistory,
        showContextHints: true,
        now: widget.now,
        currentRefreshTtl: widget.currentWeatherRefreshTtl,
        refreshTtl: widget.weatherRefreshTtl,
      ),
    );
  }
}
