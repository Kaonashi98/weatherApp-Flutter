import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/weather_screen.dart';
import 'services/app_language_store.dart';
import 'services/favorite_cities_store.dart';
import 'services/recent_cities_store.dart';
import 'services/weather_service.dart';

void main() {
  runApp(const WeatherApp(initialLanguageMode: AppLanguageMode.system));
}

class WeatherApp extends StatefulWidget {
  const WeatherApp({
    super.key,
    this.recentCitiesRepository,
    this.weatherService,
    this.favoriteCitiesRepository,
    this.appLanguageRepository,
    this.initialLanguageMode = AppLanguageMode.italian,
    this.now,
    this.weatherRefreshTtl = const Duration(minutes: 15),
  });

  final RecentCitiesRepository? recentCitiesRepository;
  final WeatherService? weatherService;
  final FavoriteCitiesRepository? favoriteCitiesRepository;
  final AppLanguageRepository? appLanguageRepository;
  final AppLanguageMode initialLanguageMode;
  final DateTime Function()? now;
  final Duration weatherRefreshTtl;

  @override
  State<WeatherApp> createState() => _WeatherAppState();
}

class _WeatherAppState extends State<WeatherApp> {
  late final AppLanguageRepository _appLanguageRepository;
  late AppLanguageMode _languageMode;

  @override
  void initState() {
    super.initState();
    _languageMode = widget.initialLanguageMode;
    _appLanguageRepository = widget.appLanguageRepository ?? AppLanguageStore();
    _loadLanguage();
  }

  Future<void> _loadLanguage() async {
    try {
      final mode = await _appLanguageRepository.load();
      if (mounted) setState(() => _languageMode = mode);
    } catch (_) {
      // The system language remains a safe default if local storage fails.
    }
  }

  void _setLanguage(AppLanguageMode mode) {
    if (_languageMode == mode) return;
    setState(() => _languageMode = mode);
    _appLanguageRepository.save(mode).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WeatherApp',
      debugShowCheckedModeBanner: false,
      locale: _languageMode.locale,
      supportedLocales: const [Locale('en'), Locale('it')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2563EB),
          brightness: Brightness.light,
        ),
        fontFamily: 'Roboto',
      ),
      home: WeatherScreen(
        recentCitiesRepository: widget.recentCitiesRepository,
        weatherService: widget.weatherService,
        favoriteCitiesRepository: widget.favoriteCitiesRepository,
        languageMode: _languageMode,
        onLanguageChanged: _setLanguage,
        now: widget.now,
        refreshTtl: widget.weatherRefreshTtl,
      ),
    );
  }
}
