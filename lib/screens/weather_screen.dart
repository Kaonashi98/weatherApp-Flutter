import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, PlatformDispatcher;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_strings.dart';
import '../models/weather_models.dart';
import '../services/app_language_store.dart';
import '../services/device_location_service.dart';
import '../services/favorite_cities_store.dart';
import '../services/recent_cities_store.dart';
import '../services/weather_cache_store.dart';
import '../services/weather_service.dart';
import '../services/weather_units_store.dart';
import '../services/weather_widget_service.dart';
import '../services/startup_city_store.dart';
import '../services/startup_city_hint_store.dart';
import '../services/v5_feature_hints_store.dart';
import '../widgets/astronomy_event_icon.dart';
import '../widgets/weather_scene.dart';
import '../widgets/forecast_insights.dart';
import '../widgets/weather_section_title.dart';

enum _SearchHeader { complete, titleOnly, none }

class _SettingsSelection {
  const _SettingsSelection.language(this.languageMode) : unitSystem = null;
  const _SettingsSelection.units(this.unitSystem) : languageMode = null;

  final AppLanguageMode? languageMode;
  final WeatherUnitSystem? unitSystem;
}

class _SettingsSectionCard extends StatelessWidget {
  const _SettingsSectionCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFD7E5FA)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x121E3A8A),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFE0ECFF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: const Color(0xFF2563EB), size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Padding(
            padding: const EdgeInsets.only(left: 52),
            child: Text(
              description,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: Color(0xFF64748B),
              ),
            ),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _SettingsRadioTile<T> extends StatelessWidget {
  const _SettingsRadioTile({
    required this.value,
    required this.selectedValue,
    required this.title,
    this.subtitle,
  });

  final T value;
  final T selectedValue;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final selected = value == selectedValue;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? const Color(0xFF7BA6F8) : const Color(0xFFE5EBF4),
          width: selected ? 1.5 : 1,
        ),
      ),
      child: Material(
        color: selected ? const Color(0xFFEAF2FF) : const Color(0xFFFBFCFF),
        borderRadius: BorderRadius.circular(13),
        clipBehavior: Clip.antiAlias,
        child: RadioListTile<T>(
          value: value,
          dense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 0,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
          title: Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: selected
                  ? const Color(0xFF1E3A8A)
                  : const Color(0xFF1E293B),
            ),
          ),
          subtitle: subtitle == null
              ? null
              : Text(
                  subtitle!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
        ),
      ),
    );
  }
}

class WeatherScreen extends StatefulWidget {
  const WeatherScreen({
    super.key,
    this.recentCitiesRepository,
    this.weatherService,
    this.favoriteCitiesRepository,
    this.weatherUnitsRepository,
    this.deviceLocationRepository,
    this.weatherWidgetRepository,
    this.weatherCacheRepository,
    this.startupCityRepository,
    this.startupCityHintRepository,
    this.v5FeatureHintsRepository,
    this.featureHintsReady,
    this.featureHintsReplay,
    this.showContextHints = false,
    required this.languageMode,
    required this.onLanguageChanged,
    required this.onShowWhatsNew,
    this.now,
    this.currentRefreshTtl = const Duration(minutes: 15),
    this.refreshTtl = const Duration(minutes: 30),
  });

  final RecentCitiesRepository? recentCitiesRepository;
  final WeatherService? weatherService;
  final FavoriteCitiesRepository? favoriteCitiesRepository;
  final WeatherUnitsRepository? weatherUnitsRepository;
  final DeviceLocationRepository? deviceLocationRepository;
  final WeatherWidgetRepository? weatherWidgetRepository;
  final WeatherCacheRepository? weatherCacheRepository;
  final StartupCityRepository? startupCityRepository;
  final StartupCityHintRepository? startupCityHintRepository;
  final V5FeatureHintsRepository? v5FeatureHintsRepository;
  final ValueListenable<bool>? featureHintsReady;
  final ValueListenable<int>? featureHintsReplay;
  final bool showContextHints;
  final AppLanguageMode languageMode;
  final ValueChanged<AppLanguageMode> onLanguageChanged;
  final VoidCallback onShowWhatsNew;
  final DateTime Function()? now;
  final Duration currentRefreshTtl;
  final Duration refreshTtl;

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  static const _destructiveActionColor = Color(0xFFB42318);

  late final WeatherService _weatherService;
  final TextEditingController _cityController = TextEditingController();
  final FocusNode _cityFocusNode = FocusNode();
  final ScrollController _suggestionsScrollController = ScrollController();
  late final RecentCitiesRepository _recentCitiesRepository;
  late final FavoriteCitiesRepository _favoriteCitiesRepository;
  late final WeatherUnitsRepository _weatherUnitsRepository;
  late final DeviceLocationRepository _deviceLocationRepository;
  late final WeatherWidgetRepository _weatherWidgetRepository;
  late final WeatherCacheRepository _weatherCacheRepository;
  late final StartupCityRepository _startupCityRepository;
  late final StartupCityHintRepository _startupCityHintRepository;
  late final V5FeatureHintsRepository _v5FeatureHintsRepository;

  WeatherViewModel? _weather;
  List<SavedLocation> _recentCities = [];
  List<SavedLocation> _favoriteCities = [];
  List<CitySuggestion> _suggestions = [];
  CitySuggestion? _selectedSuggestion;
  SavedLocation? _selectedSavedLocation;
  Timer? _suggestionTimer;
  Timer? _clockTimer;
  Timer? _currentRefreshTimer;
  Timer? _refreshTimer;
  AppLifecycleListener? _lifecycleListener;
  bool _ownsWeatherService = false;
  bool _isLoading = false;
  bool _isSuggesting = false;
  bool _showSuggestions = false;
  bool _isWeatherPanelOpen = false;
  String _errorMessage = '';
  int _weatherRequestId = 0;
  int _weatherSessionId = 0;
  int _suggestionRequestId = 0;
  int _recentCitiesRevision = 0;
  int _favoriteCitiesRevision = 0;
  bool _isForeground = true;
  String? _activeLanguageCode;
  int _savedLocationsRefreshId = 0;
  late final DateTime Function() _now;
  final ValueNotifier<WeatherViewModel?> _liveWeather = ValueNotifier(null);
  final GlobalKey _startupCityButtonKey = GlobalKey();
  final GlobalKey _recentManagerHintKey = GlobalKey();
  final GlobalKey _favoritesReorderHintKey = GlobalKey();
  final _v6Targets = (day: GlobalKey(), rain: GlobalKey(), chart: GlobalKey());
  final GlobalKey _todayTomorrowHintKey = GlobalKey();
  DateTime? _currentWeatherFetchedAt;
  DateTime? _weatherFetchedAt;
  DateTime? _forecastLocalDate;
  Future<bool>? _currentRefreshFuture;
  Future<bool>? _refreshFuture;
  Future<void>? _weatherLoadFuture;
  int _fullRefreshFailures = 0;
  int _currentRefreshFailures = 0;
  bool _isWeatherDataStale = false;
  bool _isCurrentWeatherDataStale = false;
  bool _isManualRefreshing = false;
  bool _isOffline = false;
  String? _cachedLoadFailure;
  AirQualityStatus? _airQualityStatus;
  int _airQualityRequestId = 0;
  bool _startupCityChecked = false;
  bool _startupCityReady = false;
  bool _savingStartupCity = false;
  SavedLocation? _startupCity;
  bool _startupCityHintReady = false;
  bool _startupCityHintSeen = false;
  bool _startupCityHintShowing = false;
  bool _v5FeatureHintsLoaded = false;
  bool _v5FeatureHintShowing = false;
  bool _guideReplayActive = false;
  bool _forecastViewSelected = false;
  final Set<V5FeatureHint> _seenV5FeatureHints = {};
  int _startupCityChoiceRevision = 0;
  WeatherUnitSystem _unitSystem = WeatherUnitSystem.metric;
  int _unitSystemRequestId = 0;
  late final Future<void> _unitsLoaded;
  Future<void> _unitChangeTail = Future.value();

  @override
  void initState() {
    super.initState();
    _recentCitiesRepository =
        widget.recentCitiesRepository ?? RecentCitiesStore();
    _favoriteCitiesRepository =
        widget.favoriteCitiesRepository ?? FavoriteCitiesStore();
    _weatherUnitsRepository =
        widget.weatherUnitsRepository ?? WeatherUnitsStore();
    _deviceLocationRepository =
        widget.deviceLocationRepository ?? const DeviceLocationService();
    _weatherWidgetRepository =
        widget.weatherWidgetRepository ?? const WeatherWidgetService();
    _weatherCacheRepository =
        widget.weatherCacheRepository ?? WeatherCacheStore();
    _startupCityRepository = widget.startupCityRepository ?? StartupCityStore();
    _startupCityHintRepository =
        widget.startupCityHintRepository ?? StartupCityHintStore();
    _v5FeatureHintsRepository =
        widget.v5FeatureHintsRepository ?? V5FeatureHintsStore();
    widget.featureHintsReady?.addListener(_maybeShowV5FeatureHint);
    widget.featureHintsReady?.addListener(_maybeShowStartupCityHint);
    widget.featureHintsReplay?.addListener(_replayV5Guides);
    if (widget.featureHintsReady != null) unawaited(_loadV5FeatureHints());
    unawaited(_loadStartupCityHint());
    _ownsWeatherService = widget.weatherService == null;
    _weatherService = widget.weatherService ?? WeatherService();
    _weatherService.setUnitSystem(_unitSystem);
    _unitsLoaded = _loadUnitSystem();
    _now = widget.now ?? DateTime.now;
    _isForeground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _lifecycleListener = AppLifecycleListener(
      onStateChange: _handleLifecycleChange,
    );
  }

  Future<void> _loadUnitSystem() async {
    final requestId = ++_unitSystemRequestId;
    try {
      final unitSystem = await _weatherUnitsRepository.load();
      if (!mounted || requestId != _unitSystemRequestId) return;
      _weatherService.setUnitSystem(unitSystem);
      if (mounted) setState(() => _unitSystem = unitSystem);
    } catch (_) {
      // Le unità metriche sono il fallback locale sicuro.
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _weatherService.setSearchCountryCode(
      PlatformDispatcher.instance.locale.countryCode,
    );
    final languageCode = context.strings.languageCode;
    if (_activeLanguageCode == languageCode) return;
    if (_activeLanguageCode != null) {
      _resetSearchPanel();
      _startupCityChecked = false;
      _startupCityReady = false;
      // Le pagine aperte contengono dati già tradotti: torna alla ricerca
      // dopo il rebuild, quando il Navigator può modificare le sue route.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _activeLanguageCode != languageCode) return;
        Navigator.of(
          context,
          rootNavigator: true,
        ).popUntil((route) => route.isFirst);
      });
    }
    _cancelSuggestions();
    _activeLanguageCode = languageCode;
    _weatherService.setLanguageCode(languageCode);
    final refreshId = ++_savedLocationsRefreshId;
    unawaited(_loadSavedLocations(languageCode, refreshId));
    if (!_startupCityChecked) {
      _startupCityChecked = true;
      unawaited(_openStartupCity(languageCode));
    }
  }

  Future<void> _openStartupCity(String languageCode) async {
    final initialRequestId = _weatherRequestId;
    final initialChoiceRevision = _startupCityChoiceRevision;
    try {
      final location = await _startupCityRepository.load();
      await _unitsLoaded;
      if (!mounted || _activeLanguageCode != languageCode) return;
      setState(() {
        if (_startupCityChoiceRevision == initialChoiceRevision) {
          _startupCity = location;
        }
        _startupCityReady = true;
      });
      if (_weatherRequestId == initialRequestId &&
          _startupCityChoiceRevision == initialChoiceRevision &&
          location != null) {
        _openSavedLocation(location);
      } else {
        _maybeShowStartupCityHint();
      }
    } catch (_) {
      // Un'impostazione non leggibile non deve impedire l'avvio o la ricerca.
      if (mounted && _activeLanguageCode == languageCode) {
        setState(() => _startupCityReady = true);
        _maybeShowStartupCityHint();
      }
    }
  }

  Future<void> _loadStartupCityHint() async {
    try {
      final seen = await _startupCityHintRepository.hasSeenHint();
      if (mounted) {
        setState(() {
          _startupCityHintSeen = seen;
          _startupCityHintReady = true;
        });
        _maybeShowStartupCityHint();
      }
    } catch (_) {
      // Un suggerimento non deve bloccare l'app se la preferenza non è leggibile.
    }
  }

  Future<void> _dismissStartupCityHint() async {
    if (_startupCityHintSeen) return;
    setState(() => _startupCityHintSeen = true);
    try {
      await _startupCityHintRepository.markHintSeen();
    } catch (_) {
      // Il suggerimento resta chiuso per questa sessione.
    }
  }

  void _replayV5Guides() {
    if (!mounted) return;
    _guideReplayActive = true;
    _startupCityHintSeen = false;
    _seenV5FeatureHints.clear();
    _maybeShowStartupCityHint();
    _maybeShowV5FeatureHint();
  }

  void _maybeShowStartupCityHint() {
    if (!widget.showContextHints ||
        !mounted ||
        widget.featureHintsReady?.value == false ||
        !_startupCityReady ||
        !_startupCityHintReady ||
        _startupCityHintSeen ||
        _startupCityHintShowing ||
        (_startupCity != null && !_guideReplayActive) ||
        _weather == null ||
        !_isWeatherPanelOpen ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _startupCityHintShowing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_presentStartupCityHint());
    });
  }

  Future<void> _presentStartupCityHint() async {
    try {
      if (!mounted ||
          _startupCityHintSeen ||
          (_startupCity != null && !_guideReplayActive) ||
          _weather == null ||
          !_isWeatherPanelOpen) {
        return;
      }
      final buttonContext = _startupCityButtonKey.currentContext;
      if (buttonContext == null) return;
      await Scrollable.ensureVisible(buttonContext, alignment: 0.1);
      if (!mounted ||
          _startupCityHintSeen ||
          (_startupCity != null && !_guideReplayActive) ||
          _weather == null ||
          !_isWeatherPanelOpen) {
        return;
      }
      final renderObject = buttonContext.findRenderObject();
      if (renderObject is! RenderBox || !renderObject.hasSize) return;
      final buttonRect =
          renderObject.localToGlobal(Offset.zero) & renderObject.size;
      await _showStartupCityHintDialog(_weather!, buttonRect);
    } finally {
      _startupCityHintShowing = false;
    }
  }

  Future<void> _showStartupCityHintDialog(
    WeatherViewModel weather,
    Rect buttonRect,
  ) async {
    final select = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      pageBuilder: (dialogContext, _, _) => PopScope(
        canPop: false,
        child: _StartupCitySpotlight(
          buttonRect: buttonRect,
          onDismiss: () => Navigator.of(dialogContext).pop(false),
          onSelect: () => Navigator.of(dialogContext).pop(true),
        ),
      ),
    );
    if (!mounted || select == null) return;
    await _dismissStartupCityHint();
    if (select &&
        _weather?.savedLocation.stableKey == weather.savedLocation.stableKey &&
        _startupCity?.stableKey != weather.savedLocation.stableKey) {
      await _toggleStartupCity(weather);
    }
    _maybeShowV5FeatureHint();
  }

  Future<void> _loadV5FeatureHints() async {
    try {
      final results = await Future.wait(
        V5FeatureHint.values.map(_v5FeatureHintsRepository.hasSeen),
      );
      if (!mounted) return;
      for (var index = 0; index < results.length; index++) {
        if (results[index])
          _seenV5FeatureHints.add(V5FeatureHint.values[index]);
      }
      _v5FeatureHintsLoaded = true;
      _maybeShowV5FeatureHint();
    } catch (_) {
      // Una preferenza non leggibile non deve bloccare la schermata meteo.
    }
  }

  void _maybeShowV5FeatureHint() {
    if (!widget.showContextHints ||
        !mounted ||
        widget.featureHintsReady?.value != true ||
        !_v5FeatureHintsLoaded ||
        _v5FeatureHintShowing ||
        _startupCityHintShowing) {
      return;
    }
    _v5FeatureHintShowing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_presentV5FeatureHint());
    });
  }

  V5FeatureHint? _nextV5FeatureHint() {
    if (!_isWeatherPanelOpen) {
      if (_recentCities.isNotEmpty &&
          !_seenV5FeatureHints.contains(V5FeatureHint.recentCities)) {
        return V5FeatureHint.recentCities;
      }
      if (_favoriteCities.isNotEmpty &&
          !_seenV5FeatureHints.contains(V5FeatureHint.favoriteCities)) {
        return V5FeatureHint.favoriteCities;
      }
    } else if (!_forecastViewSelected) {
      for (final hint in [
        V5FeatureHint.dayBrief,
        V5FeatureHint.precipitation,
      ]) {
        if (!_seenV5FeatureHints.contains(hint) &&
            _v5FeatureHintKey(hint).currentContext != null)
          return hint;
      }
    } else if (!_seenV5FeatureHints.contains(V5FeatureHint.chart) &&
        _v6Targets.chart.currentContext != null) {
      return V5FeatureHint.chart;
    } else if (!_isOffline &&
        !_seenV5FeatureHints.contains(V5FeatureHint.todayTomorrow)) {
      return V5FeatureHint.todayTomorrow;
    }
    return null;
  }

  GlobalKey _v5FeatureHintKey(V5FeatureHint hint) => switch (hint) {
    V5FeatureHint.recentCities => _recentManagerHintKey,
    V5FeatureHint.favoriteCities => _favoritesReorderHintKey,
    V5FeatureHint.todayTomorrow => _todayTomorrowHintKey,
    V5FeatureHint.dayBrief => _v6Targets.day,
    V5FeatureHint.precipitation => _v6Targets.rain,
    V5FeatureHint.chart => _v6Targets.chart,
  };

  Future<void> _presentV5FeatureHint() async {
    var dismissed = false;
    try {
      if (!mounted ||
          widget.featureHintsReady?.value != true ||
          _startupCityHintShowing ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final hint = _nextV5FeatureHint();
      if (hint == null) return;
      final targetContext = _v5FeatureHintKey(hint).currentContext;
      if (targetContext == null) return;
      final position = Scrollable.maybeOf(targetContext)?.position;
      final previousOffset = position?.pixels;
      await Scrollable.ensureVisible(
        targetContext,
        alignment: hint == V5FeatureHint.todayTomorrow ? .1 : .35,
      );
      if (hint.version == 'v6') await WidgetsBinding.instance.endOfFrame;
      if (!mounted ||
          !targetContext.mounted ||
          widget.featureHintsReady?.value != true ||
          ModalRoute.of(context)?.isCurrent != true ||
          _nextV5FeatureHint() != hint) {
        return;
      }
      final renderObject = targetContext.findRenderObject();
      if (renderObject is! RenderBox || !renderObject.hasSize) return;
      final targetRect =
          renderObject.localToGlobal(Offset.zero) & renderObject.size;
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: false,
        barrierColor: Colors.transparent,
        pageBuilder: (dialogContext, _, _) => PopScope(
          canPop: false,
          child: _V5FeatureSpotlight(
            hint: hint,
            targetRect: targetRect,
            onDismiss: () => Navigator.of(dialogContext).pop(),
          ),
        ),
      );
      if (!mounted) return;
      if (hint.version == 'v6' &&
          previousOffset != null &&
          targetContext.mounted &&
          Scrollable.maybeOf(targetContext)?.position == position) {
        position!.jumpTo(
          previousOffset.clamp(
            position.minScrollExtent,
            position.maxScrollExtent,
          ),
        );
      }
      _seenV5FeatureHints.add(hint);
      dismissed = true;
      try {
        await _v5FeatureHintsRepository.markSeen(hint);
      } catch (_) {
        // Il suggerimento resta chiuso per questa sessione.
      }
    } finally {
      _v5FeatureHintShowing = false;
      if (dismissed && mounted && _nextV5FeatureHint() != null) {
        _maybeShowV5FeatureHint();
      }
    }
  }

  Future<void> _persistWeatherCache(WeatherViewModel weather) async {
    final currentFetchedAt = _currentWeatherFetchedAt;
    final forecastFetchedAt = _weatherFetchedAt;
    final languageCode = _activeLanguageCode;
    final unitSystem = _unitsOf(weather);
    if (currentFetchedAt == null ||
        forecastFetchedAt == null ||
        languageCode == null ||
        unitSystem == null) {
      return;
    }
    try {
      await _weatherCacheRepository.save(
        CachedWeatherSnapshot(
          weather: weather,
          currentFetchedAt: currentFetchedAt,
          forecastFetchedAt: forecastFetchedAt,
          unitSystem: unitSystem,
          languageCode: languageCode,
        ),
      );
    } catch (_) {
      // Un errore di archiviazione locale non invalida i dati già caricati.
    }
  }

  WeatherUnitSystem? _unitsOf(WeatherViewModel weather) =>
      switch (weather.temperatureUnit) {
        '°C' => WeatherUnitSystem.metric,
        '°F' => WeatherUnitSystem.imperial,
        _ => null,
      };

  @override
  void dispose() {
    widget.featureHintsReady?.removeListener(_maybeShowV5FeatureHint);
    widget.featureHintsReady?.removeListener(_maybeShowStartupCityHint);
    widget.featureHintsReplay?.removeListener(_replayV5Guides);
    _cityController.dispose();
    _cityFocusNode.dispose();
    _suggestionsScrollController.dispose();
    _liveWeather.dispose();
    _cancelSuggestions();
    _clockTimer?.cancel();
    _currentRefreshTimer?.cancel();
    _refreshTimer?.cancel();
    _lifecycleListener?.dispose();
    if (_ownsWeatherService) _weatherService.dispose();
    super.dispose();
  }

  /// L'orologio aggiorna ora locale e sfondo ogni secondo: fuori schermo
  /// consumerebbe batteria senza che nessuno veda il risultato.
  void _handleLifecycleChange(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed) {
      if (_weather != null) {
        _startClock();
        unawaited(_refreshOnResume());
      }
      return;
    }
    _clockTimer?.cancel();
    _currentRefreshTimer?.cancel();
    _refreshTimer?.cancel();
  }

  Future<void> _refreshOnResume() async {
    _fullRefreshFailures = 0;
    _currentRefreshFailures = 0;
    final fetchedAt = _weatherFetchedAt;
    final localNow = _liveWeather.value?.localNow;
    final fullRefreshDue =
        _isOffline ||
        _cachedLoadFailure != null ||
        fetchedAt == null ||
        (localNow != null && !_sameLocalDate(_forecastLocalDate, localNow)) ||
        widget.refreshTtl <= Duration.zero ||
        _now().difference(fetchedAt) >= widget.refreshTtl;
    if (fullRefreshDue) {
      await _refreshWeatherIfStale(force: true);
      return;
    }
    _scheduleRefresh();
    await _refreshCurrentWeatherIfStale();
  }

  Future<void> _trackWeatherLoad(Future<void> Function() operation) {
    final pending = operation();
    _weatherLoadFuture = pending;
    return pending.whenComplete(() {
      if (identical(_weatherLoadFuture, pending)) _weatherLoadFuture = null;
    });
  }

  Future<void> _getWeather() => _trackWeatherLoad(_performWeatherSearch);

  void _beginWeatherSession() {
    _weatherSessionId++;
    _weatherRequestId++;
    _currentRefreshFuture = null;
    _refreshFuture = null;
    _weatherLoadFuture = null;
    _isManualRefreshing = false;
    _fullRefreshFailures = 0;
    _currentRefreshFailures = 0;
    _cachedLoadFailure = null;
    _airQualityStatus = null;
  }

  Future<void> _loadAirQuality(WeatherViewModel weather) async {
    final requestId = ++_airQualityRequestId;
    if (weather.airQuality != null ||
        !_weatherService.canLoadAirQuality(weather.savedLocation)) {
      _airQualityStatus = null;
      return;
    }
    final sessionId = _weatherSessionId;
    setState(() => _airQualityStatus = AirQualityStatus.loading);
    final result = await _weatherService.getAirQualityForSavedLocation(
      weather.savedLocation,
    );
    final current = _weather;
    if (!mounted ||
        sessionId != _weatherSessionId ||
        requestId != _airQualityRequestId ||
        current == null) {
      return;
    }
    final summary = result.summary;
    final updated = summary == null
        ? current
        : current.copyWith(airQuality: summary);
    setState(() {
      _airQualityStatus = result.status;
      _weather = updated;
    });
    if (summary != null) {
      _liveWeather.value = (_liveWeather.value ?? updated).copyWith(
        airQuality: summary,
      );
      unawaited(_persistWeatherCache(updated));
    }
  }

  Future<void> _performWeatherSearch() async {
    final city = _cityController.text.trim();

    if (city.isEmpty) {
      _showValidation(context.strings.enterCity);
      return;
    }

    if (city.length < 2) {
      _showValidation(context.strings.cityTooShort);
      return;
    }

    _cityFocusNode.unfocus();
    _cancelSuggestions();
    _clockTimer?.cancel();
    _currentRefreshTimer?.cancel();
    _refreshTimer?.cancel();
    _beginWeatherSession();
    final requestId = _weatherRequestId;
    setState(() {
      _isLoading = true;
      _isSuggesting = false;
      _showSuggestions = false;
      _isWeatherPanelOpen = true;
      _errorMessage = '';
    });

    try {
      await _unitsLoaded;
      if (!mounted || requestId != _weatherRequestId) return;
      final selected = _selectedSuggestion?.label == city
          ? _selectedSuggestion
          : null;
      final savedLocation = _selectedSavedLocation?.label == city
          ? _selectedSavedLocation
          : null;
      final data = savedLocation != null
          ? await _weatherService.getWeatherForSavedLocation(savedLocation)
          : selected == null
          ? await _weatherService.getWeather(city)
          : await _weatherService.getWeatherForSuggestion(selected);
      if (!mounted || requestId != _weatherRequestId) return;
      setState(() {
        _weather = data;
        _isLoading = false;
        _isWeatherPanelOpen = true;
        _currentWeatherFetchedAt = _now();
        _weatherFetchedAt = _now();
        _forecastLocalDate = data.localNow;
        _isWeatherDataStale = false;
        _isCurrentWeatherDataStale = false;
        _isOffline = false;
      });
      _liveWeather.value = data;
      _forecastViewSelected = false;
      _maybeShowStartupCityHint();
      _maybeShowV5FeatureHint();
      unawaited(_persistWeatherCache(data));
      unawaited(_loadAirQuality(data));
      unawaited(_weatherWidgetRepository.update(data));
      unawaited(_rememberCity(data));
      _startClock();
      _scheduleCurrentRefresh();
      _scheduleRefresh();
    } catch (error) {
      if (!mounted || requestId != _weatherRequestId) return;
      final savedLocation = _selectedSavedLocation;
      if (savedLocation != null &&
          (error is WeatherConnectionException ||
              (error is WeatherHttpException && error.isTemporary)) &&
          await _showCachedSavedLocation(savedLocation, requestId, error)) {
        return;
      }
      // La lettura della cache può terminare dopo la chiusura della schermata
      // o dopo l'avvio di una ricerca diversa.
      if (!mounted || requestId != _weatherRequestId) return;
      final message = _weatherErrorMessage(error);
      setState(() {
        _weather = null;
        _isLoading = false;
        _isWeatherPanelOpen = false;
        _isWeatherDataStale = false;
        _isCurrentWeatherDataStale = false;
        _isOffline = false;
        _errorMessage = message;
      });
      _clockTimer?.cancel();
      _currentRefreshTimer?.cancel();
      _refreshTimer?.cancel();
      _liveWeather.value = null;
      _currentWeatherFetchedAt = null;
      _weatherFetchedAt = null;
    }
  }

  Future<bool> _showCachedSavedLocation(
    SavedLocation location,
    int requestId,
    Object error,
  ) async {
    try {
      final snapshot = await _weatherCacheRepository.loadForLocation(location);
      if (!mounted ||
          requestId != _weatherRequestId ||
          snapshot == null ||
          snapshot.languageCode != _activeLanguageCode ||
          snapshot.unitSystem != _unitSystem ||
          _unitsOf(snapshot.weather) != snapshot.unitSystem) {
        return false;
      }
      final cached = _weatherService.refreshLiveFields(
        _validForecast(snapshot.weather, snapshot.forecastFetchedAt),
      );
      setState(() {
        _weather = cached;
        _isLoading = false;
        _isWeatherPanelOpen = true;
        _currentWeatherFetchedAt = snapshot.currentFetchedAt;
        _weatherFetchedAt = snapshot.forecastFetchedAt;
        _forecastLocalDate = cached.localNow;
        _isWeatherDataStale = true;
        _isCurrentWeatherDataStale = true;
        _isOffline =
            error is WeatherConnectionException &&
            error is! WeatherTimeoutException;
        _cachedLoadFailure = _isOffline ? null : _weatherErrorMessage(error);
        _errorMessage = '';
      });
      _liveWeather.value = cached;
      _forecastViewSelected = false;
      _maybeShowStartupCityHint();
      _maybeShowV5FeatureHint();
      _startClock();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _useCurrentLocation() {
    if (_isLoading) return Future.value();
    return _trackWeatherLoad(_performLocationSearch);
  }

  Future<void> _performLocationSearch() async {
    _dismissKeyboard();
    _clockTimer?.cancel();
    _currentRefreshTimer?.cancel();
    _refreshTimer?.cancel();
    _beginWeatherSession();
    final requestId = _weatherRequestId;
    setState(() {
      _isLoading = true;
      _isWeatherPanelOpen = true;
      _errorMessage = '';
    });
    try {
      final location = await _deviceLocationRepository.getCurrentLocation();
      await _unitsLoaded;
      if (!mounted || requestId != _weatherRequestId) return;
      final data = await _weatherService.getWeatherForCoordinates(
        latitude: location.latitude,
        longitude: location.longitude,
        name: location.name,
        country: location.country,
        countryCode: location.countryCode,
        admin1: location.admin1,
        admin2: location.admin2,
      );
      if (!mounted || requestId != _weatherRequestId) return;
      setState(() {
        _weather = data;
        _isLoading = false;
        _isWeatherPanelOpen = true;
        _currentWeatherFetchedAt = _now();
        _weatherFetchedAt = _now();
        _forecastLocalDate = data.localNow;
        _isWeatherDataStale = false;
        _isCurrentWeatherDataStale = false;
        _isOffline = false;
      });
      _liveWeather.value = data;
      _forecastViewSelected = false;
      _maybeShowStartupCityHint();
      _maybeShowV5FeatureHint();
      unawaited(_persistWeatherCache(data));
      unawaited(_loadAirQuality(data));
      unawaited(_weatherWidgetRepository.update(data));
      unawaited(_rememberCity(data));
      _startClock();
      _scheduleCurrentRefresh();
      _scheduleRefresh();
    } catch (error) {
      if (!mounted || requestId != _weatherRequestId) return;
      final message = error is DeviceLocationPermissionDeniedException
          ? context.strings.locationPermissionDenied
          : error is DeviceLocationUnavailableException
          ? context.strings.locationUnavailable
          : _weatherErrorMessage(error);
      _resetSearchPanel(errorMessage: message);
    }
  }

  String _weatherErrorMessage(Object error) {
    if (error is WeatherNotFoundException) return context.strings.cityNotFound;
    if (error is WeatherTimeoutException)
      return context.strings.requestTimedOut;
    if (error is WeatherConnectionException)
      return context.strings.noConnection;
    if (error is WeatherHttpException && error.statusCode == 429) {
      return context.strings.tooManyRequests;
    }
    if (error is WeatherServiceException) {
      return context.strings.serviceUnavailable;
    }
    return context.strings.unexpectedError;
  }

  void _showValidation(String message) {
    _beginWeatherSession();
    _cancelSuggestions();
    setState(() {
      _suggestions = [];
      _showSuggestions = false;
      _isSuggesting = false;
      _weather = null;
      _isWeatherPanelOpen = false;
      _isLoading = false;
      _isWeatherDataStale = false;
      _isCurrentWeatherDataStale = false;
      _errorMessage = message;
    });
    _clockTimer?.cancel();
    _currentRefreshTimer?.cancel();
    _refreshTimer?.cancel();
    _liveWeather.value = null;
    _currentWeatherFetchedAt = null;
    _weatherFetchedAt = null;
  }

  void _onCityChanged(String value) {
    _beginWeatherSession();
    _selectedSuggestion = null;
    _selectedSavedLocation = null;
    setState(() {
      _errorMessage = '';
      _weather = null;
      _isWeatherPanelOpen = false;
      _isLoading = false;
      _isWeatherDataStale = false;
      _isCurrentWeatherDataStale = false;
      _isOffline = false;
    });
    _liveWeather.value = null;
    _clockTimer?.cancel();
    _currentRefreshTimer?.cancel();
    _refreshTimer?.cancel();
    _queueSuggestions(value);
  }

  void _dismissKeyboard() {
    _cancelSuggestions();
    _cityFocusNode.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_showSuggestions && !_isSuggesting) return;
    setState(() {
      _showSuggestions = false;
      _isSuggesting = false;
    });
  }

  void _clearCityInput() {
    _beginWeatherSession();
    _cancelSuggestions();
    _cityController.clear();
    setState(() {
      _selectedSuggestion = null;
      _selectedSavedLocation = null;
      _suggestions = [];
      _showSuggestions = false;
      _isSuggesting = false;
      _errorMessage = '';
      _weather = null;
      _isWeatherPanelOpen = false;
      _isLoading = false;
      _isWeatherDataStale = false;
      _isCurrentWeatherDataStale = false;
    });
    _liveWeather.value = null;
    _clockTimer?.cancel();
    _currentRefreshTimer?.cancel();
    _refreshTimer?.cancel();
  }

  void _queueSuggestions(String value) {
    _cancelSuggestions();
    final requestId = _suggestionRequestId;
    final query = value.trim();

    if (query.length < 2) {
      setState(() {
        _suggestions = [];
        _isSuggesting = false;
        _showSuggestions = false;
      });
      return;
    }

    setState(() {
      _isSuggesting = true;
      _showSuggestions = true;
    });

    _suggestionTimer = Timer(const Duration(milliseconds: 260), () async {
      try {
        final suggestions = await _weatherService.searchCities(query);
        if (!mounted || requestId != _suggestionRequestId) return;
        if (_normalize(_cityController.text) == _normalize(query)) {
          setState(() {
            _suggestions = suggestions;
            _showSuggestions = suggestions.isNotEmpty;
            _isSuggesting = false;
          });
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_suggestionsScrollController.hasClients) {
              _suggestionsScrollController.jumpTo(0);
            }
          });
        }
      } catch (error) {
        if (!mounted ||
            requestId != _suggestionRequestId ||
            _normalize(_cityController.text) != _normalize(query)) {
          return;
        }
        if (error is WeatherConnectionException ||
            error is WeatherServiceException) {
          setState(() {
            _suggestions = [];
            _showSuggestions = false;
            _isSuggesting = false;
            _errorMessage = _weatherErrorMessage(error);
          });
          return;
        }
        setState(() {
          _suggestions = [];
          _showSuggestions = false;
          _isSuggesting = false;
        });
      }
    });
  }

  void _cancelSuggestions() {
    _suggestionRequestId++;
    _suggestionTimer?.cancel();
  }

  void _selectSuggestion(CitySuggestion suggestion) {
    _selectedSavedLocation = null;
    _selectedSuggestion = suggestion;
    _cityController.text = suggestion.label;
    setState(() {
      _suggestions = [];
      _showSuggestions = false;
      _isSuggesting = false;
      _errorMessage = '';
    });
    _getWeather();
  }

  void _quickSearch(String city) {
    _selectedSavedLocation = null;
    _selectedSuggestion = null;
    _cityController.text = city;
    setState(() {
      _suggestions = [];
      _showSuggestions = false;
      _isSuggesting = false;
      _errorMessage = '';
    });
    _getWeather();
  }

  void _openSavedLocation(SavedLocation location) {
    _selectedSavedLocation = location;
    _selectedSuggestion =
        location.latitude == null || location.longitude == null
        ? null
        : CitySuggestion(
            id: location.stableKey,
            sourceId: location.sourceId,
            name: location.name,
            country: location.country,
            admin1: location.admin1,
            admin2: location.admin2,
            countryCode: location.countryCode,
            timezoneId: location.timezoneId,
            latitude: location.latitude!,
            longitude: location.longitude!,
            label: location.label,
          );
    _cityController.text = location.label;
    setState(() {
      _suggestions = [];
      _showSuggestions = false;
      _isSuggesting = false;
      _errorMessage = '';
    });
    _getWeather();
  }

  Future<void> _loadSavedLocations(String languageCode, int refreshId) async {
    await Future.wait([
      _loadRecentLocations(languageCode, refreshId),
      _loadFavoriteLocations(languageCode, refreshId),
    ]);
  }

  bool _canApplyLocations(String languageCode, int refreshId) =>
      mounted &&
      refreshId == _savedLocationsRefreshId &&
      _activeLanguageCode == languageCode;

  List<SavedLocation> _boundedRecentCities(Iterable<SavedLocation> cities) =>
      RecentCitiesStore.normalizeLocations(
        cities,
      ).take(RecentCitiesStore.maxRecentCities).toList(growable: false);

  Future<void> _loadRecentLocations(String languageCode, int refreshId) async {
    while (_canApplyLocations(languageCode, refreshId)) {
      final revision = _recentCitiesRevision;
      final stored = await _loadRecentLocationsFromStorage();
      if (stored == null || !_canApplyLocations(languageCode, refreshId))
        return;
      if (revision != _recentCitiesRevision) continue;
      // La rete serve a tradurre le etichette, non a rendere disponibili
      // le città già presenti sul dispositivo.
      setState(() => _recentCities = _boundedRecentCities(stored));
      _maybeShowV5FeatureHint();
      final recent = await _localizeLocations(
        _boundedRecentCities(stored),
        languageCode,
      );
      if (!_canApplyLocations(languageCode, refreshId)) return;
      // Se l'utente modifica la lista durante la rete, ripartiamo dai dati
      // salvati: replaceAll non deve mai ripristinare una vecchia fotografia.
      if (revision != _recentCitiesRevision) continue;
      final normalized = _boundedRecentCities(recent);
      setState(() => _recentCities = normalized);
      await _persistRecentLocations(normalized);
      return;
    }
  }

  Future<void> _loadFavoriteLocations(
    String languageCode,
    int refreshId,
  ) async {
    while (_canApplyLocations(languageCode, refreshId)) {
      final revision = _favoriteCitiesRevision;
      final stored = await _loadFavoriteLocationsFromStorage();
      if (stored == null || !_canApplyLocations(languageCode, refreshId))
        return;
      if (revision != _favoriteCitiesRevision) continue;
      setState(() => _favoriteCities = stored);
      _maybeShowV5FeatureHint();
      final favorites = await _localizeLocations(stored, languageCode);
      if (!_canApplyLocations(languageCode, refreshId)) return;
      if (revision != _favoriteCitiesRevision) continue;
      setState(() => _favoriteCities = favorites);
      await _persistFavoriteLocations(favorites);
      return;
    }
  }

  Future<List<SavedLocation>?> _loadRecentLocationsFromStorage() async {
    try {
      return await _recentCitiesRepository.load();
    } catch (_) {
      return null;
    }
  }

  Future<List<SavedLocation>?> _loadFavoriteLocationsFromStorage() async {
    try {
      return await _favoriteCitiesRepository.load();
    } catch (_) {
      return null;
    }
  }

  Future<void> _persistRecentLocations(List<SavedLocation> locations) async {
    try {
      await _recentCitiesRepository.replaceAll(locations);
    } catch (_) {
      // La UI resta utilizzabile anche se il dispositivo rifiuta il salvataggio.
    }
  }

  Future<void> _persistFavoriteLocations(List<SavedLocation> locations) async {
    try {
      await _favoriteCitiesRepository.replaceAll(locations);
    } catch (_) {
      // La UI resta utilizzabile anche se il dispositivo rifiuta il salvataggio.
    }
  }

  Future<void> _rememberCity(WeatherViewModel weather) async {
    if (weather.savedLocation.label.trim().isEmpty) return;
    final revision = ++_recentCitiesRevision;
    try {
      final updated = await _recentCitiesRepository.remember(
        weather.savedLocation,
      );
      if (mounted && revision == _recentCitiesRevision) {
        setState(() => _recentCities = _boundedRecentCities(updated));
      }
    } catch (_) {
      // Mantiene utilizzabile l'app anche se il dispositivo rifiuta il salvataggio.
    }
  }

  Future<void> _clearRecentCities() async {
    final revision = ++_recentCitiesRevision;
    final previous = _recentCities;
    setState(() => _recentCities = []);
    try {
      await _recentCitiesRepository.clear();
    } catch (_) {
      if (!mounted || revision != _recentCitiesRevision) return;
      setState(() => _recentCities = previous);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(context.strings.recentClearFailed)),
        );
    }
  }

  Future<void> _showRecentCitiesManager() async {
    var ordered = List<SavedLocation>.of(_boundedRecentCities(_recentCities));
    final updated = await showDialog<List<SavedLocation>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, updateDialog) => AlertDialog(
          title: Text(context.strings.manageRecentCities),
          content: SizedBox(
            width: 420,
            height: math.min(
              ordered.length * 72.0,
              math.max(72.0, MediaQuery.sizeOf(dialogContext).height * .48),
            ),
            child: ReorderableListView.builder(
              buildDefaultDragHandles: false,
              itemCount: ordered.length,
              onReorderItem: (oldIndex, newIndex) => updateDialog(() {
                final city = ordered.removeAt(oldIndex);
                ordered.insert(newIndex, city);
              }),
              itemBuilder: (context, index) {
                final location = ordered[index];
                return ListTile(
                  key: ValueKey(location.stableKey),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: ReorderableDragStartListener(
                    index: index,
                    child: Tooltip(
                      message: context.strings.dragToReorder,
                      child: const Icon(Icons.drag_indicator_rounded),
                    ),
                  ),
                  title: Text(location.label),
                  trailing: IconButton(
                    key: ValueKey('remove-recent-${location.stableKey}'),
                    tooltip: context.strings.removeRecentCity,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () =>
                        updateDialog(() => ordered.removeAt(index)),
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(context.strings.cancel),
            ),
            FilledButton(
              key: const ValueKey('save-recent-order'),
              onPressed: () => Navigator.pop(dialogContext, List.of(ordered)),
              child: Text(context.strings.saveOrder),
            ),
          ],
        ),
      ),
    );
    if (!mounted || updated == null) return;
    final previous = List<SavedLocation>.of(_recentCities);
    final revision = ++_recentCitiesRevision;
    final bounded = _boundedRecentCities(updated);
    setState(() => _recentCities = bounded);
    try {
      final saved = await _recentCitiesRepository.replaceAll(bounded);
      if (mounted && revision == _recentCitiesRevision) {
        setState(() => _recentCities = _boundedRecentCities(saved));
      }
    } catch (_) {
      if (!mounted || revision != _recentCitiesRevision) return;
      setState(() => _recentCities = previous);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.strings.recentSaveFailed)));
    }
  }

  Future<void> _showFavoritesReorder() async {
    var ordered = List<SavedLocation>.of(_favoriteCities);
    final updated = await showDialog<List<SavedLocation>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, updateDialog) => AlertDialog(
          title: Text(context.strings.reorderFavorites),
          content: SizedBox(
            width: 420,
            height: math.min(
              ordered.length * 60.0,
              math.max(60.0, MediaQuery.sizeOf(dialogContext).height * .48),
            ),
            child: ReorderableListView.builder(
              buildDefaultDragHandles: true,
              itemCount: ordered.length,
              onReorderItem: (oldIndex, newIndex) => updateDialog(() {
                final city = ordered.removeAt(oldIndex);
                ordered.insert(newIndex, city);
              }),
              itemBuilder: (context, index) => ListTile(
                key: ValueKey(ordered[index].stableKey),
                title: Text(ordered[index].label),
                leading: const Icon(Icons.drag_indicator_rounded),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(context.strings.cancel),
            ),
            FilledButton(
              key: const ValueKey('save-favorites-order'),
              onPressed: () => Navigator.pop(dialogContext, ordered),
              child: Text(context.strings.saveOrder),
            ),
          ],
        ),
      ),
    );
    if (!mounted || updated == null) return;
    final previous = List<SavedLocation>.of(_favoriteCities);
    final revision = ++_favoriteCitiesRevision;
    setState(() => _favoriteCities = updated);
    try {
      final saved = await _favoriteCitiesRepository.replaceAll(updated);
      if (mounted && revision == _favoriteCitiesRevision) {
        setState(() => _favoriteCities = saved);
      }
    } catch (_) {
      if (!mounted || revision != _favoriteCitiesRevision) return;
      setState(() => _favoriteCities = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.strings.favoriteSaveFailed)),
      );
    }
  }

  bool _isFavorite(SavedLocation city) {
    return _favoriteCities.any((value) => value.stableKey == city.stableKey);
  }

  Future<void> _toggleStartupCity(WeatherViewModel weather) async {
    if (_savingStartupCity) return;
    final location = weather.savedLocation;
    if (location.name.isEmpty ||
        location.label.isEmpty ||
        (location.sourceId == null && location.latitude == null))
      return;
    final previous = _startupCity;
    final removing = previous?.stableKey == location.stableKey;
    _startupCityChoiceRevision++;
    _savingStartupCity = true;
    setState(() => _startupCity = removing ? null : location);
    try {
      if (removing) {
        await _startupCityRepository.clear();
      } else {
        await _startupCityRepository.save(location);
        if (mounted) unawaited(_dismissStartupCityHint());
      }
    } catch (_) {
      if (mounted) {
        setState(() => _startupCity = previous);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.strings.settingsSaveFailed)),
        );
      }
    } finally {
      _savingStartupCity = false;
    }
  }

  Future<void> _toggleFavorite(WeatherViewModel weather) async {
    final location = weather.savedLocation;
    if (location.label.trim().isEmpty) return;
    final revision = ++_favoriteCitiesRevision;
    final wasFavorite = _isFavorite(location);
    setState(() {
      _favoriteCities = wasFavorite
          ? _favoriteCities
                .where((value) => value.stableKey != location.stableKey)
                .toList()
          : [location, ..._favoriteCities];
    });
    try {
      final updated = await _favoriteCitiesRepository.toggle(location);
      if (mounted && revision == _favoriteCitiesRevision) {
        setState(() => _favoriteCities = updated);
      }
    } catch (_) {
      if (!mounted || revision != _favoriteCitiesRevision) return;
      setState(() {
        _favoriteCities = wasFavorite
            ? [location, ..._favoriteCities]
            : _favoriteCities
                  .where((value) => value.stableKey != location.stableKey)
                  .toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.strings.favoriteSaveFailed)),
      );
    }
  }

  Future<void> _showFavoritesOverview() async {
    final locations = List<SavedLocation>.of(_favoriteCities);
    final summaries = Future.wait(
      locations.map((location) async {
        try {
          return await _weatherService.getWeatherSummaryForSavedLocation(
            location,
          );
        } catch (_) {
          return null;
        }
      }),
    );
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.strings.favoritesOverview),
        content: SizedBox(
          width: 520,
          child: FutureBuilder<List<WeatherViewModel?>>(
            future: summaries,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final data = snapshot.data!;
              return ListView.separated(
                shrinkWrap: true,
                itemCount: locations.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final weather = data[index];
                  final location = locations[index];
                  return ListTile(
                    key: ValueKey('favorite-summary-${location.stableKey}'),
                    tileColor: const Color(0xFFEAF2FF),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(17),
                      side: const BorderSide(color: Color(0xFFD4E3FA)),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 5,
                    ),
                    title: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            weather == null
                                ? const Icon(Icons.cloud_off_rounded)
                                : Image.asset(
                                    weather.iconUrl,
                                    width: 42,
                                    height: 42,
                                    errorBuilder: (_, _, _) =>
                                        const Icon(Icons.cloud_rounded),
                                  ),
                            if (weather != null) ...[
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${weather.temperature}${weather.temperatureUnit}',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(location.label),
                      ],
                    ),
                    subtitle: Text(
                      weather == null
                          ? context.strings.notAvailable
                          : weather.precipitationProbability == null
                          ? weather.description
                          : '${weather.description} · ${weather.precipitationProbability}%',
                    ),
                    onTap: weather == null
                        ? null
                        : () {
                            Navigator.of(dialogContext).pop();
                            _openSavedLocation(location);
                          },
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(context.strings.close),
          ),
        ],
      ),
    );
  }

  Future<List<SavedLocation>> _localizeLocations(
    List<SavedLocation> locations,
    String languageCode,
  ) async {
    return Future.wait(
      locations.map((location) async {
        var candidate = location;
        var hasVerifiedCountry = false;
        try {
          candidate = _weatherService.standardizeSavedLocationCountry(location);
          hasVerifiedCountry = true;
        } catch (_) {
          // La localizzazione di rete può ancora riparare i dati incompleti.
        }
        if (hasVerifiedCountry &&
            candidate.languageCode == languageCode &&
            candidate.sourceId != null &&
            candidate.countryCode != null &&
            candidate.timezoneId != null &&
            _hasCompleteAdministrativeLabel(candidate)) {
          return candidate;
        }
        try {
          return await _weatherService.localizeSavedLocation(candidate);
        } catch (_) {
          return candidate;
        }
      }),
    );
  }

  bool _hasCompleteAdministrativeLabel(SavedLocation location) {
    final admin1 = location.admin1?.trim();
    if (admin1 == null || admin1.isEmpty) return true;
    final normalizedAdmin = _normalize(admin1);
    final occurrences = location.label
        .split(',')
        .map(_normalize)
        .where((part) => part == normalizedAdmin)
        .length;
    final adminMatchesName = normalizedAdmin == _normalize(location.name);
    return adminMatchesName ? occurrences == 1 : occurrences >= 1;
  }

  void _showSearchPanel() {
    _resetSearchPanel();
  }

  void _resetSearchPanel({String errorMessage = ''}) {
    _beginWeatherSession();
    _cancelSuggestions();
    _clockTimer?.cancel();
    _cityController.clear();
    setState(() {
      _weather = null;
      _isWeatherPanelOpen = false;
      _isLoading = false;
      _isSuggesting = false;
      _showSuggestions = false;
      _suggestions = [];
      _selectedSuggestion = null;
      _selectedSavedLocation = null;
      _errorMessage = errorMessage;
      _isWeatherDataStale = false;
      _isCurrentWeatherDataStale = false;
      _isOffline = false;
    });
    _liveWeather.value = null;
    _currentWeatherFetchedAt = null;
    _weatherFetchedAt = null;
    _forecastViewSelected = false;
    _maybeShowV5FeatureHint();
    _currentRefreshTimer?.cancel();
    _refreshTimer?.cancel();
  }

  WeatherViewModel _validForecast(
    WeatherViewModel weather,
    DateTime? downloaded,
  ) {
    if (downloaded == null ||
        (weather.todayHours.isEmpty &&
            weather.hourlyForecast.isEmpty &&
            weather.dailyForecast.isEmpty) ||
        CachedWeatherSnapshot.forecastValid(downloaded, _now()))
      return weather;
    return weather.copyWith(
      todayHours: const [],
      hourlyForecast: const [],
      dailyForecast: const [],
    );
  }

  void _startClock() {
    _clockTimer?.cancel();
    final current = _weather;
    if (!mounted || !_isForeground || current == null) return;
    final initial = _validForecast(
      _weatherService.refreshLiveFields(current),
      _weatherFetchedAt,
    );
    _liveWeather.value = initial;
    if (!_sameLocalDate(current.localNow, initial.localNow) ||
        initial.hourlyForecast.length != current.hourlyForecast.length ||
        initial.dailyForecast.length != current.dailyForecast.length) {
      setState(() => _weather = initial);
    }
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _weather == null) return;
      final previous = _liveWeather.value ?? _weather!;
      final updated = _validForecast(
        _weatherService.refreshLiveFields(previous),
        _weatherFetchedAt,
      );
      _liveWeather.value = updated;
      if (!_sameLocalDate(_weather!.localNow, updated.localNow) ||
          updated.hourlyForecast.length != _weather!.hourlyForecast.length ||
          updated.dailyForecast.length != _weather!.dailyForecast.length) {
        setState(() => _weather = updated);
      }
      if (!_sameLocalDate(previous.localNow, updated.localNow)) {
        unawaited(_refreshWeatherIfStale(force: true));
      }
    });
  }

  bool _sameLocalDate(DateTime? first, DateTime second) =>
      first != null &&
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;

  void _scheduleRefresh() {
    _refreshTimer?.cancel();
    if (!mounted || !_isForeground) return;
    if (_weather == null || widget.refreshTtl <= Duration.zero) return;
    final fetchedAt = _weatherFetchedAt;
    final elapsed = fetchedAt == null
        ? Duration.zero
        : _now().difference(fetchedAt);
    final remaining = widget.refreshTtl - elapsed;
    final delay = remaining > Duration.zero ? remaining : Duration.zero;
    _refreshTimer = Timer(delay, () {
      unawaited(_refreshWeatherIfStale(force: true));
    });
  }

  void _scheduleCurrentRefresh() {
    _currentRefreshTimer?.cancel();
    if (!mounted || !_isForeground) return;
    if (_weather == null || widget.currentRefreshTtl <= Duration.zero) return;
    final fetchedAt = _currentWeatherFetchedAt;
    final elapsed = fetchedAt == null
        ? Duration.zero
        : _now().difference(fetchedAt);
    final remaining = widget.currentRefreshTtl - elapsed;
    final delay = remaining > Duration.zero ? remaining : Duration.zero;
    _currentRefreshTimer = Timer(delay, () {
      unawaited(_refreshCurrentWeatherIfStale(force: true));
    });
  }

  Future<bool> _refreshCurrentWeatherIfStale({bool force = false}) {
    if (!mounted || !_isForeground) return Future.value(false);
    final weather = _weather;
    final fetchedAt = _currentWeatherFetchedAt;
    if (weather == null || _isLoading) return Future.value(false);
    final fullRefresh = _refreshFuture;
    if (fullRefresh != null) return fullRefresh;
    if (!force &&
        fetchedAt != null &&
        _now().difference(fetchedAt) < widget.currentRefreshTtl) {
      _scheduleCurrentRefresh();
      return Future.value(true);
    }
    final existing = _currentRefreshFuture;
    if (existing != null) return existing;
    late final Future<bool> pending;
    pending = _performCurrentRefresh(weather).whenComplete(() {
      if (identical(_currentRefreshFuture, pending))
        _currentRefreshFuture = null;
    });
    return _currentRefreshFuture = pending;
  }

  Future<bool> _performCurrentRefresh(WeatherViewModel previous) async {
    final requestId = ++_weatherRequestId;
    try {
      final updated = await _weatherService.getCurrentWeatherForSavedLocation(
        previous.savedLocation,
        previous,
      );
      if (!mounted || requestId != _weatherRequestId || _weather == null) {
        return false;
      }
      setState(() {
        _weather = updated;
        _currentWeatherFetchedAt = _now();
        _isCurrentWeatherDataStale = false;
        _isOffline = false;
      });
      _liveWeather.value = updated;
      unawaited(_persistWeatherCache(updated));
      unawaited(_weatherWidgetRepository.update(updated));
      _currentRefreshFailures = 0;
      _startClock();
      _scheduleCurrentRefresh();
      if (!_sameLocalDate(_forecastLocalDate, updated.localNow)) {
        // La risposta corrente può attraversare mezzanotte prima del tick:
        // le serie conservate hanno ancora la data dell'ultimo fetch completo.
        unawaited(_refreshWeatherIfStale(force: true));
      }
      return true;
    } catch (error) {
      if (!mounted || requestId != _weatherRequestId || _weather == null) {
        return false;
      }
      setState(() {
        _isCurrentWeatherDataStale = true;
        _isOffline =
            _isOffline ||
            (error is WeatherConnectionException &&
                error is! WeatherTimeoutException);
      });
      _currentRefreshTimer?.cancel();
      if (_isForeground && widget.currentRefreshTtl > Duration.zero) {
        final delay = _retryDelay(
          error,
          ++_currentRefreshFailures,
          widget.currentRefreshTtl,
        );
        if (delay != null) {
          _currentRefreshTimer = Timer(delay, () {
            unawaited(_refreshCurrentWeatherIfStale(force: true));
          });
        }
      }
      return false;
    }
  }

  Future<bool> _refreshWeatherIfStale({bool force = false}) {
    if (!mounted || !_isForeground) return Future.value(false);
    final weather = _weather;
    final fetchedAt = _weatherFetchedAt;
    if (weather == null || _isLoading) return Future.value(false);
    final currentRefresh = _currentRefreshFuture;
    if (currentRefresh != null) {
      final sessionId = _weatherSessionId;
      return currentRefresh.then(
        (_) => mounted && sessionId == _weatherSessionId
            ? _refreshWeatherIfStale(force: force)
            : false,
      );
    }
    if (!force &&
        fetchedAt != null &&
        _now().difference(fetchedAt) < widget.refreshTtl) {
      _scheduleRefresh();
      return Future.value(true);
    }
    final existing = _refreshFuture;
    if (existing != null) return existing;
    late final Future<bool> pending;
    pending = _performAutomaticRefresh(weather).whenComplete(() {
      if (identical(_refreshFuture, pending)) _refreshFuture = null;
    });
    return _refreshFuture = pending;
  }

  Future<bool> _performAutomaticRefresh(WeatherViewModel previous) async {
    _currentRefreshTimer?.cancel();
    final requestId = ++_weatherRequestId;
    try {
      final updated = await _weatherService.getWeatherForSavedLocation(
        previous.savedLocation,
      );
      if (!mounted || requestId != _weatherRequestId || _weather == null) {
        return false;
      }
      setState(() {
        _weather = updated;
        _currentWeatherFetchedAt = _now();
        _weatherFetchedAt = _now();
        _forecastLocalDate = updated.localNow;
        _isWeatherDataStale = false;
        _isCurrentWeatherDataStale = false;
        _isOffline = false;
        _cachedLoadFailure = null;
      });
      _liveWeather.value = updated;
      unawaited(_persistWeatherCache(updated));
      unawaited(_loadAirQuality(updated));
      unawaited(_weatherWidgetRepository.update(updated));
      _fullRefreshFailures = 0;
      _currentRefreshFailures = 0;
      _startClock();
      _scheduleCurrentRefresh();
      _scheduleRefresh();
      return true;
    } catch (error) {
      if (!mounted || requestId != _weatherRequestId || _weather == null) {
        return false;
      }
      setState(() {
        _isWeatherDataStale = true;
        _isOffline =
            _isOffline ||
            (error is WeatherConnectionException &&
                error is! WeatherTimeoutException);
      });
      _refreshTimer?.cancel();
      if (_isForeground && widget.refreshTtl > Duration.zero) {
        final delay = _retryDelay(
          error,
          ++_fullRefreshFailures,
          const Duration(minutes: 2),
        );
        if (delay != null) {
          _refreshTimer = Timer(delay, () {
            unawaited(_refreshWeatherIfStale(force: true));
          });
        }
      }
      return false;
    }
  }

  Duration? _retryDelay(Object error, int failures, Duration initialDelay) {
    if (failures > 3 || (error is WeatherHttpException && !error.isTemporary)) {
      return null;
    }
    final backoff = initialDelay * (1 << (failures - 1));
    final retryAfter = error is WeatherHttpException ? error.retryAfter : null;
    return retryAfter != null && retryAfter > backoff ? retryAfter : backoff;
  }

  Future<void> _refreshWeatherManually() async {
    if (_isManualRefreshing || _isLoading || _weather == null) return;
    _fullRefreshFailures = 0;
    final sessionId = _weatherSessionId;
    setState(() => _isManualRefreshing = true);
    final updated = await _refreshWeatherIfStale(force: true);
    if (!mounted || sessionId != _weatherSessionId) return;
    setState(() => _isManualRefreshing = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(
            updated
                ? context.strings.weatherUpdated
                : context.strings.weatherUpdateFailed,
          ),
        ),
      );
  }

  Future<void> _showLegalInformation() {
    final strings = context.strings;
    return showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680, maxHeight: 720),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        strings.privacySourcesLicenses,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: strings.close,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _LegalSection(
                  title: strings.developerAndContacts,
                  body: strings.developerAndContactsBody,
                ),
                _LegalSection(
                  title: strings.processedData,
                  body: strings.processedDataBody,
                ),
                _LegalSection(
                  title: strings.sourcesAndLicenses,
                  body: strings.sourcesAndLicensesBody,
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _ExternalLink(
                      label: strings.privacyPolicy,
                      url:
                          'https://weather-app-blond-six-70.vercel.app/privacy.html',
                    ),
                    const _ExternalLink(
                      label: 'Open-Meteo',
                      url: 'https://open-meteo.com/en/terms',
                    ),
                    const _ExternalLink(
                      label: 'GeoNames',
                      url: 'https://www.geonames.org/',
                    ),
                    const _ExternalLink(
                      label: 'Copernicus CAMS',
                      url: 'https://atmosphere.copernicus.eu/',
                    ),
                    const _ExternalLink(
                      label: 'Unicode CLDR',
                      url: 'https://www.unicode.org/license.txt',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  strings.weatherDisclaimer,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showSettings() async {
    final strings = context.strings;
    final selected = await showModalBottomSheet<_SettingsSelection>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF2563EB), Color(0xFF0891B2)],
                      ),
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x332563EB),
                          blurRadius: 14,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.tune_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      strings.settings,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            fontWeight: FontWeight.w900,
                            color: const Color(0xFF0F172A),
                          ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _SettingsSectionCard(
                icon: Icons.translate_rounded,
                title: strings.language,
                description: strings.languageDescription,
                child: RadioGroup<AppLanguageMode>(
                  groupValue: widget.languageMode,
                  onChanged: (value) {
                    if (value != null) {
                      Navigator.of(
                        context,
                      ).pop(_SettingsSelection.language(value));
                    }
                  },
                  child: Column(
                    children: [
                      _SettingsRadioTile<AppLanguageMode>(
                        value: AppLanguageMode.system,
                        selectedValue: widget.languageMode,
                        title: strings.systemLanguage,
                        subtitle: strings.systemLanguageDescription,
                      ),
                      _SettingsRadioTile<AppLanguageMode>(
                        value: AppLanguageMode.italian,
                        selectedValue: widget.languageMode,
                        title: strings.italian,
                      ),
                      _SettingsRadioTile<AppLanguageMode>(
                        value: AppLanguageMode.english,
                        selectedValue: widget.languageMode,
                        title: strings.english,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _SettingsSectionCard(
                icon: Icons.straighten_rounded,
                title: strings.measurementUnits,
                description: strings.measurementUnitsDescription,
                child: RadioGroup<WeatherUnitSystem>(
                  groupValue: _unitSystem,
                  onChanged: (value) {
                    if (value != null) {
                      Navigator.of(
                        context,
                      ).pop(_SettingsSelection.units(value));
                    }
                  },
                  child: Column(
                    children: [
                      _SettingsRadioTile<WeatherUnitSystem>(
                        value: WeatherUnitSystem.metric,
                        selectedValue: _unitSystem,
                        title: strings.metricUnits,
                        subtitle: strings.metricUnitsDescription,
                      ),
                      _SettingsRadioTile<WeatherUnitSystem>(
                        value: WeatherUnitSystem.imperial,
                        selectedValue: _unitSystem,
                        title: strings.imperialUnits,
                        subtitle: strings.imperialUnitsDescription,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const _AutomaticWidgetSetting(),
              const SizedBox(height: 12),
              _SettingsSectionCard(
                icon: Icons.auto_awesome_rounded,
                title: strings.releaseHistory,
                description: strings.whatsNewDescription,
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const ValueKey('show-whats-new-button'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) widget.onShowWhatsNew();
                      });
                    },
                    icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: Text(strings.discoverWhatsNew),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF1D4ED8),
                      backgroundColor: const Color(0xFFF4F8FF),
                      side: const BorderSide(color: Color(0xFFBDD2F6)),
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || selected == null) return;
    final languageMode = selected.languageMode;
    if (languageMode != null) {
      if (languageMode != widget.languageMode) _resetSearchPanel();
      widget.onLanguageChanged(languageMode);
      return;
    }
    final unitSystem = selected.unitSystem;
    if (unitSystem == null) return;
    _unitSystemRequestId++;
    _unitChangeTail = _unitChangeTail.then((_) => _applyUnitSystem(unitSystem));
    await _unitChangeTail;
  }

  Future<void> _applyUnitSystem(WeatherUnitSystem unitSystem) async {
    if (!mounted) return;
    // Durante l'attesa può iniziare la ricerca di un'altra città: aspetta
    // anche quella prima di modificare le unità usate dal servizio.
    while (mounted) {
      final pending =
          _weatherLoadFuture ?? _refreshFuture ?? _currentRefreshFuture;
      if (pending == null) break;
      await pending;
    }
    if (!mounted) return;
    if (unitSystem == _unitSystem) {
      await _saveUnitSystem(unitSystem);
      return;
    }
    final previousUnitSystem = _unitSystem;
    final sessionId = _weatherSessionId;
    setState(() => _unitSystem = unitSystem);
    _weatherService.setUnitSystem(unitSystem);
    if (_weather != null) {
      final refreshed = await _refreshWeatherIfStale(force: true);
      if (!mounted) return;
      if (!refreshed && sessionId == _weatherSessionId) {
        setState(() => _unitSystem = previousUnitSystem);
        _weatherService.setUnitSystem(previousUnitSystem);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(context.strings.weatherUpdateFailed)),
          );
        return;
      }
    }
    if (!mounted) return;
    await _saveUnitSystem(unitSystem);
  }

  Future<void> _saveUnitSystem(WeatherUnitSystem unitSystem) async {
    try {
      await _weatherUnitsRepository.save(unitSystem);
    } catch (_) {
      if (!mounted || unitSystem != _unitSystem) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(context.strings.settingsSaveFailed)),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final weather = _weather;
    final sceneTheme = weather?.theme ?? WeatherTheme.standard;
    final orbTop = weather == null
        ? 0.07
        : _weatherService.celestialOrbTop(weather);

    // Sul telefono il meteo copre l'intera schermata: il gesto di ritorno deve
    // riportare alla ricerca come fa il pulsante "Cambia città", non uscire
    // dall'app. Negli altri formati i due pannelli convivono e il ritorno
    // mantiene il comportamento di sistema.
    final weatherPanelCoversScreen =
        _isWeatherPanelOpen && MediaQuery.sizeOf(context).width <= 620;

    return PopScope(
      canPop: !weatherPanelCoversScreen,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _showSearchPanel();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        body: Stack(
          children: [
            Positioned.fill(
              child: ValueListenableBuilder<WeatherViewModel?>(
                valueListenable: _liveWeather,
                builder: (context, liveWeather, _) {
                  final displayed = liveWeather ?? weather;
                  return RepaintBoundary(
                    key: const ValueKey('weather-scene-repaint-boundary'),
                    child: WeatherScene(
                      theme: displayed?.theme ?? sceneTheme,
                      orbTop: displayed == null
                          ? orbTop
                          : _weatherService.celestialOrbTop(displayed),
                      celestialOrbVisible: displayed == null
                          ? true
                          : _weatherService.celestialOrbVisible(displayed),
                      isDaylight: displayed?.isDaylight,
                      cloudCover: displayed?.cloudCover ?? 0,
                      weatherCode: displayed?.weatherCode ?? 0,
                      windSpeed: displayed?.windSpeed ?? 0,
                      dawnAmount: displayed?.dawnAmount ?? 0,
                      sunsetAmount: displayed?.sunsetAmount ?? 0,
                      twilightAmount: displayed?.twilightAmount ?? 0,
                    ),
                  );
                },
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, viewport) {
                  if (viewport.maxWidth <= 0 || viewport.maxHeight <= 0) {
                    return const ColoredBox(color: Colors.white);
                  }

                  final isDesktop = viewport.maxWidth > 1040;
                  final isTablet =
                      viewport.maxWidth > 620 && viewport.maxWidth <= 1040;
                  final isMobile = !isDesktop && !isTablet;
                  // Scaffold removes the keyboard inset from the body context.
                  final keyboardVisible = _isSoftwareKeyboardVisible(
                    this.context,
                  );
                  final isMobileOverlay = isMobile && _isWeatherPanelOpen;
                  final preserveSceneDetails =
                      isMobileOverlay && weather != null;
                  final showMobileChrome =
                      !isMobileOverlay && !(isMobile && keyboardVisible);
                  final shellWidth = isDesktop ? 1240.0 : 780.0;
                  final availableWidth = math.max(1.0, viewport.maxWidth - 20);
                  final shellHeight = isDesktop
                      ? math.max(1.0, math.min(780.0, viewport.maxHeight - 28))
                      : isTablet
                      ? null
                      : math.max(
                          keyboardVisible ? 360.0 : 1.0,
                          viewport.maxHeight - 20,
                        );

                  return SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.manual,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: viewport.maxHeight,
                      ),
                      child: Center(
                        child: Container(
                          width: math.min(shellWidth, availableWidth),
                          height: shellHeight,
                          margin: EdgeInsets.symmetric(
                            vertical: isDesktop ? 14 : 10,
                          ),
                          child: _FrostedGlass(
                            radius: isDesktop ? 28 : 22,
                            blurSigma: preserveSceneDetails ? 5 : 22,
                            padding: EdgeInsets.all(
                              isDesktop
                                  ? 24
                                  : isMobileOverlay
                                  ? 0
                                  : 12,
                            ),
                            fills: isMobileOverlay
                                ? const [Color(0x4DFFFFFF), Color(0x33FFFFFF)]
                                : const [Color(0x73FFFFFF), Color(0x47FFFFFF)],
                            child: Column(
                              mainAxisSize: shellHeight == null
                                  ? MainAxisSize.min
                                  : MainAxisSize.max,
                              children: [
                                Offstage(
                                  offstage: !showMobileChrome,
                                  child: SizedBox(
                                    height: isDesktop ? 108 : 72,
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        Center(
                                          child: _BrandMark(
                                            width: isDesktop ? 520 : 330,
                                          ),
                                        ),
                                        Positioned(
                                          right: isDesktop ? 10 : 2,
                                          child: IconButton.filledTonal(
                                            key: const ValueKey(
                                              'settings-button',
                                            ),
                                            tooltip: context.strings.settings,
                                            onPressed: _showSettings,
                                            icon: const Icon(
                                              Icons.settings_outlined,
                                            ),
                                            style: IconButton.styleFrom(
                                              foregroundColor: const Color(
                                                0xFF173E78,
                                              ),
                                              backgroundColor: Colors.white
                                                  .withValues(alpha: .88),
                                              minimumSize: const Size(50, 50),
                                              elevation: 5,
                                              shadowColor: const Color(
                                                0xFF1E3A8A,
                                              ).withValues(alpha: .22),
                                              side: BorderSide(
                                                color: Colors.white.withValues(
                                                  alpha: .92,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  height: showMobileChrome
                                      ? (isDesktop ? 18 : 10)
                                      : 0,
                                ),
                                ExpandedOrIntrinsic(
                                  expanded: shellHeight != null,
                                  child: isDesktop
                                      ? Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Expanded(
                                              flex: 82,
                                              child: _searchPanel(),
                                            ),
                                            const SizedBox(width: 18),
                                            Expanded(
                                              flex: 118,
                                              child: _weatherPanel(
                                                isDesktop: true,
                                                isOverlay: false,
                                              ),
                                            ),
                                          ],
                                        )
                                      : _mobileOrTabletContent(
                                          isTablet: isTablet,
                                        ),
                                ),
                                Offstage(
                                  offstage: !showMobileChrome,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const SizedBox(height: 4),
                                      TextButton.icon(
                                        onPressed: _showLegalInformation,
                                        icon: const Icon(
                                          Icons.privacy_tip_outlined,
                                          size: 16,
                                        ),
                                        label: Text(
                                          context.strings.privacyAndSources,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        style: TextButton.styleFrom(
                                          foregroundColor: Colors.white,
                                          backgroundColor: const Color(
                                            0xE61E3A8A,
                                          ),
                                          elevation: 3,
                                          shadowColor: const Color(
                                            0xFF172554,
                                          ).withValues(alpha: .28),
                                          visualDensity: VisualDensity.compact,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 4,
                                          ),
                                          shape: const StadiumBorder(),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mobileOrTabletContent({required bool isTablet}) {
    if (isTablet) {
      return Column(
        children: [
          _searchPanel(),
          const SizedBox(height: 14),
          _weatherPanel(isDesktop: false, isOverlay: false),
        ],
      );
    }

    return Stack(
      children: [
        AnimatedOpacity(
          opacity: _isWeatherPanelOpen ? 0 : 1,
          duration: const Duration(milliseconds: 240),
          child: IgnorePointer(
            ignoring: _isWeatherPanelOpen,
            child: _searchPanel(),
          ),
        ),
        if (_isWeatherPanelOpen)
          Positioned.fill(
            child: _weatherPanel(isDesktop: false, isOverlay: true),
          ),
      ],
    );
  }

  Widget _searchPanel() {
    final strings = context.strings;
    final isMobile = MediaQuery.sizeOf(context).width <= 620;
    final keyboardVisible = isMobile && _isSoftwareKeyboardVisible(context);

    return _Panel(
      compact: isMobile,
      child: LayoutBuilder(
        builder: (context, panelConstraints) {
          final headerDetail = _searchHeaderDetail(context, panelConstraints);
          final headerToSearchGap = isMobile ? 9.0 : 14.0;
          final listSectionGap = isMobile ? 10.0 : 16.0;
          final labelToContentGap = isMobile ? 4.0 : 7.0;
          final header = Offstage(
            offstage: keyboardVisible || headerDetail == _SearchHeader.none,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.searchTitle,
                  style: TextStyle(
                    fontSize: isMobile ? 28 : 34,
                    height: .98,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFF101828),
                  ),
                ),
                if (headerDetail == _SearchHeader.complete) ...[
                  SizedBox(height: isMobile ? 7 : 10),
                  Text(
                    strings.searchSubtitle,
                    style: TextStyle(
                      fontSize: 16,
                      height: isMobile ? 1.32 : 1.46,
                      color: const Color(0xFF667085),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          );
          final headerVisible =
              !keyboardVisible && headerDetail != _SearchHeader.none;

          final cityLists = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_recentCities.isNotEmpty) ...[
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      WeatherSectionTitle(strings.recent),
                      TextButton.icon(
                        onPressed: _clearRecentCities,
                        icon: const Icon(Icons.delete_outline, size: 16),
                        label: Text(strings.clear),
                        style: TextButton.styleFrom(
                          foregroundColor: _destructiveActionColor,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: const Size(0, 28),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: labelToContentGap),
                _recentCityChips(),
                Align(
                  alignment: Alignment.centerRight,
                  child: KeyedSubtree(
                    key: _recentManagerHintKey,
                    child: TextButton.icon(
                      key: const ValueKey('manage-recent-cities'),
                      onPressed: _showRecentCitiesManager,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: Text(strings.manageRecentCities),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
              ],
              if (_favoriteCities.isNotEmpty) ...[
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      WeatherSectionTitle(strings.favorites),
                      TextButton.icon(
                        key: const ValueKey('favorites-overview'),
                        onPressed: _showFavoritesOverview,
                        icon: const Icon(
                          Icons.compare_arrows_rounded,
                          size: 17,
                        ),
                        label: Text(strings.openFavoritesOverview),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: const Size(0, 28),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: labelToContentGap),
                _favoriteCityChips(),
                Align(
                  alignment: Alignment.centerRight,
                  child: KeyedSubtree(
                    key: _favoritesReorderHintKey,
                    child: TextButton.icon(
                      key: const ValueKey('reorder-favorites'),
                      onPressed: _showFavoritesReorder,
                      icon: const Icon(Icons.swap_vert_rounded, size: 17),
                      label: Text(strings.reorderFavorites),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: listSectionGap),
              ],
              WeatherSectionTitle(strings.suggestedCities),
              SizedBox(height: labelToContentGap),
              _cityChips(strings.quickCities),
            ],
          );

          final scrollWholePanel =
              isMobile && !keyboardVisible && panelConstraints.maxHeight < 320;
          final content = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header,
              SizedBox(height: headerVisible ? headerToSearchGap : 0),
              SizedBox(
                height: keyboardVisible ? panelConstraints.maxHeight : null,
                child: _searchBox(),
              ),
              if (_errorMessage.isNotEmpty) ...[
                const SizedBox(height: 12),
                _Notice(message: _errorMessage),
              ],
              if (!keyboardVisible) ...[
                SizedBox(height: listSectionGap),
                if (scrollWholePanel)
                  cityLists
                else
                  FlexibleOrIntrinsic(
                    child: SingleChildScrollView(
                      key: const ValueKey('suggested-cities-scroll'),
                      child: cityLists,
                    ),
                  ),
              ],
            ],
          );
          return scrollWholePanel
              ? SingleChildScrollView(
                  key: const ValueKey('suggested-cities-scroll'),
                  child: content,
                )
              : content;
        },
      ),
    );
  }

  /// Alle città resta lo spazio che l'intestazione non occupa: sui telefoni
  /// compatti o con i caratteri di sistema ingranditi quello spazio si annulla
  /// e le città diventano irraggiungibili. L'intestazione è decorativa e viene
  /// quindi ridotta per gradi, come già avviene quando si apre la tastiera,
  /// per tenere sempre visibili ricerca e città.
  /// Le soglie sono verificate da `test/responsive_layout_test.dart`: se
  /// cambiano i testi o gli stili dell'intestazione vanno ritarate.
  _SearchHeader _searchHeaderDetail(
    BuildContext context,
    BoxConstraints panelConstraints,
  ) {
    // Nel layout in colonna il pannello cresce con il contenuto e scorre, così
    // le città restano raggiungibili senza ridurre l'intestazione.
    if (!panelConstraints.hasBoundedHeight) return _SearchHeader.complete;
    final available =
        panelConstraints.maxHeight / MediaQuery.textScalerOf(context).scale(1);
    if (available >= 540) return _SearchHeader.complete;
    if (available >= 420) return _SearchHeader.titleOnly;
    return _SearchHeader.none;
  }

  /// Gboard sull'emulatore può riservare pochi pixel per la barra stylus
  /// senza mostrare la QWERTY: sotto questa soglia il pannello resta normale.
  bool _isSoftwareKeyboardVisible(BuildContext context) {
    return MediaQuery.viewInsetsOf(context).bottom > 120;
  }

  Widget _recentCityChips() => _savedCityChips(_recentCities);

  Widget _favoriteCityChips() =>
      _savedCityChips(_favoriteCities, favorite: true);

  Widget _savedCityChips(List<SavedLocation> cities, {bool favorite = false}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = _cityChipGap;
        final itemWidth = _cityChipWidth(context, constraints.maxWidth, gap);
        return SingleChildScrollView(
          key: ValueKey(
            favorite ? 'favorite-cities-strip' : 'recent-cities-strip',
          ),
          scrollDirection: Axis.horizontal,
          // L'altezza segue l'etichetta più lunga, anche con font ingranditi.
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < cities.length; index++) ...[
                  if (index > 0) SizedBox(width: gap),
                  SizedBox(
                    key: ValueKey(
                      '${favorite ? 'favorite' : 'recent'}-city-${cities[index].stableKey}',
                    ),
                    width: itemWidth,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: _cityChipHeight),
                      child: _savedCityChip(cities[index], favorite: favorite),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  double get _cityChipGap => _errorMessage.isNotEmpty ? 6 : 7;
  double get _cityChipHeight => 44;

  int _cityTargetColumnCount(double availableWidth, double textScale) =>
      switch ((availableWidth, textScale)) {
        (< 380, >= 1.55) => 1,
        (_, >= 1.55) => 2,
        (< 330, _) => 2,
        (< 470, _) => 3,
        (< 760, _) => 4,
        _ => 5,
      };

  double _cityChipWidth(
    BuildContext context,
    double availableWidth,
    double gap,
  ) {
    final columns = _cityTargetColumnCount(
      availableWidth,
      MediaQuery.textScalerOf(context).scale(1),
    );
    return (availableWidth - gap * (columns - 1)) / columns;
  }

  Widget _cityChips(List<String> cities) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final availableWidth = constraints.maxWidth;
        final targetColumns = _cityTargetColumnCount(availableWidth, textScale);
        final columnCount = targetColumns.clamp(1, cities.length);
        final rowCount = (cities.length / columnCount).ceil();
        final minimumItemsPerRow = cities.length ~/ rowCount;
        final rowsWithOneExtraItem = cities.length % rowCount;
        final gap = _cityChipGap;
        var cityIndex = 0;

        return Column(
          key: const ValueKey('suggested-cities-grid'),
          children: [
            for (var rowIndex = 0; rowIndex < rowCount; rowIndex++) ...[
              Row(
                key: ValueKey('suggested-cities-row-$rowIndex'),
                children: [
                  for (
                    var itemIndex = 0;
                    itemIndex <
                        minimumItemsPerRow +
                            (rowIndex < rowsWithOneExtraItem ? 1 : 0);
                    itemIndex++
                  ) ...[
                    if (itemIndex > 0) SizedBox(width: gap),
                    Expanded(child: _cityChip(cities[cityIndex++])),
                  ],
                ],
              ),
              if (rowIndex < rowCount - 1) SizedBox(height: gap),
            ],
          ],
        );
      },
    );
  }

  Widget _savedCityChip(SavedLocation city, {bool favorite = false}) {
    final selected = _normalize(_cityController.text) == _normalize(city.label);
    final foreground = favorite
        ? const Color(0xFF6B4F00)
        : selected
        ? const Color(0xFF1E40AF)
        : const Color(0xFF1D4ED8);
    return Semantics(
      button: true,
      selected: selected,
      label: favorite
          ? '${city.label}, ${context.strings.text('preferita', 'favorite')}'
          : city.label,
      child: Material(
        color: favorite
            ? const Color(0xFFFFF3C4)
            : selected
            ? const Color(0xFFDBEAFE)
            : const Color(0xFFE0ECFF),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: favorite
              ? const BorderSide(color: Color(0xFFF4C542))
              : selected
              ? const BorderSide(color: Color(0xFF7BA6F8), width: 1.5)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openSavedLocation(city),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Center(
              child: Text(
                city.label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: foreground,
                  fontSize: 11,
                  height: 1.15,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cityChip(String city) {
    final selected =
        _normalize(_cityController.text) == _normalize(city) ||
        _normalize(_cityController.text.split(',').first) == _normalize(city);
    final labelStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w900,
      color: selected ? const Color(0xFF1E40AF) : const Color(0xFF1D4ED8),
    );
    return Semantics(
      key: ValueKey('suggested-city-$city'),
      button: true,
      selected: selected,
      child: Material(
        color: selected ? const Color(0xFFDBEAFE) : const Color(0xFFE0ECFF),
        shape: StadiumBorder(
          side: selected
              ? const BorderSide(color: Color(0xFF7BA6F8), width: 1.5)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _quickSearch(city),
          child: SizedBox(
            width: double.infinity,
            height: _cityChipHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(
                child: Text(
                  city,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  style: labelStyle,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _searchBox() {
    final keyboardVisible = _isSoftwareKeyboardVisible(context);
    final isMobile = MediaQuery.sizeOf(context).width <= 620;
    final controls = _searchControls(keyboardVisible: keyboardVisible);

    return LayoutBuilder(
      builder: (context, constraints) {
        final compactControls = constraints.maxWidth < 430;
        final controlsHeight = keyboardVisible && constraints.hasBoundedHeight
            ? (constraints.maxHeight - 43).clamp(0.0, double.infinity)
            : null;

        return Column(
          key: const ValueKey('search-box'),
          mainAxisSize: keyboardVisible ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              key: const ValueKey('city-label-row'),
              height: isMobile ? 27 : 36,
              child: Row(
                children: [
                  Expanded(child: WeatherSectionTitle(context.strings.city)),
                  Visibility(
                    visible: keyboardVisible,
                    maintainState: true,
                    child: TextButton.icon(
                      key: const ValueKey('close-keyboard'),
                      onPressed: _dismissKeyboard,
                      icon: const Icon(Icons.keyboard_hide_rounded, size: 18),
                      label: Text(context.strings.close),
                      style: TextButton.styleFrom(
                        foregroundColor: _destructiveActionColor,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: isMobile ? 4 : 7),
            SizedBox(height: controlsHeight, child: controls),
            if (!keyboardVisible) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.center,
                child: SizedBox(
                  width: compactControls ? double.infinity : null,
                  child: OutlinedButton.icon(
                    key: const ValueKey('use-current-location'),
                    onPressed: _isLoading ? null : _useCurrentLocation,
                    icon: const Icon(Icons.my_location_rounded, size: 18),
                    label: Text(context.strings.currentLocation),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF174A88),
                      backgroundColor: const Color(0xFFF4F9FF),
                      side: const BorderSide(
                        color: Color(0xFF8CB9ED),
                        width: 1.2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      minimumSize: const Size(0, 46),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 8,
                      ),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _searchControls({required bool keyboardVisible}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 430;
        final controlHeight = compact ? 46.0 : 50.0;
        final input = _cityInput(height: controlHeight);
        final button = SizedBox(
          key: const ValueKey('search-button'),
          height: controlHeight,
          width: compact ? double.infinity : 116,
          child: FilledButton(
            onPressed: _isLoading ? null : _getWeather,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              disabledBackgroundColor: const Color(0xFF7BA2F3),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Text(
              _isLoading
                  ? context.strings.waiting
                  : context.strings.searchButton,
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        );

        final showSuggestions =
            _showSuggestions && (_isSuggesting || _suggestions.isNotEmpty);
        final actionArea = showSuggestions
            ? TextFieldTapRegion(child: _suggestionsBox())
            : button;

        if (compact) {
          return Column(
            mainAxisSize: keyboardVisible ? MainAxisSize.max : MainAxisSize.min,
            children: [
              input,
              const SizedBox(height: 6),
              Flexible(
                fit: keyboardVisible && showSuggestions
                    ? FlexFit.tight
                    : FlexFit.loose,
                child: actionArea,
              ),
            ],
          );
        }

        // Il campo resta nello stesso ramo anche quando arrivano i
        // suggerimenti: spostarlo da Row a Column interrompe la digitazione.
        return Column(
          children: [
            Row(
              children: [
                Expanded(child: input),
                if (!showSuggestions) ...[const SizedBox(width: 10), button],
              ],
            ),
            if (showSuggestions) ...[const SizedBox(height: 10), actionArea],
          ],
        );
      },
    );
  }

  Widget _cityInput({required double height}) {
    return SizedBox(
      height: height,
      child: TextField(
        controller: _cityController,
        focusNode: _cityFocusNode,
        textInputAction: TextInputAction.search,
        onChanged: _onCityChanged,
        onSubmitted: (_) => _getWeather(),
        onTapOutside: (_) {
          // Il tocco che apre il campo fa rialzare il layout: se chiudessimo
          // subito, il dito finirebbe "fuori" dal campo e la tastiera sparirebbe.
          if (!_isSoftwareKeyboardVisible(context)) return;
          _dismissKeyboard();
        },
        onTap: () {
          if (_suggestions.isNotEmpty || _isSuggesting) {
            setState(() => _showSuggestions = true);
          }
        },
        decoration: InputDecoration(
          prefixIcon: const Icon(
            Icons.location_city_rounded,
            color: Color(0xFF2563EB),
          ),
          hintText: context.strings.isEnglish
              ? 'Rome, Milan, New York'
              : 'Roma, Milano, New York',
          suffixIcon: _cityController.text.isEmpty
              ? null
              : IconButton(
                  key: const ValueKey('clear-city-input'),
                  onPressed: _clearCityInput,
                  icon: const Icon(Icons.close_rounded),
                  tooltip: context.strings.clearText,
                ),
          filled: true,
          fillColor: Colors.white.withValues(alpha: .94),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: Color(0x1F0F172A)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: Color(0x1F0F172A)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.6),
          ),
        ),
      ),
    );
  }

  Widget _suggestionsBox() {
    final keyboardVisible = _isSoftwareKeyboardVisible(context);
    // Solo il pannello mobile assegna un'altezza finita alla tastiera.
    // Tablet e orizzontale scorrono dentro una colonna senza limite verticale.
    final fillKeyboardPanel =
        keyboardVisible && MediaQuery.sizeOf(context).width <= 620;

    return Container(
      key: const ValueKey('suggestions'),
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .90),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x292563EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .10),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: _isSuggesting
          ? Padding(
              padding: const EdgeInsets.all(10),
              child: Text(
                context.strings.searchingLocations,
                style: const TextStyle(
                  color: Color(0xFF667085),
                  fontWeight: FontWeight.w900,
                ),
              ),
            )
          : ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: fillKeyboardPanel ? double.infinity : 210,
              ),
              child: Scrollbar(
                controller: _suggestionsScrollController,
                thumbVisibility: _suggestions.length > 5,
                child: ListView.builder(
                  key: const ValueKey('suggestions-list'),
                  controller: _suggestionsScrollController,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.manual,
                  padding: EdgeInsets.zero,
                  itemCount: _suggestions.length,
                  itemBuilder: (context, index) {
                    final suggestion = _suggestions[index];
                    final labelPrefix = '${suggestion.name}, ';
                    final meta = suggestion.label.startsWith(labelPrefix)
                        ? suggestion.label.substring(labelPrefix.length)
                        : suggestion.country;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Material(
                        color: const Color(0xB3EFF6FF),
                        borderRadius: BorderRadius.circular(13),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(13),
                          onTap: () => _selectSuggestion(suggestion),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    suggestion.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    meta,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF667085),
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
    );
  }

  Widget _weatherPanel({required bool isDesktop, required bool isOverlay}) {
    return _WeatherPanelShell(
      isOverlay: isOverlay,
      preserveBackgroundDetails: isOverlay && _weather != null,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        child: _isLoading
            ? _LoadingWeather(
                key: const ValueKey('loading'),
                onBack: isOverlay ? _showSearchPanel : null,
              )
            : _weather == null
            ? _EmptyWeather(
                key: const ValueKey('empty'),
                onBack: isOverlay ? _showSearchPanel : null,
              )
            : _WeatherCard(
                key: const ValueKey('weather'),
                weather: _weather!,
                liveWeather: _liveWeather,
                isDataStale: _isWeatherDataStale || _isCurrentWeatherDataStale,
                isOffline: _isOffline,
                cachedLoadFailure: _cachedLoadFailure,
                airQualityStatus: _airQualityStatus,
                currentFetchedAt: _currentWeatherFetchedAt,
                now: _now(),
                isRefreshing: _isManualRefreshing,
                isDesktop: isDesktop,
                onBack: isOverlay ? _showSearchPanel : null,
                isFavorite: _isFavorite(_weather!.savedLocation),
                favorites: _favoriteCities,
                openCity: _openSavedLocation,
                onToggleFavorite: () => _toggleFavorite(_weather!),
                isStartupCity:
                    _startupCity?.stableKey ==
                    _weather!.savedLocation.stableKey,
                onToggleStartupCity: () => _toggleStartupCity(_weather!),
                startupCityButtonKey: _startupCityButtonKey,
                todayTomorrowHintKey: _todayTomorrowHintKey,
                v6Targets: _v6Targets,
                onForecastViewChanged: (selected) {
                  _forecastViewSelected = selected;
                  if (selected) _maybeShowV5FeatureHint();
                },
                onRefresh: _refreshWeatherManually,
              ),
      ),
    );
  }

  String _normalize(String value) {
    const accents = {
      '\u00e0': 'a',
      '\u00e1': 'a',
      '\u00e8': 'e',
      '\u00e9': 'e',
      '\u00ec': 'i',
      '\u00ed': 'i',
      '\u00f2': 'o',
      '\u00f3': 'o',
      '\u00f9': 'u',
      '\u00fa': 'u',
    };
    final buffer = StringBuffer();
    for (final codeUnit in value.toLowerCase().trim().codeUnits) {
      final char = String.fromCharCode(codeUnit);
      buffer.write(accents[char] ?? char);
    }
    return buffer.toString();
  }
}

enum _WeatherCardView { current, forecast }

class _WeatherCard extends StatefulWidget {
  const _WeatherCard({
    super.key,
    required this.weather,
    required this.liveWeather,
    required this.isDataStale,
    required this.isOffline,
    required this.cachedLoadFailure,
    required this.airQualityStatus,
    required this.currentFetchedAt,
    required this.now,
    required this.isRefreshing,
    required this.isDesktop,
    required this.isFavorite,
    required this.favorites,
    required this.openCity,
    required this.onToggleFavorite,
    required this.isStartupCity,
    required this.onToggleStartupCity,
    required this.startupCityButtonKey,
    required this.todayTomorrowHintKey,
    required this.v6Targets,
    required this.onForecastViewChanged,
    required this.onRefresh,
    this.onBack,
  });

  final WeatherViewModel weather;
  final ValueListenable<WeatherViewModel?> liveWeather;
  final bool isDataStale;
  final bool isOffline;
  final String? cachedLoadFailure;
  final AirQualityStatus? airQualityStatus;
  final DateTime? currentFetchedAt;
  final DateTime now;
  final bool isRefreshing;
  final bool isDesktop;
  final bool isFavorite;
  final List<SavedLocation> favorites;
  final ValueChanged<SavedLocation> openCity;
  final VoidCallback onToggleFavorite;
  final bool isStartupCity;
  final VoidCallback onToggleStartupCity;
  final GlobalKey startupCityButtonKey;
  final GlobalKey todayTomorrowHintKey;
  final ({GlobalKey day, GlobalKey rain, GlobalKey chart}) v6Targets;
  final ValueChanged<bool> onForecastViewChanged;
  final VoidCallback onRefresh;
  final VoidCallback? onBack;

  @override
  State<_WeatherCard> createState() => _WeatherCardState();
}

class _WeatherCardState extends State<_WeatherCard> {
  final ScrollController _currentScrollController = ScrollController();
  final ScrollController _forecastScrollController = ScrollController();
  _WeatherCardView _selectedView = _WeatherCardView.current;

  bool get _hasForecast =>
      (widget.weather.hourlyForecast.isNotEmpty ||
      widget.weather.dailyForecast.isNotEmpty);

  @override
  void didUpdateWidget(covariant _WeatherCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.weather.locationLabel != widget.weather.locationLabel ||
        !_hasForecast) {
      _selectedView = _WeatherCardView.current;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _resetScroll(_currentScrollController);
        _resetScroll(_forecastScrollController);
      });
    }
  }

  @override
  void dispose() {
    _currentScrollController.dispose();
    _forecastScrollController.dispose();
    super.dispose();
  }

  void _selectView(_WeatherCardView view) {
    if (view == _selectedView) return;
    setState(() {
      _selectedView = view;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _resetScroll(
        view == _WeatherCardView.current
            ? _currentScrollController
            : _forecastScrollController,
      );
    });
    widget.onForecastViewChanged(view == _WeatherCardView.forecast);
  }

  void _resetScroll(ScrollController controller) {
    if (controller.hasClients) controller.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final weather = widget.weather;
    final isMobile = !widget.isDesktop;
    final conditionBadge = Container(
      key: const ValueKey('current-condition-badge'),
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFE0F2FE).withValues(alpha: .92),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: const Color(0xFF0EA5E9).withValues(alpha: .9),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0284C7).withValues(alpha: .1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        weather.description,
        style: const TextStyle(
          fontWeight: FontWeight.w900,
          color: Color(0xFF075985),
          fontSize: 13,
        ),
      ),
    );

    final locationTitle = Text(
      weather.locationLabel,
      key: const ValueKey('weather-location-label'),
      style: TextStyle(
        fontSize: widget.isDesktop ? 39 : 24,
        height: 1.04,
        fontWeight: FontWeight.w900,
        color: const Color(0xFF0F172A),
      ),
    );
    final favoriteButton = IconButton.filledTonal(
      key: const ValueKey('favorite-toggle'),
      tooltip: widget.isFavorite
          ? context.strings.removeFavorite
          : context.strings.addFavorite,
      onPressed: widget.onToggleFavorite,
      icon: Icon(
        widget.isFavorite ? Icons.star_rounded : Icons.star_outline_rounded,
      ),
      color: const Color(0xFF8A6500),
      style: IconButton.styleFrom(backgroundColor: const Color(0xFFFFF3C4)),
    );
    final startupCityButton = SizedBox(
      key: widget.startupCityButtonKey,
      child: IconButton.filledTonal(
        key: const ValueKey('startup-city-toggle'),
        tooltip: widget.isStartupCity
            ? context.strings.removeStartupCity
            : context.strings.setStartupCity,
        onPressed: widget.onToggleStartupCity,
        icon: Icon(
          widget.isStartupCity ? Icons.home_rounded : Icons.home_outlined,
        ),
        color: const Color(0xFF173E78),
        style: IconButton.styleFrom(backgroundColor: const Color(0xFFE0F2FE)),
      ),
    );
    final refreshButton = _RefreshWeatherButton(
      isRefreshing: widget.isRefreshing,
      onPressed: widget.onRefresh,
    );
    // Measure both groups at their natural width. Font metrics vary across
    // Android devices even at the same screen width and text scale.
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OverflowBar(
          alignment: MainAxisAlignment.spaceBetween,
          spacing: 10,
          overflowSpacing: 6,
          overflowAlignment: OverflowBarAlignment.start,
          children: [
            WeatherSectionTitle(context.strings.location),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (widget.onBack != null)
                  _BackToSearchButton(onPressed: widget.onBack!),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [favoriteButton, startupCityButton],
                ),
                if (widget.isDesktop) conditionBadge,
              ],
            ),
          ],
        ),
        SizedBox(height: widget.isDesktop ? 6 : 10),
        locationTitle,
      ],
    );

    final favorites = widget.favorites;
    final cityIndex = favorites.indexWhere(
      (f) => f.stableKey == weather.savedLocation.stableKey,
    );
    final canSwipe =
        favorites.length >= 2 || favorites.length == 1 && cityIndex < 0;
    void changeCity(int direction) {
      if (!canSwipe || widget.isRefreshing) return;
      final next = cityIndex < 0
          ? (direction > 0 ? 0 : favorites.length - 1)
          : (cityIndex + direction) % favorites.length;
      widget.openCity(favorites[next]);
    }

    final currentContent = Column(
      key: const ValueKey('current-weather-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isMobile) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: conditionBadge,
                ),
              ),
              const SizedBox(width: 8),
              refreshButton,
            ],
          ),
          const SizedBox(height: 12),
        ] else ...[
          Align(alignment: Alignment.centerRight, child: refreshButton),
          const SizedBox(height: 12),
        ],
        WeatherSectionTitle(
          context.strings.text(
            'Temperatura e meteo attuali',
            'Current temperature and weather',
          ),
        ),
        const SizedBox(height: 10),
        _TemperatureSummary(
          weather: weather,
          liveWeather: widget.liveWeather,
          isDesktop: widget.isDesktop,
        ),
        if (weather.todayHours.isNotEmpty ||
            weather.hourlyForecast.isNotEmpty) ...[
          const SizedBox(height: 18),
          DayBrief(weather: weather, titleKey: widget.v6Targets.day),
        ],
        if (weather.hourlyForecast.isNotEmpty ||
            weather.precipitationProbability != null ||
            weather.precipitationAmount != null) ...[
          const SizedBox(height: 18),
          PrecipitationCard(weather: weather, titleKey: widget.v6Targets.rain),
        ],
        const SizedBox(height: 18),
        WeatherSectionTitle(context.strings.additionalInfo),
        const SizedBox(height: 10),
        _DetailsList(
          weather: weather,
          liveWeather: widget.liveWeather,
          isMobile: isMobile,
        ),
        const SizedBox(height: 18),
        WeatherSectionTitle(context.strings.astronomyTimeline),
        const SizedBox(height: 10),
        if (widget.isDataStale &&
            weather.updatedAt != null &&
            !_isSameLocalDate(weather.updatedAt!, weather.localNow))
          _StaleWeatherNotice(
            message: context.strings.text(
              'Aggiorna il meteo per vedere gli orari di oggi.',
              'Refresh the weather to see today’s times.',
            ),
          )
        else
          _AstronomyTimelineSection(
            weather: weather,
            liveWeather: widget.liveWeather,
          ),
        if (weather.airQuality != null) ...[
          const SizedBox(height: 18),
          WeatherSectionTitle(context.strings.environmentalData),
          const SizedBox(height: 10),
          _AirQualitySection(summary: weather.airQuality!),
        ] else if (widget.airQualityStatus case final status?) ...[
          const SizedBox(height: 14),
          Semantics(
            liveRegion: true,
            child: Text(switch (status) {
              AirQualityStatus.loading => context.strings.environmentalLoading,
              AirQualityStatus.timedOut => context.strings.environmentalTimeout,
              AirQualityStatus.failed => context.strings.environmentalError,
              _ => context.strings.environmentalUnavailable,
            }, key: const ValueKey('air-quality-status')),
          ),
        ],
        if (widget.isDataStale) ...[
          const SizedBox(height: 12),
          _StaleWeatherNotice(message: context.strings.dataMayBeOutdated),
        ],
        const SizedBox(height: 12),
        const _WeatherAttribution(),
      ],
    );

    final forecastContent = Column(
      key: const ValueKey('forecast-weather-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder<WeatherViewModel?>(
          valueListenable: widget.liveWeather,
          builder: (context, live, _) {
            final current = live ?? weather;
            if (current.yesterdayMeanTemperature == null &&
                current.todayMeanTemperature == null &&
                current.tomorrowMeanTemperature == null) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: KeyedSubtree(
                key: widget.todayTomorrowHintKey,
                child: _ThreeDayMeanCard(
                  key: const ValueKey('three-day-mean-comparison'),
                  yesterdayMean: current.yesterdayMeanTemperature,
                  todayMean: current.todayMeanTemperature,
                  tomorrowMean: current.tomorrowMeanTemperature,
                  temperatureUnit: current.temperatureUnit,
                ),
              ),
            );
          },
        ),
        Builder(
          builder: (context) {
            final current = weather;
            final now = current.localNow;
            // DateTime.utc rappresenta qui solo la data civile: il cambio
            // di giorno non deve dipendere dal fuso del telefono o dall'ora legale.
            final tomorrowDate = DateTime.utc(now.year, now.month, now.day + 1);
            final tomorrow = current.dailyForecast
                .where(
                  (day) =>
                      day.date != null &&
                      _isSameLocalDate(day.date!, tomorrowDate),
                )
                .firstOrNull;
            return _HourlyForecastSection(
              chartTitleKey: widget.v6Targets.chart,
              weather: current,
              trailing: refreshButton,
              onViewTomorrow: tomorrow == null
                  ? null
                  : () => _showDailyForecastDetails(
                      context,
                      item: tomorrow,
                      locationLabel: current.locationLabel,
                    ),
            );
          },
        ),
        if (weather.dailyForecast.isNotEmpty) const SizedBox(height: 18),
        if (weather.dailyForecast.isNotEmpty)
          _DailyForecastSection(
            forecast: weather.dailyForecast,
            locationLabel: weather.locationLabel,
          ),
        if (widget.isDataStale) ...[
          const SizedBox(height: 12),
          _StaleWeatherNotice(message: context.strings.dataMayBeOutdated),
        ],
        const SizedBox(height: 12),
        const _WeatherAttribution(),
      ],
    );

    final selectedContent = _selectedView == _WeatherCardView.current
        ? currentContent
        : forecastContent;
    final selectedController = _selectedView == _WeatherCardView.current
        ? _currentScrollController
        : _forecastScrollController;

    return LayoutBuilder(
      builder: (context, constraints) {
        final pinHeader =
            !widget.isOffline &&
            widget.cachedLoadFailure == null &&
            constraints.hasBoundedHeight &&
            constraints.maxHeight >=
                320 * MediaQuery.textScalerOf(context).scale(1);
        final body = AnimatedSwitcher(
          duration: const Duration(milliseconds: 240),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(.025, 0),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: selectedContent,
        );
        final scrollableBody = pinHeader
            ? Expanded(
                child: SingleChildScrollView(
                  key: ValueKey('weather-details-scroll-${_selectedView.name}'),
                  controller: selectedController,
                  child: body,
                ),
              )
            : body;

        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: pinHeader ? MainAxisSize.max : MainAxisSize.min,
          children: [
            if (canSwipe) ...[
              Row(
                children: [
                  IconButton(
                    tooltip: context.strings.text(
                      'Preferita precedente',
                      'Previous favorite',
                    ),
                    onPressed: () => changeCity(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      context.strings.text(
                            'Scorri tra i preferiti',
                            'Swipe between favorites',
                          ) +
                          (cityIndex < 0
                              ? ''
                              : '  ${cityIndex + 1}/${favorites.length}'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        color: Color(0xff174674),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: context.strings.text(
                      'Preferita successiva',
                      'Next favorite',
                    ),
                    onPressed: () => changeCity(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ],
            header,
            SizedBox(height: widget.isDesktop ? 18 : 12),
            if (widget.isOffline || widget.cachedLoadFailure != null) ...[
              _OfflineWeatherBanner(
                hasForecast: _hasForecast,
                failureMessage: widget.cachedLoadFailure,
                observedAt: weather.updatedAt ?? widget.currentFetchedAt,
                now: widget.now,
                isRefreshing: widget.isRefreshing,
                onRetry: widget.onRefresh,
              ),
              SizedBox(height: widget.isDesktop ? 18 : 14),
            ],
            if (_hasForecast) ...[
              _WeatherViewSelector(
                selectedView: _selectedView,
                onSelected: _selectView,
              ),
              SizedBox(height: widget.isDesktop ? 18 : 14),
            ],
            scrollableBody,
          ],
        );
        // Su schermi bassi o con testo grande, anche l'intestazione scorre:
        // deve restare spazio per leggere e raggiungere i dati sottostanti.
        double travel = 0;
        Widget withSwipe(Widget child) => !canSwipe
            ? child
            : GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: (_) => travel = 0,
                onHorizontalDragUpdate: (event) => travel += event.delta.dx,
                onHorizontalDragEnd: (event) {
                  if (travel.abs() > 60) changeCity(travel < 0 ? 1 : -1);
                },
                child: child,
              );
        if (constraints.hasBoundedHeight && !pinHeader) {
          return withSwipe(
            SingleChildScrollView(
              key: ValueKey('weather-details-scroll-${_selectedView.name}'),
              controller: selectedController,
              child: content,
            ),
          );
        }
        return withSwipe(content);
      },
    );
  }
}

class _ThreeDayMeanCard extends StatelessWidget {
  const _ThreeDayMeanCard({
    super.key,
    required this.yesterdayMean,
    required this.todayMean,
    required this.tomorrowMean,
    required this.temperatureUnit,
  });

  final double? yesterdayMean;
  final double? todayMean;
  final double? tomorrowMean;
  final String temperatureUnit;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final yesterday = _ComparisonDayTile(
      label: strings.yesterday,
      mean: yesterdayMean,
      unit: temperatureUnit,
      detailLabel: strings.dailyMeanTemperature,
    );
    final today = _ComparisonDayTile(
      label: strings.today,
      mean: todayMean,
      unit: temperatureUnit,
      detailLabel: strings.dailyMeanTemperature,
    );
    final tomorrow = _ComparisonDayTile(
      label: strings.tomorrow,
      mean: tomorrowMean,
      unit: temperatureUnit,
      detailLabel: strings.dailyMeanTemperature,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: WeatherSectionTitle(
                strings.yesterdayTodayTomorrowComparison,
              ),
            ),
            IconButton(
              key: const ValueKey('daily-mean-info'),
              tooltip: strings.openDailyMeanTemperatureInfo,
              visualDensity: VisualDensity.compact,
              icon: const Icon(
                Icons.info_outline_rounded,
                color: Color(0xFF1D4ED8),
                size: 20,
              ),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  key: const ValueKey('daily-mean-info-dialog'),
                  title: Text(strings.dailyMeanTemperature),
                  content: SingleChildScrollView(
                    child: Text(strings.dailyMeanTemperatureInfo),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: Text(strings.close),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF7FAFF), Color(0xFFE5F0FF)],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFB7D1F6), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF174A88).withValues(alpha: .1),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (scale > 1.4)
                Column(
                  children: [
                    yesterday,
                    const SizedBox(height: 6),
                    today,
                    const SizedBox(height: 6),
                    tomorrow,
                  ],
                )
              else
                Row(
                  children: [
                    Expanded(child: yesterday),
                    const SizedBox(width: 6),
                    Expanded(child: today),
                    const SizedBox(width: 6),
                    Expanded(child: tomorrow),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ComparisonDayTile extends StatelessWidget {
  const _ComparisonDayTile({
    required this.label,
    required this.mean,
    required this.unit,
    required this.detailLabel,
  });

  final String label;
  final double? mean;
  final String unit;
  final String detailLabel;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD9E5F5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF1D4ED8),
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: .3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            strings.dailyMeanTemperatureValue(mean, unit),
            maxLines: 1,
            style: const TextStyle(
              color: Color(0xFF102D58),
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            detailLabel,
            maxLines: 2,
            style: const TextStyle(color: Color(0xFF536987), fontSize: 9),
          ),
        ],
      ),
    );
  }
}

class _StartupCitySpotlight extends StatelessWidget {
  const _StartupCitySpotlight({
    required this.buttonRect,
    required this.onDismiss,
    required this.onSelect,
  });

  final Rect buttonRect;
  final VoidCallback onDismiss;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final size = MediaQuery.sizeOf(context);
    final width = math.min(360.0, size.width - 32);
    final left = (buttonRect.center.dx - width + 40)
        .clamp(16.0, math.max(16.0, size.width - width - 16))
        .toDouble();
    final top = math.min(buttonRect.bottom + 8, size.height - 150);
    final pointerLeft = (buttonRect.center.dx - left - 12).clamp(
      12.0,
      width - 36,
    );
    final maxCardHeight = math.max(
      120.0,
      size.height - top - MediaQuery.paddingOf(context).bottom - 24,
    );

    return Material(
      type: MaterialType.transparency,
      child: SizedBox.expand(
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _SpotlightBackdropPainter(buttonRect),
                ),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: width,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(left: pointerLeft),
                    child: const CustomPaint(
                      size: Size(24, 12),
                      painter: _StartupCityPointerPainter(),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: maxCardHeight),
                    child: Material(
                      key: const ValueKey('startup-city-hint-dialog'),
                      elevation: 12,
                      color: const Color(0xFFF8FAFF),
                      borderRadius: BorderRadius.circular(22),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              strings.startupCityHintTitle,
                              style: const TextStyle(
                                color: Color(0xFF173E78),
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              strings.startupCityHintBody,
                              style: const TextStyle(
                                color: Color(0xFF173E78),
                                height: 1.3,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              alignment: WrapAlignment.end,
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                TextButton(
                                  key: const ValueKey(
                                    'startup-city-hint-dismiss',
                                  ),
                                  onPressed: onDismiss,
                                  child: Text(strings.close),
                                ),
                                FilledButton.icon(
                                  key: const ValueKey(
                                    'startup-city-hint-select',
                                  ),
                                  onPressed: onSelect,
                                  icon: const Icon(
                                    Icons.home_rounded,
                                    size: 18,
                                  ),
                                  label: Text(strings.startupCityHintSelect),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StartupCityPointerPainter extends CustomPainter {
  const _StartupCityPointerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFF8FAFF));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SpotlightBackdropPainter extends CustomPainter {
  const _SpotlightBackdropPainter(this.targetRect);

  final Rect targetRect;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = RRect.fromRectAndRadius(
      targetRect.inflate(5),
      const Radius.circular(18),
    );
    final scrim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(hole);
    canvas.drawPath(scrim, Paint()..color = const Color(0xB300102A));
    canvas.drawRRect(
      hole,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xFF93C5FD),
    );
  }

  @override
  bool shouldRepaint(covariant _SpotlightBackdropPainter oldDelegate) =>
      oldDelegate.targetRect != targetRect;
}

class _V5FeatureSpotlight extends StatelessWidget {
  const _V5FeatureSpotlight({
    required this.hint,
    required this.targetRect,
    required this.onDismiss,
  });

  final V5FeatureHint hint;
  final Rect targetRect;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final (title, body, icon) = switch (hint) {
      V5FeatureHint.recentCities => (
        strings.recentCitiesHintTitle,
        strings.recentCitiesHintBody,
        Icons.edit_outlined,
      ),
      V5FeatureHint.favoriteCities => (
        strings.favoriteCitiesHintTitle,
        strings.favoriteCitiesHintBody,
        Icons.swap_vert_rounded,
      ),
      V5FeatureHint.dayBrief => (
        strings.text('La tua giornata', 'Your day'),
        strings.text(
          'Confronta il meteo e le temperature di mattina, pomeriggio e sera. Gli orari sono quelli della città.',
          'Compare conditions and temperatures for morning, afternoon and evening in the city’s local time.',
        ),
        Icons.wb_twilight_rounded,
      ),
      V5FeatureHint.precipitation => (
        strings.precipitation,
        strings.text(
          'La percentuale indica la probabilità di precipitazioni. La quantità indica quanta acqua è prevista.',
          'The percentage shows how likely precipitation is. The amount tells you how much is expected.',
        ),
        Icons.water_drop_outlined,
      ),
      V5FeatureHint.chart => (
        strings.text('Andamento orario', 'Hourly trends'),
        strings.text(
          'Scegli cosa visualizzare dal menu e scorri sul grafico per leggere i valori ora per ora.',
          'Choose a measurement from the menu, then slide across the chart to see each hour’s value.',
        ),
        Icons.show_chart_rounded,
      ),
      V5FeatureHint.todayTomorrow => (
        strings.todayTomorrowHintTitle,
        strings.todayTomorrowHintBody,
        Icons.compare_arrows_rounded,
      ),
    };
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final width = math.min(360.0, size.width - 32);
    final left = (targetRect.center.dx - width / 2)
        .clamp(16.0, math.max(16.0, size.width - width - 16))
        .toDouble();
    final belowSpace = size.height - padding.bottom - targetRect.bottom;
    final aboveSpace = targetRect.top - padding.top;
    final below = belowSpace >= 180 || belowSpace >= aboveSpace;
    final maxCardHeight = math.max(
      100.0,
      (below ? belowSpace : aboveSpace) - 42,
    );
    final pointerLeft = (targetRect.center.dx - left - 12)
        .clamp(12.0, width - 36)
        .toDouble();
    final card = ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxCardHeight),
      child: Material(
        key: ValueKey('${hint.version}-hint-${hint.name}'),
        elevation: 12,
        color: const Color(0xFFF8FAFF),
        borderRadius: BorderRadius.circular(22),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(icon, color: const Color(0xFF1D4ED8), size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: Color(0xFF173E78),
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                body,
                style: const TextStyle(color: Color(0xFF173E78), height: 1.3),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  key: ValueKey('${hint.version}-hint-dismiss-${hint.name}'),
                  onPressed: onDismiss,
                  child: Text(strings.close),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final pointer = Padding(
      padding: EdgeInsets.only(left: pointerLeft),
      child: Transform.rotate(
        angle: below ? 0 : math.pi,
        child: const CustomPaint(
          size: Size(24, 12),
          painter: _StartupCityPointerPainter(),
        ),
      ),
    );
    return Material(
      type: MaterialType.transparency,
      child: SizedBox.expand(
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _SpotlightBackdropPainter(targetRect),
                ),
              ),
            ),
            Positioned(
              left: left,
              top: below ? targetRect.bottom + 8 : null,
              bottom: below ? null : size.height - targetRect.top + 8,
              width: width,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: below ? [pointer, card] : [card, pointer],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeatherViewSelector extends StatelessWidget {
  const _WeatherViewSelector({
    required this.selectedView,
    required this.onSelected,
  });

  final _WeatherCardView selectedView;
  final ValueChanged<_WeatherCardView> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<_WeatherCardView>(
        key: const ValueKey('weather-view-selector'),
        segments: [
          ButtonSegment(
            value: _WeatherCardView.current,
            label: Text(context.strings.now),
          ),
          ButtonSegment(
            value: _WeatherCardView.forecast,
            label: Text(context.strings.forecasts),
          ),
        ],
        selected: {selectedView},
        onSelectionChanged: (selection) => onSelected(selection.first),
        showSelectedIcon: false,
        expandedInsets: EdgeInsets.zero,
        style: _appSegmentedButtonStyle(),
      ),
    );
  }
}

ButtonStyle _appSegmentedButtonStyle() {
  return ButtonStyle(
    visualDensity: VisualDensity.compact,
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? Colors.white
          : const Color(0xFF1E3A8A),
    ),
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? const Color(0xFF1E3A8A)
          : Colors.white.withValues(alpha: .5),
    ),
    side: WidgetStateProperty.all(
      BorderSide(color: Colors.white.withValues(alpha: .72)),
    ),
    textStyle: WidgetStateProperty.all(
      const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
    ),
  );
}

class _RefreshWeatherButton extends StatelessWidget {
  const _RefreshWeatherButton({
    required this.isRefreshing,
    required this.onPressed,
  });

  final bool isRefreshing;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.textScalerOf(context).scale(1) > 1.45;
    final icon = isRefreshing
        ? const SizedBox.square(
            dimension: 15,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.refresh_rounded, size: 18);
    return Semantics(
      button: true,
      label: context.strings.refreshWeather,
      child: Tooltip(
        message: context.strings.refreshWeather,
        child: OutlinedButton(
          key: const ValueKey('refresh-weather-button'),
          onPressed: isRefreshing ? null : onPressed,
          style: OutlinedButton.styleFrom(
            minimumSize: Size(compact ? 40 : 0, 36),
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 11 : 13,
              vertical: 6,
            ),
            foregroundColor: const Color(0xFF075985),
            backgroundColor: Colors.white.withValues(alpha: .72),
            side: const BorderSide(color: Color(0xFF0284C7), width: 1.4),
            shape: const StadiumBorder(),
            elevation: 2,
            shadowColor: const Color(0xFF0369A1).withValues(alpha: .22),
            overlayColor: const Color(0xFFBAE6FD),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              if (!compact) ...[
                const SizedBox(width: 5),
                Text(
                  context.strings.refreshWeather,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StaleWeatherNotice extends StatelessWidget {
  const _StaleWeatherNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('stale-weather-notice'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7D6),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE8C65A)),
        ),
        child: Row(
          children: [
            const Icon(Icons.info_outline_rounded, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OfflineWeatherBanner extends StatelessWidget {
  const _OfflineWeatherBanner({
    required this.hasForecast,
    this.failureMessage,
    required this.observedAt,
    required this.now,
    required this.isRefreshing,
    required this.onRetry,
  });

  final DateTime? observedAt;
  final bool hasForecast;
  final String? failureMessage;
  final DateTime now;
  final bool isRefreshing;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final veryOld =
        observedAt != null && now.difference(observedAt!).inHours >= 24;
    final accent = veryOld ? const Color(0xFF9A3412) : const Color(0xFFB45309);
    final background = veryOld
        ? const Color(0xFFFFE4E6)
        : const Color(0xFFFFF7D6);
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('offline-weather-banner'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withValues(alpha: .55), width: 1.4),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.wifi_off_rounded, color: accent, size: 27),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    failureMessage ?? strings.noConnectionNow,
                    style: TextStyle(
                      color: accent,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    strings.showingSavedData,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hasForecast
                        ? strings.text(
                            'Previsioni salvate · potrebbero essere cambiate',
                            'Saved forecasts · conditions may have changed',
                          )
                        : failureMessage == null
                        ? strings.forecastsUnavailableOffline
                        : strings.forecastsUnavailable,
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _OfflineTimestamp(
                    label: strings.observedWeatherAt,
                    value: observedAt,
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    key: const ValueKey('offline-retry-button'),
                    onPressed: isRefreshing ? null : onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(strings.retry),
                    style: OutlinedButton.styleFrom(foregroundColor: accent),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OfflineTimestamp extends StatelessWidget {
  const _OfflineTimestamp({required this.label, required this.value});

  final String label;
  final DateTime? value;

  @override
  Widget build(BuildContext context) => Text(
    '$label: ${_formatFullTimestamp(context, value)}',
    style: const TextStyle(
      fontSize: 12.5,
      height: 1.25,
      fontWeight: FontWeight.w800,
    ),
  );
}

String _formatFullTimestamp(BuildContext context, DateTime? value) {
  if (value == null) return context.strings.notAvailable;
  const monthsIt = [
    'gennaio',
    'febbraio',
    'marzo',
    'aprile',
    'maggio',
    'giugno',
    'luglio',
    'agosto',
    'settembre',
    'ottobre',
    'novembre',
    'dicembre',
  ];
  const monthsEn = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final months = context.strings.isEnglish ? monthsEn : monthsIt;
  final hour = value.hour.toString().padLeft(2, '0');
  final minute = value.minute.toString().padLeft(2, '0');
  return '${value.day} ${months[value.month - 1]} ${value.year}, $hour:$minute';
}

class _WeatherAttribution extends StatelessWidget {
  const _WeatherAttribution();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      runSpacing: 2,
      children: [
        Text(
          context.strings.modelData,
          style: const TextStyle(
            color: Color(0xFF475467),
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        const _ExternalLink(
          label: 'Open-Meteo',
          url: 'https://open-meteo.com/',
          compact: true,
        ),
        const _ExternalLink(
          label: 'CAMS',
          url: 'https://atmosphere.copernicus.eu/',
          compact: true,
        ),
      ],
    );
  }
}

class _AirQualitySection extends StatelessWidget {
  const _AirQualitySection({required this.summary});

  final AirQualitySummary summary;

  @override
  Widget build(BuildContext context) {
    final hasAirQualityData =
        summary.europeanAqi != null ||
        summary.usAqi != null ||
        summary.pm25 != null ||
        summary.pm10 != null ||
        summary.uvIndex != null;
    final detectedPollen = _pollenValues(
      context,
      summary,
    ).where((entry) => entry.value > 0).length;
    final airQualitySummary = summary.europeanAqi == null
        ? hasAirQualityData
              ? context.strings.dataAvailable
              : context.strings.notAvailable
        : _europeanAqiStatus(context, summary.europeanAqi!).label;
    final pollenSummary = !summary.hasPollenData
        ? context.strings.notAvailable
        : detectedPollen == 0
        ? context.strings.noPollenDetected
        : context.strings.pollenTypesDetected(detectedPollen);

    return Container(
      key: const ValueKey('air-quality-section'),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .78),
            const Color(0xFFE8F7F5).withValues(alpha: .55),
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Colors.white.withValues(alpha: .76),
          width: 1.1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F0F172A),
            blurRadius: 17,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.strings.environmentalDataIntro,
            style: const TextStyle(
              fontSize: 12,
              height: 1.35,
              fontWeight: FontWeight.w700,
              color: Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final buttons = [
                _EnvironmentalDataButton(
                  buttonKey: const ValueKey('air-quality-details-button'),
                  icon: Icons.air_rounded,
                  title: context.strings.airQuality,
                  summary: airQualitySummary,
                  tooltip: context.strings.openAirQualityDetails,
                  onPressed: () => _showAirQualityDetails(context, summary),
                ),
                _EnvironmentalDataButton(
                  buttonKey: const ValueKey('pollen-details-button'),
                  icon: Icons.grass_rounded,
                  title: context.strings.pollen,
                  summary: pollenSummary,
                  tooltip: context.strings.openPollenDetails,
                  onPressed: () => _showPollenDetails(context, summary),
                ),
              ];
              if (constraints.maxWidth < 520) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    buttons.first,
                    const SizedBox(height: 9),
                    buttons.last,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: buttons.first),
                  const SizedBox(width: 10),
                  Expanded(child: buttons.last),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _EnvironmentalDataButton extends StatelessWidget {
  const _EnvironmentalDataButton({
    required this.buttonKey,
    required this.icon,
    required this.title,
    required this.summary,
    required this.tooltip,
    required this.onPressed,
  });

  final Key buttonKey;
  final IconData icon;
  final String title;
  final String summary;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: OutlinedButton(
      key: buttonKey,
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        alignment: Alignment.centerLeft,
        minimumSize: const Size(0, 82),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        foregroundColor: const Color(0xFF075985),
        backgroundColor: const Color(0xFFEFF6FF).withValues(alpha: .9),
        side: const BorderSide(color: Color(0xFF93C5FD), width: 1.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 25),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  summary,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF475569),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right_rounded, size: 22),
        ],
      ),
    ),
  );
}

Future<void> _showAirQualityDetails(
  BuildContext context,
  AirQualitySummary summary,
) {
  final metrics = <Widget>[
    if (summary.europeanAqi != null)
      _EnvironmentalMetricCard(
        label: context.strings.europeanAqi,
        value: '${summary.europeanAqi}',
        status: _europeanAqiStatus(context, summary.europeanAqi!),
        explanation: context.strings.europeanAqiInfo,
      ),
    if (summary.usAqi != null)
      _EnvironmentalMetricCard(
        label: 'US AQI',
        value: '${summary.usAqi}',
        status: _usAqiStatus(context, summary.usAqi!),
        explanation: context.strings.usAqiInfo,
      ),
    if (summary.pm25 != null)
      _EnvironmentalMetricCard(
        label: 'PM2.5',
        value: '${_decimal(summary.pm25)} µg/m³',
        status: _pm25Status(context, summary.pm25!),
        explanation: context.strings.pm25Info,
      ),
    if (summary.pm10 != null)
      _EnvironmentalMetricCard(
        label: 'PM10',
        value: '${_decimal(summary.pm10)} µg/m³',
        status: _pm10Status(context, summary.pm10!),
        explanation: context.strings.pm10Info,
      ),
    if (summary.uvIndex != null)
      _EnvironmentalMetricCard(
        label: context.strings.uvIndex,
        value: _decimal(summary.uvIndex),
        status: _uvStatus(context, summary.uvIndex!),
        explanation: context.strings.uvIndexInfo,
      ),
  ];
  return showDialog<void>(
    context: context,
    useRootNavigator: true,
    builder: (context) => _EnvironmentalDetailsDialog(
      dialogKey: const ValueKey('air-quality-details-dialog'),
      closeButtonKey: const ValueKey('air-quality-details-close'),
      icon: Icons.air_rounded,
      title: context.strings.airQuality,
      intro: context.strings.airQualityIntro,
      updatedAtLabel: summary.updatedAtLabel,
      emptyMessage: context.strings.notAvailable,
      metrics: metrics,
      footer: context.strings.environmentalModelNotice,
    ),
  );
}

Future<void> _showPollenDetails(
  BuildContext context,
  AirQualitySummary summary,
) {
  final pollen = _pollenValues(context, summary);
  final metrics = [
    for (final entry in pollen)
      _EnvironmentalMetricCard(
        label: entry.key,
        value:
            '${_decimal(entry.value)} ${context.strings.text('grani/m³', 'grains/m³')}',
        explanation: context.strings.text(
          'Concentrazione stimata per questo tipo di polline.',
          'Estimated concentration for this pollen type.',
        ),
      ),
  ];
  return showDialog<void>(
    context: context,
    useRootNavigator: true,
    builder: (context) => _EnvironmentalDetailsDialog(
      dialogKey: const ValueKey('pollen-details-dialog'),
      closeButtonKey: const ValueKey('pollen-details-close'),
      icon: Icons.grass_rounded,
      title: context.strings.pollen,
      intro: context.strings.pollenIntro,
      updatedAtLabel: summary.updatedAtLabel,
      emptyMessage: context.strings.pollenUnavailable,
      metrics: metrics,
      footer:
          '${context.strings.pollenAvailabilityInfo}\n\n'
          '${context.strings.environmentalModelNotice}',
    ),
  );
}

List<MapEntry<String, double>> _pollenValues(
  BuildContext context,
  AirQualitySummary summary,
) =>
    <String, double?>{
          context.strings.text('Ontano', 'Alder'): summary.alderPollen,
          context.strings.text('Betulla', 'Birch'): summary.birchPollen,
          context.strings.text('Graminacee', 'Grass'): summary.grassPollen,
          context.strings.text('Artemisia', 'Mugwort'): summary.mugwortPollen,
          context.strings.text('Olivo', 'Olive'): summary.olivePollen,
          context.strings.text('Ambrosia', 'Ragweed'): summary.ragweedPollen,
        }.entries
        .where((entry) => entry.value != null)
        .map((entry) => MapEntry(entry.key, entry.value!))
        .toList(growable: false);

class _EnvironmentalDetailsDialog extends StatelessWidget {
  const _EnvironmentalDetailsDialog({
    required this.dialogKey,
    required this.closeButtonKey,
    required this.icon,
    required this.title,
    required this.intro,
    required this.updatedAtLabel,
    required this.emptyMessage,
    required this.metrics,
    required this.footer,
  });

  final Key dialogKey;
  final Key closeButtonKey;
  final IconData icon;
  final String title;
  final String intro;
  final String updatedAtLabel;
  final String emptyMessage;
  final List<Widget> metrics;
  final String footer;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      key: dialogKey,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 760),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(icon, color: const Color(0xFF0369A1), size: 26),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  IconButton(
                    key: closeButtonKey,
                    tooltip: context.strings.close,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const Divider(height: 18),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        intro,
                        style: const TextStyle(
                          height: 1.4,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF334155),
                        ),
                      ),
                      if (updatedAtLabel.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Text(
                          context.strings.environmentalUpdatedAt(
                            updatedAtLabel,
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      if (metrics.isEmpty)
                        _EnvironmentalNotice(
                          icon: Icons.info_outline_rounded,
                          message: emptyMessage,
                        )
                      else
                        for (
                          var index = 0;
                          index < metrics.length;
                          index++
                        ) ...[
                          metrics[index],
                          if (index < metrics.length - 1)
                            const SizedBox(height: 10),
                        ],
                      const SizedBox(height: 14),
                      _EnvironmentalNotice(
                        icon: Icons.science_outlined,
                        message: footer,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EnvironmentalMetricCard extends StatelessWidget {
  const _EnvironmentalMetricCard({
    required this.label,
    required this.value,
    required this.explanation,
    this.status,
  });

  final String label;
  final String value;
  final String explanation;
  final _EnvironmentalStatus? status;

  @override
  Widget build(BuildContext context) {
    final accent = status?.color ?? const Color(0xFF2563EB);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, accent.withValues(alpha: .075)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: .24)),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: .10),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
          const BoxShadow(
            color: Color(0xB3FFFFFF),
            blurRadius: 1,
            offset: Offset(0, -1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF334155),
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF0F172A),
                ),
              ),
              if (status != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: status!.color.withValues(alpha: .11),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: status!.color.withValues(alpha: .42),
                    ),
                  ),
                  child: Text(
                    status!.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: status!.color,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            explanation,
            style: const TextStyle(
              height: 1.35,
              fontSize: 12,
              color: Color(0xFF475569),
            ),
          ),
        ],
      ),
    );
  }
}

class _EnvironmentalNotice extends StatelessWidget {
  const _EnvironmentalNotice({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF0F8FF), Color(0xFFE0F2FE)],
      ),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFBAE6FD)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x140369A1),
          blurRadius: 12,
          offset: Offset(0, 5),
        ),
      ],
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: const Color(0xFF0369A1)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(
              height: 1.35,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFF334155),
            ),
          ),
        ),
      ],
    ),
  );
}

class _EnvironmentalStatus {
  const _EnvironmentalStatus(this.label, this.color);

  final String label;
  final Color color;
}

_EnvironmentalStatus _europeanAqiStatus(BuildContext context, num value) {
  if (value <= 20) return _statusGood(context);
  if (value <= 40) {
    return _EnvironmentalStatus(
      context.strings.text('Discreta', 'Fair'),
      const Color(0xFF4D7C0F),
    );
  }
  if (value <= 60) return _statusModerate(context);
  if (value <= 80) {
    return _EnvironmentalStatus(
      context.strings.text('Scarsa', 'Poor'),
      const Color(0xFFC2410C),
    );
  }
  if (value <= 100) {
    return _EnvironmentalStatus(
      context.strings.text('Molto scarsa', 'Very poor'),
      const Color(0xFFB91C1C),
    );
  }
  return _EnvironmentalStatus(
    context.strings.text('Estremamente scarsa', 'Extremely poor'),
    const Color(0xFF7E22CE),
  );
}

_EnvironmentalStatus _usAqiStatus(BuildContext context, int value) {
  if (value <= 50) return _statusGood(context);
  if (value <= 100) return _statusModerate(context);
  if (value <= 150) {
    return _EnvironmentalStatus(
      context.strings.text(
        'Non salutare per persone sensibili',
        'Unhealthy for sensitive groups',
      ),
      const Color(0xFFC2410C),
    );
  }
  if (value <= 200) {
    return _EnvironmentalStatus(
      context.strings.text('Non salutare', 'Unhealthy'),
      const Color(0xFFB91C1C),
    );
  }
  if (value <= 300) {
    return _EnvironmentalStatus(
      context.strings.text('Molto non salutare', 'Very unhealthy'),
      const Color(0xFF7E22CE),
    );
  }
  return _EnvironmentalStatus(
    context.strings.text('Pericolosa', 'Hazardous'),
    const Color(0xFF7F1D1D),
  );
}

_EnvironmentalStatus _pm25Status(BuildContext context, double value) {
  if (value <= 5) return _statusGood(context);
  if (value <= 15) return _statusFair(context);
  if (value <= 50) return _statusModerate(context);
  if (value <= 90) return _statusPoor(context);
  if (value <= 140) return _statusVeryPoor(context);
  return _statusExtremelyPoor(context);
}

_EnvironmentalStatus _pm10Status(BuildContext context, double value) {
  if (value <= 15) return _statusGood(context);
  if (value <= 45) return _statusFair(context);
  if (value <= 120) return _statusModerate(context);
  if (value <= 195) return _statusPoor(context);
  if (value <= 270) return _statusVeryPoor(context);
  return _statusExtremelyPoor(context);
}

_EnvironmentalStatus _uvStatus(BuildContext context, double value) {
  if (value < 3) {
    return _EnvironmentalStatus(
      context.strings.text('Basso', 'Low'),
      const Color(0xFF047857),
    );
  }
  if (value < 6) return _statusModerate(context);
  if (value < 8) {
    return _EnvironmentalStatus(
      context.strings.text('Alto', 'High'),
      const Color(0xFFC2410C),
    );
  }
  if (value < 11) {
    return _EnvironmentalStatus(
      context.strings.text('Molto alto', 'Very high'),
      const Color(0xFFB91C1C),
    );
  }
  return _EnvironmentalStatus(
    context.strings.text('Estremo', 'Extreme'),
    const Color(0xFF7E22CE),
  );
}

_EnvironmentalStatus _statusGood(BuildContext context) => _EnvironmentalStatus(
  context.strings.text('Buona', 'Good'),
  const Color(0xFF047857),
);

_EnvironmentalStatus _statusFair(BuildContext context) => _EnvironmentalStatus(
  context.strings.text('Discreta', 'Fair'),
  const Color(0xFF4D7C0F),
);

_EnvironmentalStatus _statusModerate(BuildContext context) =>
    _EnvironmentalStatus(
      context.strings.text('Moderata', 'Moderate'),
      const Color(0xFFA16207),
    );

_EnvironmentalStatus _statusPoor(BuildContext context) => _EnvironmentalStatus(
  context.strings.text('Scarsa', 'Poor'),
  const Color(0xFFC2410C),
);

_EnvironmentalStatus _statusVeryPoor(BuildContext context) =>
    _EnvironmentalStatus(
      context.strings.text('Molto scarsa', 'Very poor'),
      const Color(0xFFB91C1C),
    );

_EnvironmentalStatus _statusExtremelyPoor(BuildContext context) =>
    _EnvironmentalStatus(
      context.strings.text('Estremamente scarsa', 'Extremely poor'),
      const Color(0xFF7E22CE),
    );

class _TemperatureSummary extends StatelessWidget {
  const _TemperatureSummary({
    required this.weather,
    required this.liveWeather,
    required this.isDesktop,
  });

  final WeatherViewModel weather;
  final ValueListenable<WeatherViewModel?> liveWeather;
  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    final content = Row(
      children: [
        Expanded(
          child: RichText(
            text: TextSpan(
              text: '${weather.temperature}',
              style: TextStyle(
                fontSize: isDesktop ? 122 : 58,
                height: .86,
                fontWeight: FontWeight.w900,
                color: const Color(0xFF0F172A),
              ),
              children: [
                TextSpan(
                  text: weather.temperatureUnit,
                  style: TextStyle(
                    fontSize: isDesktop ? 32 : 22,
                    color: const Color(0xFF475467),
                  ),
                ),
              ],
            ),
          ),
        ),
        ValueListenableBuilder<WeatherViewModel?>(
          valueListenable: liveWeather,
          builder: (context, live, _) {
            final displayed = live ?? weather;
            return Container(
              width: isDesktop ? 132 : 96,
              height: isDesktop ? 132 : 96,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(isDesktop ? 34 : 24),
                border: Border.all(
                  color: Colors.white.withValues(alpha: .82),
                  width: 1.2,
                ),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: .78),
                    const Color(0xFFDCEEFF).withValues(alpha: .48),
                  ],
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x242563EB),
                    blurRadius: 18,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: Semantics(
                label: displayed.description,
                image: true,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(isDesktop ? 34 : 24),
                  child: Image.asset(
                    displayed.iconUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => const Icon(
                      Icons.cloud,
                      size: 62,
                      color: Color(0xFF2563EB),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );

    if (isDesktop) return content;

    return Container(
      constraints: const BoxConstraints(minHeight: 112),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .76),
            const Color(0xFFDDEEFF).withValues(alpha: .48),
          ],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: Colors.white.withValues(alpha: .76),
          width: 1.15,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x240F172A),
            blurRadius: 20,
            offset: Offset(0, 9),
          ),
        ],
      ),
      child: content,
    );
  }
}

class _HourlyForecastSection extends StatefulWidget {
  final GlobalKey chartTitleKey;
  const _HourlyForecastSection({
    required this.chartTitleKey,
    required this.weather,
    required this.trailing,
    required this.onViewTomorrow,
  });

  final WeatherViewModel weather;
  final Widget trailing;
  final VoidCallback? onViewTomorrow;
  @override
  State<_HourlyForecastSection> createState() => _HourlyForecastSectionState();
}

class _HourlyForecastSectionState extends State<_HourlyForecastSection> {
  int _selectedHorizon = 24;
  @override
  Widget build(BuildContext context) {
    final weather = widget.weather;
    final trailing = widget.trailing;
    final onViewTomorrow = widget.onViewTomorrow;
    final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final horizon = weather.hourlyForecast.length <= 24
        ? 24
        : weather.hourlyForecast.length <= 48 && _selectedHorizon == 72
        ? 48
        : _selectedHorizon;
    final forecast = forecastWindow(weather.hourlyForecast, horizon);
    final isEndOfDay = weather.localNow.hour >= 23;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  WeatherSectionTitle(
                    context.strings.text(
                      'Prossime $horizon ore',
                      'Next $horizon hours',
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    context.strings.text(
                      forecast.length < horizon && forecast.isNotEmpty
                          ? 'Ora locale della città · Previsione parziale'
                          : 'Ora locale della città',
                      forecast.length < horizon && forecast.isNotEmpty
                          ? 'City local time · Partial forecast'
                          : 'City local time',
                    ),
                    style: const TextStyle(
                      fontSize: 11,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing,
          ],
        ),
        const SizedBox(height: 9),
        if (weather.hourlyForecast.length > 24)
          Wrap(
            spacing: 8,
            children: [
              for (final n in [24, 48, 72])
                if (weather.hourlyForecast.length > n - 24)
                  ChoiceChip(
                    label: Text('$n h'),
                    selected: horizon == n,
                    onSelected: (_) => setState(() => _selectedHorizon = n),
                  ),
            ],
          ),
        if (forecast.isEmpty)
          _HourlyForecastEmptyState(
            message: isEndOfDay
                ? onViewTomorrow == null
                      ? '${context.strings.todayForecastEnded} ${context.strings.tomorrowForecastUnavailable}'
                      : context.strings.todayForecastEnded
                : context.strings.hourlyForecastUnavailable,
            onViewTomorrow: onViewTomorrow,
          )
        else
          SizedBox(
            key: const ValueKey('hourly-forecast'),
            height: 162 + ((textScale - 1) * 100),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: forecast.length,
              separatorBuilder: (_, i) =>
                  forecast[i].localDateTime.day ==
                      forecast[i + 1].localDateTime.day
                  ? const SizedBox(width: 8)
                  : Center(
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Text(
                            MaterialLocalizations.of(
                              context,
                            ).formatShortDate(forecast[i + 1].localDateTime),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ),
              itemBuilder: (context, index) {
                final hour = forecast[index];
                return _HourlyForecastCard(
                  key: ValueKey(
                    'hourly-card-${(hour.instant ?? hour.localDateTime).toIso8601String()}',
                  ),
                  item: hour,
                  isNext: index == 0,
                  sunrise: weather.sunRise,
                  sunset: weather.sunSet,
                  textScale: textScale,
                );
              },
            ),
          ),
        if (forecast.isNotEmpty) ...[
          const SizedBox(height: 18),
          WeatherSectionTitle(
            context.strings.text('Andamento orario', 'Hourly trends'),
            key: widget.chartTitleKey,
          ),
          const SizedBox(height: 10),
          ForecastChart(key: ValueKey(horizon), hours: forecast),
        ],
      ],
    );
  }
}

class _HourlyForecastCard extends StatelessWidget {
  const _HourlyForecastCard({
    super.key,
    required this.item,
    required this.isNext,
    required this.sunrise,
    required this.sunset,
    required this.textScale,
  });

  final HourlyForecast item;
  final bool isNext;
  final String? sunrise;
  final String? sunset;
  final double textScale;

  @override
  Widget build(BuildContext context) {
    final colors = _hourlyCardColors(item, sunrise: sunrise, sunset: sunset);
    final time = Text(
      item.timeLabel,
      maxLines: 1,
      softWrap: false,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w900,
        color: Color(0xFF334155),
      ),
    );
    final nextBadge = isNext
        ? Container(
            key: const ValueKey('next-hour-badge'),
            constraints: const BoxConstraints(maxWidth: 52),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFF0284C7).withValues(alpha: .10),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              context.strings.nextHour.toUpperCase(),
              textScaler: TextScaler.noScaling,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
              style: const TextStyle(
                fontSize: 7.5,
                fontWeight: FontWeight.w900,
                color: Color(0xFF0369A1),
              ),
            ),
          )
        : null;
    return Container(
      width: 136 + ((textScale - 1) * 32),
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isNext
              ? const Color(0xFF38BDF8).withValues(alpha: .88)
              : Colors.white.withValues(alpha: .70),
          width: isNext ? 1.6 : 1.15,
        ),
        boxShadow: [
          BoxShadow(
            color: (isNext ? const Color(0xFF0284C7) : const Color(0xFF0F172A))
                .withValues(alpha: isNext ? .18 : .10),
            blurRadius: isNext ? 18 : 13,
            offset: const Offset(0, 7),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: .44),
            blurRadius: 1,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (item.timeLabel.contains(' UTC')) ...[
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: time,
            ),
            if (nextBadge != null)
              Align(alignment: Alignment.centerRight, child: nextBadge),
          ] else
            Row(
              children: [
                Expanded(child: time),
                ?nextBadge,
              ],
            ),
          const SizedBox(height: 4),
          Row(
            children: [
              Semantics(
                label: item.description,
                image: true,
                child: Image.asset(
                  item.iconUrl,
                  width: 34,
                  height: 34,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.cloud_outlined,
                    size: 32,
                    color: Color(0xFF2563EB),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  '${item.temperature}°',
                  style: const TextStyle(
                    fontSize: 21,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            item.description,
            style: const TextStyle(
              fontSize: 9.5,
              height: 1.1,
              fontWeight: FontWeight.w800,
              color: Color(0xFF334155),
            ),
          ),
          const Spacer(),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFF0284C7).withValues(alpha: .08),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.water_drop_rounded,
                    size: 12,
                    color: Color(0xFF0284C7),
                  ),
                  const SizedBox(width: 2),
                  Text(
                    '${item.precipitationProbability}%',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0369A1),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HourlyForecastEmptyState extends StatelessWidget {
  const _HourlyForecastEmptyState({
    required this.message,
    required this.onViewTomorrow,
  });

  final String message;
  final VoidCallback? onViewTomorrow;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('hourly-forecast-empty'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .32),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: .42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.schedule_rounded,
                size: 19,
                color: Color(0xFF64748B),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF475569),
                  ),
                ),
              ),
            ],
          ),
          if (onViewTomorrow != null) ...[
            const SizedBox(height: 9),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                key: const ValueKey('view-tomorrow'),
                onPressed: onViewTomorrow,
                icon: const Icon(Icons.calendar_today_rounded, size: 16),
                label: Text(context.strings.viewTomorrow),
                style: FilledButton.styleFrom(
                  foregroundColor: const Color(0xFF0F4AA5),
                  backgroundColor: const Color(0xFFDCEBFF),
                  side: const BorderSide(color: Color(0xFF60A5FA)),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

bool _isSameLocalDate(DateTime first, DateTime second) =>
    first.year == second.year &&
    first.month == second.month &&
    first.day == second.day;

List<Color> _hourlyCardColors(
  HourlyForecast item, {
  required String? sunrise,
  required String? sunset,
}) {
  final sunriseTime = _parseLocalEvent(sunrise);
  final minutesFromSunrise = sunriseTime == null
      ? null
      : item.localDateTime.difference(sunriseTime).inMinutes;
  final nearSunrise =
      minutesFromSunrise != null &&
      minutesFromSunrise >= -30 &&
      minutesFromSunrise <= 60;
  if (nearSunrise) {
    return [
      Colors.white.withValues(alpha: .43),
      const Color(0xFFFFF0C7).withValues(alpha: .24),
    ];
  }
  final sunsetTime = _parseLocalEvent(sunset);
  final minutesFromSunset = sunsetTime == null
      ? null
      : item.localDateTime.difference(sunsetTime).inMinutes;
  final nearSunset =
      minutesFromSunset != null &&
      minutesFromSunset >= -75 &&
      minutesFromSunset <= 30;
  if (nearSunset) {
    return [
      Colors.white.withValues(alpha: .43),
      const Color(0xFFFFE7D0).withValues(alpha: .27),
    ];
  }
  final isDaylight = item.iconUrl.contains('/day/');
  if (!isDaylight) {
    return [
      Colors.white.withValues(alpha: .38),
      const Color(0xFFDDE4FF).withValues(alpha: .25),
    ];
  }
  return [
    Colors.white.withValues(alpha: .43),
    const Color(0xFFDDF3FC).withValues(alpha: .24),
  ];
}

DateTime? _parseLocalEvent(String? value) {
  if (value == null) return null;
  final localValue = value.replaceFirst(RegExp(r'([+-]\d{2}:\d{2}|Z)$'), '');
  return DateTime.tryParse('${localValue}Z');
}

class _DailyForecastSection extends StatelessWidget {
  const _DailyForecastSection({
    required this.forecast,
    required this.locationLabel,
  });

  final List<DailyForecast> forecast;
  final String locationLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('daily-forecast'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WeatherSectionTitle(context.strings.next7Days),
        const SizedBox(height: 10),
        for (var index = 0; index < forecast.length; index++) ...[
          _DailyForecastRow(
            item: forecast[index],
            visualIndex: index,
            onTap: () => _showDailyForecastDetails(
              context,
              item: forecast[index],
              locationLabel: locationLabel,
            ),
          ),
          if (index < forecast.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _AdaptiveForecastHeading extends StatelessWidget {
  const _AdaptiveForecastHeading({
    required this.title,
    required this.icon,
    required this.values,
  });

  final Widget title;
  final Widget icon;
  final Widget values;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final textScale = MediaQuery.textScalerOf(context).scale(1);
      if (constraints.maxWidth < 250 * textScale) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            title,
            const SizedBox(height: 8),
            Row(
              children: [
                icon,
                const SizedBox(width: 8),
                Expanded(child: values),
              ],
            ),
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: title),
          icon,
          const SizedBox(width: 6),
          values,
        ],
      );
    },
  );
}

class _DailyForecastRow extends StatefulWidget {
  const _DailyForecastRow({
    required this.item,
    required this.visualIndex,
    required this.onTap,
  });

  final DailyForecast item;
  final int visualIndex;
  final VoidCallback onTap;

  @override
  State<_DailyForecastRow> createState() => _DailyForecastRowState();
}

class _DailyForecastRowState extends State<_DailyForecastRow> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final periods = [
      if (item.morningForecast != null) item.morningForecast!,
      if (item.eveningForecast != null) item.eveningForecast!,
    ];
    final isAlternate = widget.visualIndex.isOdd;
    final accentColor = isAlternate
        ? const Color(0xFF0891B2)
        : const Color(0xFF2563EB);
    final borderRadius = BorderRadius.circular(23);
    return Semantics(
      button: true,
      label: context.strings.openWeatherDetails(item.dayLabel, item.dateLabel),
      child: Material(
        color: Colors.transparent,
        borderRadius: borderRadius,
        child: InkWell(
          onTapDown: (_) => setState(() => _isPressed = true),
          onTapCancel: () => setState(() => _isPressed = false),
          onTap: () {
            setState(() => _isPressed = false);
            HapticFeedback.selectionClick();
            widget.onTap();
          },
          borderRadius: borderRadius,
          splashColor: accentColor.withValues(alpha: .10),
          highlightColor: accentColor.withValues(alpha: .06),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isAlternate
                    ? [
                        Colors.white.withValues(alpha: .48),
                        const Color(0xFFD9F3F7).withValues(alpha: .42),
                      ]
                    : [
                        Colors.white.withValues(alpha: .54),
                        const Color(0xFFDCEBFF).withValues(alpha: .40),
                      ],
              ),
              borderRadius: borderRadius,
              border: Border.all(
                color: _isPressed
                    ? accentColor
                    : accentColor.withValues(alpha: .34),
                width: _isPressed ? 2 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: accentColor.withValues(alpha: _isPressed ? .22 : .12),
                  blurRadius: _isPressed ? 22 : 16,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: .34),
                  blurRadius: 1,
                  offset: const Offset(0, -1),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Color(0xE8204FAD),
                        Color(0xE61078B9),
                        Color(0xDF0891B2),
                      ],
                      stops: [0, .58, 1],
                    ),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(22),
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .22),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF1D4ED8).withValues(alpha: .16),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: _AdaptiveForecastHeading(
                    title: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                item.dayLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  shadows: [
                                    Shadow(
                                      color: Color(0x400F172A),
                                      blurRadius: 3,
                                      offset: Offset(0, 1),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: Color(0xD9FFFFFF),
                            ),
                          ],
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .16),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: .20),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            child: Text(
                              item.dateLabel,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Color(0xEBFFFFFF),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    icon: Semantics(
                      label: context.strings.prevalentCondition(
                        item.description,
                      ),
                      image: true,
                      child: Image.asset(
                        item.iconUrl,
                        width: 42,
                        height: 42,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.cloud_outlined,
                          size: 32,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    values: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Semantics(
                          label: context.strings.maximumPrecipitationChance(
                            item.precipitationProbability,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.water_drop_rounded,
                                size: 14,
                                color: Color(0xFFBAE6FD),
                              ),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 108,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    'max ${item.precipitationProbability}%',
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 7,
                          children: [
                            Text(
                              '${item.minimumTemperature}°',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFD8EEFF),
                              ),
                            ),
                            Text(
                              '${item.maximumTemperature}°',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (periods.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                    child: Column(
                      children: [
                        for (
                          var index = 0;
                          index < periods.length;
                          index++
                        ) ...[
                          _DailyPeriodCard(period: periods[index]),
                          if (index < periods.length - 1)
                            const SizedBox(height: 8),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DailyPeriodCard extends StatelessWidget {
  const _DailyPeriodCard({required this.period});

  final DailyPeriodForecast period;

  @override
  Widget build(BuildContext context) {
    final isMorning = period.timeRangeLabel == '06–12';
    final accentColor = isMorning
        ? const Color(0xFFD97706)
        : const Color(0xFF4F46E5);
    final titleColor = isMorning
        ? const Color(0xFF92400E)
        : const Color(0xFF3730A3);
    final conditionLabel = period.description;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isMorning
              ? [
                  const Color(0xFFFFF7D6).withValues(alpha: .72),
                  const Color(0xFFFFFBEB).withValues(alpha: .46),
                  Colors.white.withValues(alpha: .34),
                ]
              : [
                  const Color(0xFFE8EDFF).withValues(alpha: .70),
                  const Color(0xFFE0F2FE).withValues(alpha: .48),
                  Colors.white.withValues(alpha: .32),
                ],
          stops: const [0, .58, 1],
        ),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: accentColor.withValues(alpha: .30)),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: .10),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: .34),
            blurRadius: 1,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: .13),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: accentColor.withValues(alpha: .20),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isMorning
                                ? Icons.brightness_4_rounded
                                : Icons.nightlight_round,
                            size: 12,
                            color: accentColor,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              period.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.35,
                                fontWeight: FontWeight.w900,
                                color: titleColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 3),
              Text(
                period.timeRangeLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: titleColor.withValues(alpha: .76),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Semantics(
                label: conditionLabel,
                image: true,
                child: Image.asset(
                  period.iconUrl,
                  width: 48,
                  height: 48,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.cloud_outlined,
                    size: 40,
                    color: Color(0xFF2563EB),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      conditionLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF334155),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 14,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.water_drop_rounded,
                              size: 14,
                              color: Color(0xFF0284C7),
                            ),
                            Text(
                              '${period.precipitationProbability}%',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF0369A1),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${period.minimumTemperature}° / '
                          '${period.maximumTemperature}°',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

void _showDailyForecastDetails(
  BuildContext context, {
  required DailyForecast item,
  required String locationLabel,
}) {
  Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      settings: const RouteSettings(name: 'daily-forecast-details'),
      transitionDuration: const Duration(milliseconds: 280),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, _, _) =>
          _DailyForecastDetailsPage(item: item, locationLabel: locationLabel),
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(curved),
          child: FadeTransition(opacity: curved, child: child),
        );
      },
    ),
  );
}

enum _DailyHourPeriod { night, morning, afternoon, evening }

enum _DailyDetailsView { summary, hourly }

const _dailyDetailsBackgroundColor = Color(0xFF58AFE3);

extension on _DailyHourPeriod {
  bool includes(int hour) => switch (this) {
    _DailyHourPeriod.night => hour < 6,
    _DailyHourPeriod.morning => hour >= 6 && hour < 12,
    _DailyHourPeriod.afternoon => hour >= 12 && hour < 18,
    _DailyHourPeriod.evening => hour >= 18,
  };

  Color get accent => switch (this) {
    _DailyHourPeriod.night => const Color(0xFF4F46E5),
    _DailyHourPeriod.morning => const Color(0xFFD97706),
    _DailyHourPeriod.afternoon => const Color(0xFF0891B2),
    _DailyHourPeriod.evening => const Color(0xFF7C3AED),
  };
}

class _DailyForecastDetailsPage extends StatefulWidget {
  const _DailyForecastDetailsPage({
    required this.item,
    required this.locationLabel,
  });

  final DailyForecast item;
  final String locationLabel;

  @override
  State<_DailyForecastDetailsPage> createState() =>
      _DailyForecastDetailsPageState();
}

class _DailyForecastDetailsPageState extends State<_DailyForecastDetailsPage> {
  late _DailyHourPeriod _selectedPeriod;
  _DailyDetailsView _selectedView = _DailyDetailsView.summary;

  DailyForecast get item => widget.item;

  @override
  void initState() {
    super.initState();
    final available = _availablePeriods(item.hourlyForecast);
    _selectedPeriod = available.contains(_DailyHourPeriod.morning)
        ? _DailyHourPeriod.morning
        : available.isEmpty
        ? _DailyHourPeriod.morning
        : available.first;
  }

  Set<_DailyHourPeriod> _availablePeriods(List<HourlyForecast> forecasts) => {
    for (final period in _DailyHourPeriod.values)
      if (forecasts.any(
        (forecast) => period.includes(forecast.localDateTime.hour),
      ))
        period,
  };

  @override
  Widget build(BuildContext context) {
    final availablePeriods = _availablePeriods(item.hourlyForecast);
    final selectedForecasts = item.hourlyForecast
        .where(
          (forecast) => _selectedPeriod.includes(forecast.localDateTime.hour),
        )
        .toList(growable: false);
    final humidity = _averageValue(
      item.hourlyForecast.map((forecast) => forecast.humidity),
    );
    final cloudCover = _averageValue(
      item.hourlyForecast.map((forecast) => forecast.cloudCover),
    );
    final precipitationDetails = <String>[
      if ((item.rainAmount ?? 0) > 0)
        '${context.strings.rain} ${formatPrecipitation(item.rainAmount!, item.precipitationUnit, context.strings)}',
      if ((item.showersAmount ?? 0) > 0)
        '${context.strings.showers} ${formatPrecipitation(item.showersAmount!, item.precipitationUnit, context.strings)}',
      if ((item.snowfallAmount ?? 0) > 0)
        '${context.strings.snow} ${formatPrecipitation(item.snowfallAmount!, item.snowfallUnit, context.strings)}',
    ].join(' · ');

    const systemOverlay = SystemUiOverlayStyle.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemOverlay.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        key: const ValueKey('daily-details-page'),
        backgroundColor: _dailyDetailsBackgroundColor,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(
              key: ValueKey('daily-details-background'),
              color: _dailyDetailsBackgroundColor,
            ),
            SafeArea(
              child: ListView(
                key: const ValueKey('daily-details-scroll'),
                padding: const EdgeInsets.fromLTRB(18, 92, 18, 32),
                children: [
                  Container(
                    key: const ValueKey('daily-details-heading-card'),
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(15, 12, 15, 13),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xEB102A56), Color(0xE3245BB5)],
                      ),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .58),
                        width: 1.2,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x5206112A),
                          blurRadius: 20,
                          offset: Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${item.dayLabel}, ${item.dateLabel}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 25,
                            height: 1.08,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          widget.locationLabel,
                          key: const ValueKey('daily-details-location'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 15,
                            height: 1.25,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFE5EEFF),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _DailyOverviewCard(item: item),
                  const SizedBox(height: 14),
                  _DailyDetailsViewSwitcher(
                    selectedView: _selectedView,
                    onSelected: (view) {
                      if (view == _selectedView) return;
                      HapticFeedback.selectionClick();
                      setState(() => _selectedView = view);
                    },
                  ),
                  const SizedBox(height: 14),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    reverseDuration: const Duration(milliseconds: 190),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (currentChild, previousChildren) => Stack(
                      alignment: Alignment.topCenter,
                      children: [
                        ...previousChildren,
                        if (currentChild != null) currentChild,
                      ],
                    ),
                    transitionBuilder: (child, animation) {
                      final slide = Tween<Offset>(
                        begin: const Offset(.035, 0),
                        end: Offset.zero,
                      ).animate(animation);
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(position: slide, child: child),
                      );
                    },
                    child: _selectedView == _DailyDetailsView.summary
                        ? _DailySummaryContent(
                            key: const ValueKey('daily-summary-content'),
                            item: item,
                            humidity: humidity,
                            cloudCover: cloudCover,
                            precipitationDetails: precipitationDetails,
                          )
                        : _DailyHourlyContent(
                            key: const ValueKey('daily-hourly-content'),
                            item: item,
                            selectedPeriod: _selectedPeriod,
                            availablePeriods: availablePeriods,
                            forecasts: selectedForecasts,
                            onPeriodSelected: (period) {
                              if (period == _selectedPeriod ||
                                  !availablePeriods.contains(period)) {
                                return;
                              }
                              setState(() => _selectedPeriod = period);
                            },
                          ),
                  ),
                ],
              ),
            ),
            SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  height: 70,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                      child: _BackPillButton(
                        key: const ValueKey('daily-details-back'),
                        label: context.strings.back,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyDetailsViewSwitcher extends StatelessWidget {
  const _DailyDetailsViewSwitcher({
    required this.selectedView,
    required this.onSelected,
  });

  final _DailyDetailsView selectedView;
  final ValueChanged<_DailyDetailsView> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('daily-details-view-switcher'),
      width: double.infinity,
      child: SegmentedButton<_DailyDetailsView>(
        segments: [
          ButtonSegment(
            value: _DailyDetailsView.summary,
            label: Text(
              context.strings.text('RIEPILOGO', 'SUMMARY'),
              key: const ValueKey('daily-view-summary'),
            ),
          ),
          ButtonSegment(
            value: _DailyDetailsView.hourly,
            label: Text(
              context.strings.text('ORA PER ORA', 'HOUR BY HOUR'),
              key: const ValueKey('daily-view-hourly'),
            ),
          ),
        ],
        selected: {selectedView},
        onSelectionChanged: (selection) => onSelected(selection.first),
        showSelectedIcon: false,
        expandedInsets: EdgeInsets.zero,
        style: _appSegmentedButtonStyle(),
      ),
    );
  }
}

class _DailySummaryContent extends StatelessWidget {
  const _DailySummaryContent({
    super.key,
    required this.item,
    required this.humidity,
    required this.cloudCover,
    required this.precipitationDetails,
  });

  final DailyForecast item;
  final int? humidity;
  final int? cloudCover;
  final String precipitationDetails;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WeatherSectionTitle(context.strings.futureDayOverview),
        const SizedBox(height: 10),
        _DailyPeriodsDetails(item: item),
        const SizedBox(height: 22),
        WeatherSectionTitle(context.strings.keyData),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final logicalWidth =
                constraints.maxWidth /
                MediaQuery.textScalerOf(context).scale(1);
            final columns = logicalWidth >= 620
                ? 4
                : logicalWidth < 280
                ? 1
                : 2;
            const spacing = 8.0;
            final width =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                _DailyMetricTile(
                  width: width,
                  icon: Icons.thermostat_rounded,
                  accentColor: const Color(0xFFEA580C),
                  tintColor: const Color(0xFFFFF1E8),
                  label: context.strings.feelsLike,
                  value: _temperatureRange(
                    item.minimumApparentTemperature,
                    item.maximumApparentTemperature,
                    context.strings.notAvailable,
                  ),
                ),
                _DailyMetricTile(
                  width: width,
                  icon: Icons.water_drop_rounded,
                  accentColor: const Color(0xFF0284C7),
                  tintColor: const Color(0xFFE0F2FE),
                  label: context.strings.expectedAccumulation,
                  value: item.precipitationAmount == null
                      ? context.strings.notAvailable
                      : formatPrecipitation(
                          item.precipitationAmount!,
                          item.precipitationUnit,
                          context.strings,
                        ),
                  subtitle: precipitationDetails.isEmpty
                      ? null
                      : precipitationDetails,
                ),
                _DailyMetricTile(
                  width: width,
                  icon: Icons.water_rounded,
                  accentColor: const Color(0xFF0891B2),
                  tintColor: const Color(0xFFECFEFF),
                  label: context.strings.averageHumidity,
                  value: humidity == null
                      ? context.strings.notAvailable
                      : '$humidity%',
                ),
                _DailyMetricTile(
                  width: width,
                  icon: Icons.cloud_rounded,
                  accentColor: const Color(0xFF2563EB),
                  tintColor: const Color(0xFFEFF6FF),
                  label: context.strings.averageCloudCover,
                  value: cloudCover == null
                      ? context.strings.notAvailable
                      : '$cloudCover%',
                ),
                _DailyMetricTile(
                  width: width,
                  icon: Icons.air_rounded,
                  accentColor: const Color(0xFF0F766E),
                  tintColor: const Color(0xFFF0FDFA),
                  label: context.strings.maximumWind,
                  value: item.maximumWindSpeed == null
                      ? context.strings.notAvailable
                      : '${item.maximumWindSpeed} ${item.windSpeedUnit}',
                  subtitle: context.strings.maximumWindExplanation,
                ),
                _DailyMetricTile(
                  width: width,
                  icon: Icons.storm_rounded,
                  accentColor: const Color(0xFF4F46E5),
                  tintColor: const Color(0xFFEEF2FF),
                  label: context.strings.maximumGusts,
                  value: item.maximumWindGust == null
                      ? context.strings.notAvailable
                      : '${item.maximumWindGust} ${item.windSpeedUnit}',
                  subtitle: context.strings.maximumGustExplanation,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        _DailySunInfoBar(item: item),
      ],
    );
  }
}

class _DailyHourlyContent extends StatelessWidget {
  const _DailyHourlyContent({
    super.key,
    required this.item,
    required this.selectedPeriod,
    required this.availablePeriods,
    required this.forecasts,
    required this.onPeriodSelected,
  });

  final DailyForecast item;
  final _DailyHourPeriod selectedPeriod;
  final Set<_DailyHourPeriod> availablePeriods;
  final List<HourlyForecast> forecasts;
  final ValueChanged<_DailyHourPeriod> onPeriodSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WeatherSectionTitle(context.strings.hourlyForecast),
        const SizedBox(height: 10),
        if (item.hourlyForecast.isEmpty)
          const _DetailsUnavailableNotice()
        else
          _DailyHourlyPanel(
            selectedPeriod: selectedPeriod,
            availablePeriods: availablePeriods,
            forecasts: forecasts,
            onPeriodSelected: onPeriodSelected,
          ),
      ],
    );
  }
}

class _DailyOverviewCard extends StatelessWidget {
  const _DailyOverviewCard({required this.item});

  final DailyForecast item;

  @override
  Widget build(BuildContext context) {
    final stack =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(1) > 1.35;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .88),
            const Color(0xFFEAF4FF).withValues(alpha: .68),
          ],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: Colors.white.withValues(alpha: .94),
          width: 1.4,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x290F172A),
            blurRadius: 28,
            offset: Offset(0, 12),
          ),
          BoxShadow(
            color: Color(0x66FFFFFF),
            blurRadius: 2,
            offset: Offset(0, -1),
          ),
        ],
      ),
      child: Flex(
        direction: stack ? Axis.vertical : Axis.horizontal,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 78,
            height: 78,
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: .92),
                  const Color(0xFFDDEEFF).withValues(alpha: .70),
                ],
              ),
              borderRadius: BorderRadius.circular(23),
              border: Border.all(color: Colors.white),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x242563EB),
                  blurRadius: 16,
                  offset: Offset(0, 7),
                ),
              ],
            ),
            child: Semantics(
              label: item.description,
              image: true,
              child: Image.asset(
                item.iconUrl,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.cloud_outlined,
                  size: 52,
                  color: Color(0xFF2563EB),
                ),
              ),
            ),
          ),
          SizedBox(width: stack ? 0 : 14, height: stack ? 12 : 0),
          Flexible(
            flex: stack ? 0 : 1,
            fit: stack ? FlexFit.loose : FlexFit.tight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  item.description,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 17,
                    height: 1.05,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 9,
                  runSpacing: 7,
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${item.minimumTemperature}° / '
                      '${item.maximumTemperature}°',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 21,
                        height: 1,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -.4,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDFF4FF).withValues(alpha: .90),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: const Color(0xFF38BDF8).withValues(alpha: .34),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.water_drop_rounded,
                            size: 14,
                            color: Color(0xFF0284C7),
                          ),
                          const SizedBox(width: 2),
                          Text(
                            'max ${item.precipitationProbability}%',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF0369A1),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyPeriodsDetails extends StatelessWidget {
  const _DailyPeriodsDetails({required this.item});

  final DailyForecast item;

  @override
  Widget build(BuildContext context) {
    final periods = [
      if (item.morningForecast != null) item.morningForecast!,
      if (item.eveningForecast != null) item.eveningForecast!,
    ];
    if (periods.isEmpty) return const _DetailsUnavailableNotice();
    return LayoutBuilder(
      builder: (context, constraints) {
        final stack =
            constraints.maxWidth < 330 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.35;
        if (stack) {
          return Column(
            children: [
              for (var index = 0; index < periods.length; index++) ...[
                _DailyPeriodSummary(period: periods[index]),
                if (index < periods.length - 1) const SizedBox(height: 9),
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < periods.length; index++) ...[
              Expanded(child: _DailyPeriodSummary(period: periods[index])),
              if (index < periods.length - 1) const SizedBox(width: 9),
            ],
          ],
        );
      },
    );
  }
}

class _DailyPeriodSummary extends StatelessWidget {
  const _DailyPeriodSummary({required this.period});

  final DailyPeriodForecast period;

  @override
  Widget build(BuildContext context) {
    final isMorning = period.timeRangeLabel == '06–12';
    final accent = isMorning
        ? const Color(0xFFD97706)
        : const Color(0xFF5B4FE9);
    final tint = isMorning ? const Color(0xFFFFF3D5) : const Color(0xFFEDEBFF);
    return Container(
      constraints: const BoxConstraints(minHeight: 116),
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            tint.withValues(alpha: .88),
            Colors.white.withValues(alpha: .66),
          ],
        ),
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: accent.withValues(alpha: .30), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: .12),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 27,
                height: 27,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: .13),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isMorning
                      ? Icons.wb_sunny_rounded
                      : Icons.nights_stay_rounded,
                  size: 16,
                  color: accent,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  period.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: accent,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .58),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  period.timeRangeLabel,
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Image.asset(
                period.iconUrl,
                width: 43,
                height: 43,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.cloud_outlined,
                  size: 35,
                  color: Color(0xFF2563EB),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      period.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        height: 1.08,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF334155),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${period.minimumTemperature}° / '
                      '${period.maximumTemperature}°  ·  '
                      '${period.precipitationProbability}%',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DailyMetricTile extends StatelessWidget {
  const _DailyMetricTile({
    required this.width,
    required this.icon,
    required this.accentColor,
    required this.tintColor,
    required this.label,
    required this.value,
    this.subtitle,
  });

  final double width;
  final IconData icon;
  final Color accentColor;
  final Color tintColor;
  final String label;
  final String value;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Container(
        constraints: const BoxConstraints(minHeight: 100),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: .88),
              tintColor.withValues(alpha: .74),
            ],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: accentColor.withValues(alpha: .36),
            width: 1.15,
          ),
          boxShadow: [
            const BoxShadow(
              color: Color(0x1F0F172A),
              blurRadius: 15,
              offset: Offset(0, 7),
            ),
            BoxShadow(
              color: accentColor.withValues(alpha: .09),
              blurRadius: 18,
              spreadRadius: -3,
            ),
          ],
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 11, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 31,
                        height: 31,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              accentColor.withValues(alpha: .18),
                              accentColor.withValues(alpha: .08),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: accentColor.withValues(alpha: .30),
                          ),
                        ),
                        child: Icon(icon, size: 17, color: accentColor),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            height: 1.05,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -.15,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 5),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DailySunInfoBar extends StatelessWidget {
  const _DailySunInfoBar({required this.item});

  final DailyForecast item;

  @override
  Widget build(BuildContext context) {
    final unavailable = context.strings.notAvailable;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .86),
            const Color(0xFFEAF2FF).withValues(alpha: .66),
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Colors.white.withValues(alpha: .92),
          width: 1.2,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x240F172A),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _DailySunInfo(
              astronomyEvent: AstronomyEventType.sunrise,
              label: context.strings.sunrise,
              value: item.sunriseLabel ?? unavailable,
              color: const Color(0xFFF4B400),
            ),
          ),
          const _DailyInfoDivider(),
          Expanded(
            child: _DailySunInfo(
              astronomyEvent: AstronomyEventType.sunset,
              label: context.strings.sunset,
              value: item.sunsetLabel ?? unavailable,
              color: const Color(0xFFF26922),
            ),
          ),
          const _DailyInfoDivider(),
          Expanded(
            child: _DailySunInfo(
              icon: Icons.light_mode_rounded,
              label: context.strings.maximumUv,
              value: item.uvIndex == null
                  ? unavailable
                  : _decimal(item.uvIndex),
              color: const Color(0xFFEA580C),
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyInfoDivider extends StatelessWidget {
  const _DailyInfoDivider();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 38,
    margin: const EdgeInsets.symmetric(horizontal: 4),
    color: const Color(0x1F475569),
  );
}

class _DailySunInfo extends StatelessWidget {
  const _DailySunInfo({
    this.icon,
    this.astronomyEvent,
    required this.label,
    required this.value,
    required this.color,
  }) : assert(icon != null || astronomyEvent != null);

  final IconData? icon;
  final AstronomyEventType? astronomyEvent;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 29,
          height: 29,
          decoration: BoxDecoration(
            color: color.withValues(alpha: .11),
            shape: BoxShape.circle,
          ),
          child: astronomyEvent == null
              ? Icon(icon, size: 17, color: color)
              : Center(
                  child: AstronomyEventIcon(event: astronomyEvent!, size: 22),
                ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            color: Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: Color(0xFF0F172A),
            ),
          ),
        ),
      ],
    );
  }
}

class _DailyHourlyPanel extends StatelessWidget {
  const _DailyHourlyPanel({
    required this.selectedPeriod,
    required this.availablePeriods,
    required this.forecasts,
    required this.onPeriodSelected,
  });

  final _DailyHourPeriod selectedPeriod;
  final Set<_DailyHourPeriod> availablePeriods;
  final List<HourlyForecast> forecasts;
  final ValueChanged<_DailyHourPeriod> onPeriodSelected;

  String _label(BuildContext context, _DailyHourPeriod period) =>
      switch (period) {
        _DailyHourPeriod.night => context.strings.night,
        _DailyHourPeriod.morning => context.strings.morning,
        _DailyHourPeriod.afternoon => context.strings.afternoon,
        _DailyHourPeriod.evening => context.strings.evening,
      };

  String _keySuffix(_DailyHourPeriod period) => switch (period) {
    _DailyHourPeriod.night => 'night',
    _DailyHourPeriod.morning => 'morning',
    _DailyHourPeriod.afternoon => 'afternoon',
    _DailyHourPeriod.evening => 'evening',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .88),
            const Color(0xFFEAF2FF).withValues(alpha: .70),
          ],
        ),
        borderRadius: BorderRadius.circular(25),
        border: Border.all(
          color: Colors.white.withValues(alpha: .94),
          width: 1.3,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x290F172A),
            blurRadius: 26,
            offset: Offset(0, 11),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 3),
            child: Row(
              children: [
                for (final period in _DailyHourPeriod.values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: _DailyPeriodButton(
                        key: ValueKey(
                          'daily-hour-period-${_keySuffix(period)}',
                        ),
                        label: _label(context, period),
                        icon: switch (period) {
                          _DailyHourPeriod.night => Icons.dark_mode_rounded,
                          _DailyHourPeriod.morning => Icons.wb_sunny_rounded,
                          _DailyHourPeriod.afternoon =>
                            Icons.light_mode_rounded,
                          _DailyHourPeriod.evening => Icons.nights_stay_rounded,
                        },
                        accent: period.accent,
                        selected: period == selectedPeriod,
                        enabled: availablePeriods.contains(period),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          onPeriodSelected(period);
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (forecasts.isEmpty)
            const Padding(
              padding: EdgeInsets.all(12),
              child: _DetailsUnavailableNotice(),
            )
          else
            for (var index = 0; index < forecasts.length; index++) ...[
              if (index > 0)
                const Divider(
                  height: 1,
                  indent: 12,
                  endIndent: 12,
                  color: Color(0x1F475569),
                ),
              _HourlyForecastDetailRow(
                forecast: forecasts[index],
                accentColor: selectedPeriod.accent,
              ),
            ],
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _DailyPeriodButton extends StatelessWidget {
  const _DailyPeriodButton({
    super.key,
    required this.label,
    required this.icon,
    required this.accent,
    required this.selected,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color accent;
  final bool selected;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      enabled: enabled,
      child: Material(
        color: selected ? accent : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(12),
          child: Opacity(
            opacity: enabled ? 1 : .38,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 15, color: selected ? Colors.white : accent),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        color: selected
                            ? Colors.white
                            : const Color(0xFF334155),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HourlyForecastDetailRow extends StatelessWidget {
  const _HourlyForecastDetailRow({
    required this.forecast,
    required this.accentColor,
  });

  final HourlyForecast forecast;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey(
        'daily-hour-${(forecast.instant ?? forecast.localDateTime).toIso8601String()}',
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: .13),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: accentColor.withValues(alpha: .28)),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.center,
              child: Text(
                forecast.timeLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: accentColor,
                ),
              ),
            ),
          ),
          Image.asset(
            forecast.iconUrl,
            width: 38,
            height: 38,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Icon(
              Icons.cloud_outlined,
              size: 32,
              color: Color(0xFF2563EB),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      forecast.description,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      forecast.apparentTemperature == null
                          ? '${forecast.temperature}°'
                          : '${forecast.temperature}° · '
                                '${context.strings.feelsLikeValue(forecast.apparentTemperature!)}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  runSpacing: 3,
                  children: [
                    _HourlyDetailValue(
                      icon: Icons.water_drop_rounded,
                      value:
                          '${forecast.precipitationProbability}%'
                          '${forecast.precipitationAmount == null ? '' : ' · ${formatPrecipitation(forecast.precipitationAmount!, forecast.precipitationUnit, context.strings)}'}',
                    ),
                    if (forecast.humidity != null)
                      _HourlyDetailValue(
                        icon: Icons.water_rounded,
                        value: '${forecast.humidity}%',
                      ),
                    if (forecast.windSpeed != null)
                      _HourlyDetailValue(
                        icon: Icons.air_rounded,
                        value:
                            '${forecast.windSpeed} ${forecast.windSpeedUnit}',
                      ),
                    if (forecast.cloudCover != null)
                      _HourlyDetailValue(
                        icon: Icons.cloud_rounded,
                        value: '${forecast.cloudCover}%',
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HourlyDetailValue extends StatelessWidget {
  const _HourlyDetailValue({required this.icon, required this.value});

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: const Color(0xFF0284C7)),
          const SizedBox(width: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: Color(0xFF475569),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailsUnavailableNotice extends StatelessWidget {
  const _DetailsUnavailableNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .60),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        context.strings.noPeriodDetails,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          color: Color(0xFF475569),
        ),
      ),
    );
  }
}

int? _averageValue(Iterable<int?> values) {
  final available = values.whereType<int>().toList(growable: false);
  if (available.isEmpty) return null;
  return (available.reduce((first, second) => first + second) /
          available.length)
      .round();
}

String _temperatureRange(int? minimum, int? maximum, String notAvailable) {
  if (minimum == null || maximum == null) return notAvailable;
  return '$minimum° / $maximum°';
}

String _decimal(double? value) {
  if (value == null) return '0';
  return value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
}

class _AstronomyTimelineSection extends StatelessWidget {
  const _AstronomyTimelineSection({
    required this.weather,
    required this.liveWeather,
  });

  final WeatherViewModel weather;
  final ValueListenable<WeatherViewModel?> liveWeather;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('astronomy-timeline'),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .72),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: .88)),
      ),
      child: ValueListenableBuilder<WeatherViewModel?>(
        valueListenable: liveWeather,
        builder: (context, live, _) {
          final current = live ?? weather;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _AstronomyTrack(
                key: const ValueKey('sun-timeline'),
                trackId: 'sun',
                title: context.strings.sun,
                startLabel: context.strings.sunrise,
                middleLabel: context.strings.solarNoonLabel,
                endLabel: context.strings.sunset,
                start: weather.sunRise,
                middle: weather.solarNoon,
                end: weather.sunSet,
                startFallback: weather.sunRiseLabel,
                endFallback: weather.sunSetLabel,
                startEvent: AstronomyEventType.sunrise,
                endEvent: AstronomyEventType.sunset,
                middleIcon: Icons.wb_sunny_rounded,
                middleIconColor: const Color(0xFFFFD600),
                colors: const [Color(0xFFFFC928), Color(0xFFF26922)],
                now: current.localNow,
              ),
              const SizedBox(height: 14),
              _AstronomyTrack(
                key: const ValueKey('moon-timeline'),
                trackId: 'moon',
                title: context.strings.moon,
                startLabel: context.strings.moonrise,
                middleLabel: context.strings.moonHighLabel,
                endLabel: context.strings.moonset,
                start: weather.moonRise,
                middle: weather.moonHigh,
                end: weather.moonSet,
                startFallback: weather.moonRiseLabel,
                endFallback: weather.moonSetLabel,
                startEvent: AstronomyEventType.moonrise,
                endEvent: AstronomyEventType.moonset,
                middleIcon: Icons.nightlight_round,
                middleIconColor: const Color(0xFF8B5CF6),
                colors: const [Color(0xFFC7D2FE), Color(0xFF4F46E5)],
                now: current.localNow,
              ),
              const SizedBox(height: 10),
              Text(
                context.strings.estimatedTime,
                style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AstronomyTrack extends StatelessWidget {
  const _AstronomyTrack({
    super.key,
    required this.trackId,
    required this.title,
    required this.startLabel,
    required this.middleLabel,
    required this.endLabel,
    required this.start,
    required this.middle,
    required this.end,
    required this.startFallback,
    required this.endFallback,
    required this.startEvent,
    required this.endEvent,
    required this.middleIcon,
    required this.middleIconColor,
    required this.colors,
    required this.now,
  });

  final String trackId;
  final String title;
  final String startLabel;
  final String middleLabel;
  final String endLabel;
  final String? start;
  final String? middle;
  final String? end;
  final String startFallback;
  final String endFallback;
  final AstronomyEventType startEvent;
  final AstronomyEventType endEvent;
  final IconData middleIcon;
  final Color middleIconColor;
  final List<Color> colors;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    var startDate = _civilDateTime(start);
    var endDate = _civilDateTime(end);
    final currentDate = _civilClock(now);
    if (startDate != null && endDate != null && !endDate.isAfter(startDate)) {
      if (currentDate.isBefore(startDate) && !currentDate.isAfter(endDate)) {
        startDate = startDate.subtract(const Duration(days: 1));
      } else {
        endDate = endDate.add(const Duration(days: 1));
      }
    }
    final progress = startDate == null || endDate == null
        ? null
        : (currentDate.difference(startDate).inSeconds /
                  endDate.difference(startDate).inSeconds)
              .clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: TextStyle(fontWeight: FontWeight.w900, color: colors.last),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 12,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                key: ValueKey('$trackId-timeline-line'),
                height: 5,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: colors),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              if (progress != null)
                Align(
                  alignment: Alignment(progress * 2 - 1, 0),
                  child: Container(
                    key: ValueKey('$trackId-current-position'),
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.last, width: 3),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 7),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _AstronomyNode(
                label: startLabel,
                value: _eventTime(start, startFallback),
                event: startEvent,
              ),
            ),
            Expanded(
              child: _AstronomyNode(
                label: middleLabel,
                value: _civilDateTime(middle) == null
                    ? context.strings.notAvailable
                    : '≈ ${_eventTime(middle, context.strings.notAvailable)}',
                icon: middleIcon,
                iconColor: middleIconColor,
              ),
            ),
            Expanded(
              child: _AstronomyNode(
                label: endLabel,
                value: _eventTime(end, endFallback),
                event: endEvent,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

DateTime _civilClock(DateTime value) => DateTime.utc(
  value.year,
  value.month,
  value.day,
  value.hour,
  value.minute,
  value.second,
  value.millisecond,
  value.microsecond,
);

DateTime? _civilDateTime(String? value) {
  final parsed = DateTime.tryParse(value ?? '');
  if (parsed == null) return null;
  return DateTime.utc(
    parsed.year,
    parsed.month,
    parsed.day,
    parsed.hour,
    parsed.minute,
    parsed.second,
    parsed.millisecond,
    parsed.microsecond,
  );
}

class _AstronomyNode extends StatelessWidget {
  const _AstronomyNode({
    required this.label,
    required this.value,
    this.event,
    this.icon,
    this.iconColor,
  });

  final String label;
  final String value;
  final AstronomyEventType? event;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (event != null)
        AstronomyEventIcon(event: event!, size: 29)
      else
        Icon(
          icon,
          size: 27,
          color: iconColor ?? const Color(0xFF475569),
          shadows: [
            Shadow(
              color: (iconColor ?? const Color(0xFF475569)).withValues(
                alpha: .35,
              ),
              blurRadius: 6,
            ),
          ],
        ),
      const SizedBox(height: 4),
      Text(
        label,
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 2),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w900)),
    ],
  );
}

String _eventTime(String? source, String fallback) {
  final parsed = DateTime.tryParse(source ?? '');
  if (parsed == null) return fallback;
  return '${parsed.hour.toString().padLeft(2, '0')}:${parsed.minute.toString().padLeft(2, '0')}';
}

class _DetailsList extends StatelessWidget {
  const _DetailsList({
    required this.weather,
    required this.liveWeather,
    required this.isMobile,
  });

  final WeatherViewModel weather;
  final ValueListenable<WeatherViewModel?> liveWeather;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final gust = weather.windGust;
    final unit = weather.windSpeedUnit;
    final detailTiles = [
      if (weather.apparentTemperature != null)
        _DetailTile(
          icon: Icons.thermostat_rounded,
          accent: const Color(0xFFEA580C),
          label: context.strings.feelsLike,
          value: '${weather.apparentTemperature}${weather.temperatureUnit}',
          compact: isMobile,
        ),
      _DetailTile(
        icon: Icons.water_drop_rounded,
        accent: const Color(0xFF0284C7),
        label: context.strings.humidity,
        value: '${weather.humidity}%',
        compact: isMobile,
      ),
      _DetailTile(
        icon: Icons.air_rounded,
        accent: const Color(0xFF0F766E),
        label: s.text('Vento attuale', 'Current wind'),
        value: '${weather.windSpeed} $unit',
        note: gust == null
            ? null
            : s.text('Raffiche fino a $gust $unit', 'Gusts up to $gust $unit'),
        compact: isMobile,
      ),
      _DetailTile(
        icon: Icons.visibility_rounded,
        accent: const Color(0xFF2563EB),
        label: context.strings.visibility,
        value: formatVisibilityValue(weather),
        compact: isMobile,
      ),
      ValueListenableBuilder<WeatherViewModel?>(
        valueListenable: liveWeather,
        builder: (context, live, _) => _DetailTile(
          icon: Icons.schedule_rounded,
          accent: const Color(0xFF7C3AED),
          label: context.strings.localTime,
          value: (live ?? weather).localDateTime,
          compact: isMobile,
          smallValue: true,
        ),
      ),
      if (weather.timezoneLabel.isNotEmpty)
        ValueListenableBuilder<WeatherViewModel?>(
          valueListenable: liveWeather,
          builder: (context, live, _) => _DetailTile(
            icon: Icons.public_rounded,
            accent: const Color(0xFF2563EB),
            label: context.strings.timezone,
            value: (live ?? weather).timezoneLabel,
            compact: isMobile,
            smallValue: true,
          ),
        ),
      _DetailTile(
        icon: Icons.update_rounded,
        accent: const Color(0xFF0F766E),
        label: context.strings.weatherUpdated,
        value: weather.updatedAtLabel,
        compact: isMobile,
        smallValue: true,
      ),
    ];

    if (isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < detailTiles.length; index++) ...[
            detailTiles[index],
            if (index < detailTiles.length - 1) const SizedBox(height: 10),
          ],
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final logicalWidth =
            constraints.maxWidth / MediaQuery.textScalerOf(context).scale(1);
        final columns = logicalWidth >= 680
            ? 4
            : logicalWidth < 280
            ? 1
            : 2;
        final width = (constraints.maxWidth - 10 * (columns - 1)) / columns;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final tile in detailTiles) SizedBox(width: width, child: tile),
          ],
        );
      },
    );
  }
}

@visibleForTesting
String formatVisibilityValue(WeatherViewModel weather) {
  final visibility = weather.visibility;
  if (visibility == null) return '—';
  if (weather.temperatureUnit == '°F') {
    return '${(visibility / 1609.344).toStringAsFixed(1)} mi';
  }
  return '${(visibility / 1000).toStringAsFixed(1)} km';
}

class _LegalSection extends StatelessWidget {
  const _LegalSection({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 5),
          Text(body, style: const TextStyle(height: 1.45)),
        ],
      ),
    );
  }
}

class _ExternalLink extends StatelessWidget {
  const _ExternalLink({
    required this.label,
    required this.url,
    this.compact = false,
  });

  final String label;
  final String url;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () async {
        final messenger = ScaffoldMessenger.maybeOf(context);
        try {
          final opened = await launchUrl(
            Uri.parse(url),
            mode: LaunchMode.externalApplication,
          );
          if (!opened && context.mounted) {
            messenger?.showSnackBar(
              SnackBar(content: Text(context.strings.openLinkFailed)),
            );
          }
        } catch (_) {
          if (context.mounted) {
            messenger?.showSnackBar(
              SnackBar(content: Text(context.strings.openLinkFailed)),
            );
          }
        }
      },
      style: TextButton.styleFrom(
        minimumSize: compact ? const Size(0, 28) : null,
        padding: compact
            ? const EdgeInsets.symmetric(horizontal: 2)
            : const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        tapTargetSize: compact
            ? MaterialTapTargetSize.shrinkWrap
            : MaterialTapTargetSize.padded,
        foregroundColor: const Color(0xFF1D4ED8),
        textStyle: TextStyle(
          fontSize: compact ? 11 : 13,
          fontWeight: FontWeight.w900,
          decoration: TextDecoration.underline,
        ),
      ),
      child: Text(label),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'WeatherApp',
      image: true,
      child: Image.asset(
        'assets/images/weatherapp-logo-cropped.png',
        width: width,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}

class _FrostedGlass extends StatelessWidget {
  const _FrostedGlass({
    required this.child,
    required this.radius,
    this.blurSigma = 0,
    this.padding,
    this.width,
    this.height,
    this.fills = const [Color(0x66FFFFFF), Color(0x3DFFFFFF)],
    this.shadow = true,
  });

  final Widget child;
  final double radius;
  final double blurSigma;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;
  final List<Color> fills;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    Widget painted = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: Colors.white.withValues(alpha: .78),
          width: 1.2,
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: fills,
        ),
      ),
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );

    if (blurSigma > 0) {
      painted = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: painted,
      );
    }

    return Container(
      width: width,
      height: height,
      decoration: ShapeDecoration(
        shape: shape,
        shadows: shadow
            ? [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: .22),
                  blurRadius: 42,
                  offset: const Offset(0, 16),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: .18),
                  blurRadius: 2,
                  offset: const Offset(0, -1),
                ),
              ]
            : const [],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: painted,
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.compact = false});

  final Widget child;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return _FrostedGlass(
      width: double.infinity,
      radius: 27,
      padding: EdgeInsets.all(compact ? 18 : 24),
      fills: const [Color(0xA6FFFFFF), Color(0x70EAF4FF)],
      shadow: true,
      child: child,
    );
  }
}

class _WeatherPanelShell extends StatelessWidget {
  const _WeatherPanelShell({
    required this.child,
    required this.isOverlay,
    this.preserveBackgroundDetails = false,
  });

  final Widget child;
  final bool isOverlay;
  final bool preserveBackgroundDetails;

  @override
  Widget build(BuildContext context) {
    final content = LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.hasBoundedHeight) return child;
        return SingleChildScrollView(child: child);
      },
    );

    return _FrostedGlass(
      width: double.infinity,
      height: isOverlay ? double.infinity : null,
      radius: isOverlay ? 0 : 27,
      padding: EdgeInsets.all(isOverlay ? 18 : 24),
      fills: isOverlay
          ? preserveBackgroundDetails
                ? const [Color(0x70FFFFFF), Color(0x47EAF4FF)]
                : const [Color(0xA3FFFFFF), Color(0x7AEAF4FF)]
          : const [Color(0xA6FFFFFF), Color(0x70EAF4FF)],
      shadow: !isOverlay,
      child: content,
    );
  }
}

class _BackToSearchButton extends StatelessWidget {
  const _BackToSearchButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return _BackPillButton(
      label: context.strings.changeCity,
      onPressed: onPressed,
    );
  }
}

class _BackPillButton extends StatefulWidget {
  const _BackPillButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  State<_BackPillButton> createState() => _BackPillButtonState();
}

class _BackPillButtonState extends State<_BackPillButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(999));
    return Semantics(
      button: true,
      label: widget.label,
      child: AnimatedScale(
        scale: _isPressed ? .97 : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          constraints: const BoxConstraints(minHeight: 44),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _isPressed
                  ? const [Color(0xFFE0F2FE), Color(0xFFCFE8FF)]
                  : const [Color(0xF2FFFFFF), Color(0xD9E4F3FF)],
            ),
            borderRadius: radius,
            border: Border.all(
              color: const Color(0xFF3B82F6).withValues(alpha: .38),
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(
                  0xFF2563EB,
                ).withValues(alpha: _isPressed ? .10 : .16),
                blurRadius: _isPressed ? 7 : 12,
                offset: Offset(0, _isPressed ? 2 : 4),
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: .55),
                blurRadius: 1,
                offset: const Offset(0, -1),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: radius,
            child: InkWell(
              onTapDown: (_) => setState(() => _isPressed = true),
              onTapCancel: () => setState(() => _isPressed = false),
              onTap: () {
                setState(() => _isPressed = false);
                widget.onPressed();
              },
              borderRadius: radius,
              splashColor: const Color(0xFF2563EB).withValues(alpha: .12),
              highlightColor: const Color(0xFF60A5FA).withValues(alpha: .08),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 9, 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF2563EB), Color(0xFF0891B2)],
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .68),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(
                              0xFF2563EB,
                            ).withValues(alpha: .24),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        size: 17,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        widget.label,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          letterSpacing: .05,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFF7F7), Color(0xFFFFE4E6)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFDA4AF)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1FB91C1C),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 20,
            color: Color(0xFFBE123C),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF991B1B),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailTile extends StatelessWidget {
  const _DetailTile({
    this.icon,
    this.astronomyEvent,
    required this.accent,
    required this.label,
    required this.value,
    this.compact = false,
    this.smallValue = false,
    this.note,
  }) : assert(icon != null || astronomyEvent != null);

  final IconData? icon;
  final AstronomyEventType? astronomyEvent;
  final Color accent;
  final String label;
  final String value;
  final bool compact;
  final bool smallValue;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minHeight: compact ? 66 : 74),
      clipBehavior: Clip.antiAlias,
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .84),
            const Color(0xFFE7F2FF).withValues(alpha: .58),
            const Color(0xFFDCEBFF).withValues(alpha: .42),
          ],
          stops: const [0, .62, 1],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Colors.white.withValues(alpha: .88),
          width: 1.25,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB).withValues(alpha: .10),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
          const BoxShadow(
            color: Color(0x66FFFFFF),
            blurRadius: 1,
            offset: Offset(0, -1),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: compact ? 38 : 42,
            height: compact ? 38 : 42,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accent.withValues(alpha: .18),
                  accent.withValues(alpha: .08),
                ],
              ),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: accent.withValues(alpha: .28)),
            ),
            child: astronomyEvent == null
                ? Icon(icon, size: compact ? 20 : 22, color: accent)
                : Center(
                    child: AstronomyEventIcon(
                      event: astronomyEvent!,
                      size: compact ? 28 : 31,
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                WeatherSectionTitle(label),
                SizedBox(height: compact ? 6 : 7),
                Text(
                  value,
                  textAlign: TextAlign.left,
                  maxLines: compact ? null : 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact
                        ? smallValue
                              ? 13
                              : 15
                        : 16,
                    height: smallValue ? 1.2 : 1.12,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                if (note != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    note!,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xff075985),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyWeather extends StatelessWidget {
  const _EmptyWeather({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WeatherSectionTitle(context.strings.readyForSearch),
        const SizedBox(height: 10),
        Text(
          context.strings.emptyTitle,
          style: const TextStyle(
            fontSize: 46,
            height: .96,
            fontWeight: FontWeight.w900,
            color: Color(0xFF101828),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          context.strings.emptyBody,
          style: const TextStyle(
            fontSize: 17,
            height: 1.5,
            color: Color(0xFF667085),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );

    if (onBack == null) return copy;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: copy),
        const SizedBox(width: 10),
        _BackToSearchButton(onPressed: onBack!),
      ],
    );
  }
}

class _LoadingWeather extends StatefulWidget {
  const _LoadingWeather({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<_LoadingWeather> createState() => _LoadingWeatherState();
}

class _LoadingWeatherState extends State<_LoadingWeather>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    )..repeat();
  }

  @override
  void dispose() {
    _shimmerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.hasBoundedHeight && constraints.maxHeight < 520;
        final loadingContent = AnimatedBuilder(
          animation: _shimmerController,
          builder: (context, child) {
            final progress = _shimmerController.value;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _Skeleton(
                        width: 150,
                        height: 16,
                        progress: progress,
                      ),
                    ),
                    if (widget.onBack != null) ...[
                      const SizedBox(width: 10),
                      _BackToSearchButton(onPressed: widget.onBack!),
                    ],
                  ],
                ),
                SizedBox(height: compact ? 10 : 14),
                _Skeleton(
                  width: double.infinity,
                  height: compact ? 54 : 64,
                  progress: progress,
                ),
                SizedBox(height: compact ? 14 : 20),
                Row(
                  children: [
                    Expanded(
                      child: _Skeleton(
                        width: double.infinity,
                        height: compact ? 96 : 112,
                        progress: progress,
                      ),
                    ),
                    SizedBox(width: compact ? 16 : 24),
                    _Skeleton(
                      width: compact ? 100 : 124,
                      height: compact ? 100 : 124,
                      progress: progress,
                    ),
                  ],
                ),
                SizedBox(height: compact ? 12 : 18),
                _Skeleton(
                  width: double.infinity,
                  height: compact ? 70 : 84,
                  progress: progress,
                ),
                SizedBox(height: compact ? 8 : 10),
                _Skeleton(
                  width: double.infinity,
                  height: compact ? 70 : 84,
                  progress: progress,
                ),
                SizedBox(height: compact ? 10 : 16),
                Text(
                  context.strings.updatingWeather,
                  style: const TextStyle(
                    color: Color(0xFF1E3A8A),
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ],
            );
          },
        );

        if (!compact) return loadingContent;
        return SingleChildScrollView(
          key: const ValueKey('compact-loading-weather'),
          physics: const NeverScrollableScrollPhysics(),
          child: loadingContent,
        );
      },
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton({
    required this.width,
    required this.height,
    required this.progress,
  });

  final double width;
  final double height;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final offset = -1.8 + (progress * 3.6);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment(offset, 0),
          end: Alignment(offset + 1, 0),
          colors: const [
            Color(0xFFE2E8F0),
            Color(0xFFF8FAFC),
            Color(0xFFE2E8F0),
          ],
          stops: const [0.2, 0.5, 0.8],
        ),
      ),
    );
  }
}

class ExpandedOrIntrinsic extends StatelessWidget {
  const ExpandedOrIntrinsic({
    super.key,
    required this.expanded,
    required this.child,
  });

  final bool expanded;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      expanded ? Expanded(child: child) : child;
}

class FlexibleOrIntrinsic extends StatelessWidget {
  const FlexibleOrIntrinsic({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final hasBoundedSearchPanel = width <= 620 || width > 1040;

    return hasBoundedSearchPanel ? Expanded(child: child) : child;
  }
}

class _AutomaticWidgetSetting extends StatefulWidget {
  const _AutomaticWidgetSetting();
  @override
  State<_AutomaticWidgetSetting> createState() =>
      _AutomaticWidgetSettingState();
}

class _AutomaticWidgetSettingState extends State<_AutomaticWidgetSetting> {
  static const channel = MethodChannel('weatherapp/widget');
  bool? enabled;
  @override
  void initState() {
    super.initState();
    sync(null);
  }

  Future<void> sync(bool? value) async {
    try {
      final result = await channel.invokeMethod<bool>('automatic', value);
      if (mounted) setState(() => enabled = result);
    } on MissingPluginException {
      return;
    } on PlatformException {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.strings.settingsSaveFailed)),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    if (enabled == null) return const SizedBox.shrink();
    return Card(
      child: SwitchListTile(
        value: enabled!,
        onChanged: sync,
        title: Text(s.text('Widget automatico', 'Automatic widget updates')),
        subtitle: Text(
          s.text(
            'Con il widget sulla Home, Android invia a Open-Meteo le coordinate salvate dell’ultima città circa ogni ora, anche ad app chiusa. Nessun GPS in background.',
            'With a Home screen widget, Android sends the last city’s saved coordinates to Open-Meteo about hourly, even with the app closed. No background GPS.',
          ),
        ),
      ),
    );
  }
}
