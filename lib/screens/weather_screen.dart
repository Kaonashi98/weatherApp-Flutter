import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_strings.dart';
import '../models/weather_models.dart';
import '../services/app_language_store.dart';
import '../services/favorite_cities_store.dart';
import '../services/recent_cities_store.dart';
import '../services/weather_service.dart';
import '../widgets/weather_scene.dart';

enum _SearchHeader { complete, titleOnly, none }

class WeatherScreen extends StatefulWidget {
  const WeatherScreen({
    super.key,
    this.recentCitiesRepository,
    this.weatherService,
    this.favoriteCitiesRepository,
    required this.languageMode,
    required this.onLanguageChanged,
    this.now,
    this.refreshTtl = const Duration(minutes: 15),
  });

  final RecentCitiesRepository? recentCitiesRepository;
  final WeatherService? weatherService;
  final FavoriteCitiesRepository? favoriteCitiesRepository;
  final AppLanguageMode languageMode;
  final ValueChanged<AppLanguageMode> onLanguageChanged;
  final DateTime Function()? now;
  final Duration refreshTtl;

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  static const _destructiveActionColor = Color(0xFFB42318);

  late final WeatherService _weatherService;
  final TextEditingController _cityController = TextEditingController();
  final FocusNode _cityFocusNode = FocusNode();
  late final RecentCitiesRepository _recentCitiesRepository;
  late final FavoriteCitiesRepository _favoriteCitiesRepository;

  WeatherViewModel? _weather;
  List<SavedLocation> _recentCities = [];
  List<SavedLocation> _favoriteCities = [];
  List<CitySuggestion> _suggestions = [];
  CitySuggestion? _selectedSuggestion;
  Timer? _suggestionTimer;
  Timer? _clockTimer;
  Timer? _refreshTimer;
  AppLifecycleListener? _lifecycleListener;
  bool _ownsWeatherService = false;
  bool _isLoading = false;
  bool _isSuggesting = false;
  bool _showSuggestions = false;
  bool _isWeatherPanelOpen = false;
  final ValueNotifier<bool> _isWeatherPanelScrolling = ValueNotifier(false);
  String _errorMessage = '';
  int _weatherRequestId = 0;
  String? _activeLanguageCode;
  int _savedLocationsRefreshId = 0;
  late final DateTime Function() _now;
  final ValueNotifier<WeatherViewModel?> _liveWeather = ValueNotifier(null);
  DateTime? _weatherFetchedAt;
  Future<void>? _refreshFuture;
  bool _isWeatherDataStale = false;

  @override
  void initState() {
    super.initState();
    _recentCitiesRepository =
        widget.recentCitiesRepository ?? RecentCitiesStore();
    _favoriteCitiesRepository =
        widget.favoriteCitiesRepository ?? FavoriteCitiesStore();
    _ownsWeatherService = widget.weatherService == null;
    _weatherService = widget.weatherService ?? WeatherService();
    _now = widget.now ?? DateTime.now;
    _lifecycleListener = AppLifecycleListener(
      onStateChange: _handleLifecycleChange,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final languageCode = context.strings.languageCode;
    if (_activeLanguageCode == languageCode) return;
    _activeLanguageCode = languageCode;
    _weatherService.setLanguageCode(languageCode);
    final refreshId = ++_savedLocationsRefreshId;
    unawaited(_loadSavedLocations(languageCode, refreshId));
  }

  @override
  void dispose() {
    _cityController.dispose();
    _cityFocusNode.dispose();
    _isWeatherPanelScrolling.dispose();
    _liveWeather.dispose();
    _suggestionTimer?.cancel();
    _clockTimer?.cancel();
    _refreshTimer?.cancel();
    _lifecycleListener?.dispose();
    if (_ownsWeatherService) _weatherService.dispose();
    super.dispose();
  }

  /// L'orologio aggiorna ora locale e sfondo ogni secondo: fuori schermo
  /// consumerebbe batteria senza che nessuno veda il risultato.
  void _handleLifecycleChange(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_weather != null) {
        _startClock();
        unawaited(_refreshWeatherIfStale());
      }
      return;
    }
    _clockTimer?.cancel();
    _refreshTimer?.cancel();
  }

  Future<void> _getWeather() async {
    final city = _cityController.text.trim();

    if (city.isEmpty) {
      _showValidation(context.strings.enterCity);
      return;
    }

    if (city.length < 4) {
      _showValidation(context.strings.cityTooShort);
      return;
    }

    _cityFocusNode.unfocus();
    _suggestionTimer?.cancel();
    _clockTimer?.cancel();
    _refreshTimer?.cancel();
    final requestId = ++_weatherRequestId;
    setState(() {
      _isLoading = true;
      _isSuggesting = false;
      _showSuggestions = false;
      _isWeatherPanelOpen = true;
      _errorMessage = '';
    });

    try {
      final selected = _selectedSuggestion?.label == city
          ? _selectedSuggestion
          : null;
      final data = selected == null
          ? await _weatherService.getWeather(city)
          : await _weatherService.getWeatherForSuggestion(selected);
      if (!mounted || requestId != _weatherRequestId) return;
      setState(() {
        _weather = data;
        _isLoading = false;
        _isWeatherPanelOpen = true;
        _weatherFetchedAt = _now();
        _isWeatherDataStale = false;
      });
      _liveWeather.value = data;
      unawaited(_rememberCity(data));
      _startClock();
      _scheduleRefresh();
    } catch (error) {
      if (!mounted || requestId != _weatherRequestId) return;
      final message = _weatherErrorMessage(error);
      if (error is WeatherConnectionException) {
        _resetSearchPanel(errorMessage: message);
        return;
      }

      setState(() {
        _weather = null;
        _isLoading = false;
        _isWeatherPanelOpen = false;
        _isWeatherDataStale = false;
        _errorMessage = message;
      });
      _clockTimer?.cancel();
      _refreshTimer?.cancel();
      _liveWeather.value = null;
      _weatherFetchedAt = null;
    }
  }

  String _weatherErrorMessage(Object error) {
    if (error is WeatherNotFoundException) return context.strings.cityNotFound;
    if (error is WeatherTimeoutException)
      return context.strings.requestTimedOut;
    if (error is WeatherConnectionException)
      return context.strings.noConnection;
    if (error is WeatherServiceException) {
      return context.strings.serviceUnavailable;
    }
    return context.strings.unexpectedError;
  }

  void _showValidation(String message) {
    setState(() {
      _suggestions = [];
      _showSuggestions = false;
      _isSuggesting = false;
      _weather = null;
      _isWeatherPanelOpen = false;
      _isLoading = false;
      _isWeatherDataStale = false;
      _errorMessage = message;
    });
    _clockTimer?.cancel();
    _refreshTimer?.cancel();
    _liveWeather.value = null;
    _weatherFetchedAt = null;
  }

  void _onCityChanged(String value) {
    _weatherRequestId++;
    _selectedSuggestion = null;
    setState(() {
      _errorMessage = '';
      _weather = null;
      _isWeatherPanelOpen = false;
      _isLoading = false;
      _isWeatherDataStale = false;
    });
    _liveWeather.value = null;
    _refreshTimer?.cancel();
    _queueSuggestions(value);
  }

  void _dismissKeyboard() {
    _suggestionTimer?.cancel();
    _cityFocusNode.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_showSuggestions && !_isSuggesting) return;
    setState(() {
      _showSuggestions = false;
      _isSuggesting = false;
    });
  }

  void _clearCityInput() {
    _weatherRequestId++;
    _suggestionTimer?.cancel();
    _cityController.clear();
    setState(() {
      _selectedSuggestion = null;
      _suggestions = [];
      _showSuggestions = false;
      _isSuggesting = false;
      _errorMessage = '';
      _weather = null;
      _isWeatherPanelOpen = false;
      _isLoading = false;
      _isWeatherDataStale = false;
    });
    _liveWeather.value = null;
    _refreshTimer?.cancel();
  }

  void _queueSuggestions(String value) {
    _suggestionTimer?.cancel();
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
        if (!mounted) return;
        if (_normalize(_cityController.text) == _normalize(query)) {
          setState(() {
            _suggestions = suggestions;
            _showSuggestions = suggestions.isNotEmpty;
            _isSuggesting = false;
          });
        }
      } catch (error) {
        if (!mounted || _normalize(_cityController.text) != _normalize(query)) {
          return;
        }
        if (error is WeatherConnectionException) {
          _resetSearchPanel(errorMessage: context.strings.noConnection);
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

  void _selectSuggestion(CitySuggestion suggestion) {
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
    if (location.latitude == null || location.longitude == null) {
      _quickSearch(location.label);
      return;
    }
    _selectedSuggestion = CitySuggestion(
      id: location.stableKey,
      sourceId: location.sourceId,
      name: location.name,
      country: location.country,
      admin1: location.admin1,
      admin2: location.admin2,
      countryCode: location.countryCode,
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
    final recentFuture = _loadAndLocalizeRecent(languageCode);
    final favoritesFuture = _loadAndLocalizeFavorites(languageCode);
    final recent = await recentFuture;
    if (recent != null &&
        mounted &&
        refreshId == _savedLocationsRefreshId &&
        _activeLanguageCode == languageCode) {
      setState(() => _recentCities = recent);
      unawaited(_persistRecentLocations(recent));
    }
    final favorites = await favoritesFuture;
    if (favorites != null &&
        mounted &&
        refreshId == _savedLocationsRefreshId &&
        _activeLanguageCode == languageCode) {
      setState(() => _favoriteCities = favorites);
      unawaited(_persistFavoriteLocations(favorites));
    }
  }

  Future<List<SavedLocation>?> _loadAndLocalizeRecent(
    String languageCode,
  ) async {
    try {
      return _localizeLocations(
        await _recentCitiesRepository.load(),
        languageCode,
      );
    } catch (_) {
      return null;
    }
  }

  Future<List<SavedLocation>?> _loadAndLocalizeFavorites(
    String languageCode,
  ) async {
    try {
      return _localizeLocations(
        await _favoriteCitiesRepository.load(),
        languageCode,
      );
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

    try {
      final updated = await _recentCitiesRepository.remember(
        weather.savedLocation,
      );
      if (mounted) setState(() => _recentCities = updated);
    } catch (_) {
      // Mantiene utilizzabile l'app anche se il dispositivo rifiuta il salvataggio.
    }
  }

  Future<void> _clearRecentCities() async {
    setState(() => _recentCities = []);
    try {
      await _recentCitiesRepository.clear();
    } catch (_) {
      // La ricerca meteo continua a funzionare anche senza memoria locale.
    }
  }

  bool _isFavorite(SavedLocation city) {
    return _favoriteCities.any((value) => value.stableKey == city.stableKey);
  }

  Future<void> _toggleFavorite(WeatherViewModel weather) async {
    final location = weather.savedLocation;
    if (location.label.trim().isEmpty) return;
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
      if (mounted) setState(() => _favoriteCities = updated);
    } catch (_) {
      if (!mounted) return;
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

  Future<List<SavedLocation>> _localizeLocations(
    List<SavedLocation> locations,
    String languageCode,
  ) async {
    return Future.wait(
      locations.map((location) async {
        if (location.languageCode == languageCode &&
            location.sourceId != null) {
          return location;
        }
        try {
          return await _weatherService.localizeSavedLocation(location);
        } catch (_) {
          return location;
        }
      }),
    );
  }

  void _showSearchPanel() {
    _resetSearchPanel();
  }

  void _resetSearchPanel({String errorMessage = ''}) {
    _weatherRequestId++;
    _suggestionTimer?.cancel();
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
      _errorMessage = errorMessage;
      _isWeatherDataStale = false;
    });
    _liveWeather.value = null;
    _weatherFetchedAt = null;
    _refreshTimer?.cancel();
    _isWeatherPanelScrolling.value = false;
  }

  void _startClock() {
    _clockTimer?.cancel();
    final current = _weather;
    if (current == null) return;
    _liveWeather.value = _weatherService.refreshLiveFields(current);
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _weather == null) return;
      final updated = _weatherService.refreshLiveFields(
        _liveWeather.value ?? _weather!,
      );
      _liveWeather.value = updated;
      if (updated.hourlyForecast.length != _weather!.hourlyForecast.length) {
        setState(() => _weather = updated);
      }
    });
  }

  void _scheduleRefresh() {
    _refreshTimer?.cancel();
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

  Future<void> _refreshWeatherIfStale({bool force = false}) {
    final weather = _weather;
    final fetchedAt = _weatherFetchedAt;
    if (weather == null || _isLoading) return Future.value();
    if (!force &&
        fetchedAt != null &&
        _now().difference(fetchedAt) < widget.refreshTtl) {
      _scheduleRefresh();
      return Future.value();
    }
    return _refreshFuture ??= _performAutomaticRefresh(
      weather,
    ).whenComplete(() => _refreshFuture = null);
  }

  Future<void> _performAutomaticRefresh(WeatherViewModel previous) async {
    final requestId = ++_weatherRequestId;
    try {
      final updated = await _weatherService.getWeatherForSavedLocation(
        previous.savedLocation,
      );
      if (!mounted || requestId != _weatherRequestId || _weather == null) {
        return;
      }
      setState(() {
        _weather = updated;
        _weatherFetchedAt = _now();
        _isWeatherDataStale = false;
      });
      _liveWeather.value = updated;
      _startClock();
      _scheduleRefresh();
    } catch (_) {
      if (!mounted || requestId != _weatherRequestId || _weather == null) {
        return;
      }
      setState(() => _isWeatherDataStale = true);
      _refreshTimer?.cancel();
      _refreshTimer = Timer(const Duration(minutes: 2), () {
        unawaited(_refreshWeatherIfStale(force: true));
      });
    }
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
                      label: 'MET Norway',
                      url: 'https://docs.api.met.no/doc/License.html',
                    ),
                    const _ExternalLink(
                      label: 'GeoNames',
                      url: 'https://www.geonames.org/',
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
    final selected = await showModalBottomSheet<AppLanguageMode>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.settings,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                strings.language,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 4),
              Text(strings.languageDescription),
              const SizedBox(height: 10),
              RadioGroup<AppLanguageMode>(
                groupValue: widget.languageMode,
                onChanged: (value) {
                  if (value != null) Navigator.of(context).pop(value);
                },
                child: Column(
                  children: [
                    RadioListTile<AppLanguageMode>(
                      value: AppLanguageMode.system,
                      title: Text(strings.systemLanguage),
                      subtitle: Text(strings.systemLanguageDescription),
                    ),
                    RadioListTile<AppLanguageMode>(
                      value: AppLanguageMode.italian,
                      title: Text(strings.italian),
                    ),
                    RadioListTile<AppLanguageMode>(
                      value: AppLanguageMode.english,
                      title: Text(strings.english),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || selected == widget.languageMode) return;
    _resetSearchPanel();
    widget.onLanguageChanged(selected);
  }

  @override
  Widget build(BuildContext context) {
    final weather = _weather;
    final sceneTheme = weather?.theme ?? WeatherTheme.standard;
    final orbTop = weather == null
        ? 0.07
        : _weatherService.solarOrbTop(weather);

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
                  return ValueListenableBuilder<bool>(
                    valueListenable: _isWeatherPanelScrolling,
                    child: RepaintBoundary(
                      key: const ValueKey('weather-scene-repaint-boundary'),
                      child: WeatherScene(
                        theme: displayed?.theme ?? sceneTheme,
                        orbTop: displayed == null
                            ? orbTop
                            : _weatherService.solarOrbTop(displayed),
                        isDaylight: displayed?.isDaylight,
                        cloudCover: displayed?.cloudCover ?? 0,
                      ),
                    ),
                    builder: (context, isScrolling, scene) =>
                        TickerMode(enabled: !isScrolling, child: scene!),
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
                  final keyboardVisible = _isSoftwareKeyboardVisible(context);
                  final isMobileOverlay = isMobile && _isWeatherPanelOpen;
                  final showMobileChrome =
                      !isMobileOverlay && !(isMobile && keyboardVisible);
                  final shellWidth = isDesktop ? 1240.0 : 780.0;
                  final availableWidth = math.max(1.0, viewport.maxWidth - 20);
                  final shellHeight = isDesktop
                      ? math.max(1.0, math.min(780.0, viewport.maxHeight - 28))
                      : isTablet
                      ? null
                      : math.max(1.0, viewport.maxHeight - 20);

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
                            blurSigma: 22,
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
                                                  .withValues(alpha: .72),
                                              minimumSize: const Size(48, 48),
                                              side: BorderSide(
                                                color: Colors.white.withValues(
                                                  alpha: .72,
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
                                            0xD91E3A8A,
                                          ),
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
          final header = Offstage(
            offstage: keyboardVisible || headerDetail == _SearchHeader.none,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Kicker(strings.search),
                const SizedBox(height: 8),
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
                  const SizedBox(height: 10),
                  Text(
                    strings.searchSubtitle,
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.46,
                      color: Color(0xFF667085),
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
                Row(
                  children: [
                    Expanded(child: _Kicker(strings.recent)),
                    TextButton.icon(
                      onPressed: _clearRecentCities,
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: Text(strings.clear),
                      style: TextButton.styleFrom(
                        foregroundColor: _destructiveActionColor,
                        visualDensity: VisualDensity.compact,
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                _recentCityChips(),
                const SizedBox(height: 16),
              ],
              if (_favoriteCities.isNotEmpty) ...[
                _Kicker(strings.favorites),
                const SizedBox(height: 7),
                _favoriteCityChips(),
                const SizedBox(height: 16),
              ],
              _Kicker(strings.suggestedCities),
              const SizedBox(height: 7),
              _cityChips(strings.quickCities),
            ],
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header,
              SizedBox(height: headerVisible ? 14 : 0),
              SizedBox(
                height: keyboardVisible ? panelConstraints.maxHeight : null,
                child: _searchBox(),
              ),
              if (_errorMessage.isNotEmpty) ...[
                const SizedBox(height: 12),
                _Notice(message: _errorMessage),
              ],
              if (!keyboardVisible) ...[
                const SizedBox(height: 16),
                FlexibleOrIntrinsic(
                  child: SingleChildScrollView(
                    key: const ValueKey('suggested-cities-scroll'),
                    child: cityLists,
                  ),
                ),
              ],
            ],
          );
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

  Widget _recentCityChips() {
    return SizedBox(
      key: const ValueKey('recent-cities-strip'),
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _recentCities.length,
        separatorBuilder: (_, _) => const SizedBox(width: 7),
        itemBuilder: (context, index) {
          final city = _recentCities[index];
          return ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: _savedCityChip(city),
          );
        },
      ),
    );
  }

  Widget _favoriteCityChips() {
    return SizedBox(
      key: const ValueKey('favorite-cities-strip'),
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _favoriteCities.length,
        separatorBuilder: (_, _) => const SizedBox(width: 7),
        itemBuilder: (context, index) {
          final city = _favoriteCities[index];
          return ActionChip(
            avatar: const Icon(Icons.star_rounded, size: 17),
            label: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 230),
              child: Text(
                city.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            onPressed: () => _openSavedLocation(city),
            backgroundColor: const Color(0xFFFFF3C4),
            side: const BorderSide(color: Color(0xFFF4C542)),
            labelStyle: const TextStyle(
              color: Color(0xFF6B4F00),
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
            visualDensity: VisualDensity.compact,
          );
        },
      ),
    );
  }

  Widget _cityChips(List<String> cities) {
    return Wrap(
      spacing: _errorMessage.isNotEmpty ? 6 : 7,
      runSpacing: _errorMessage.isNotEmpty ? 6 : 7,
      children: cities.map(_cityChip).toList(),
    );
  }

  Widget _savedCityChip(SavedLocation city) {
    final selected = _normalize(_cityController.text) == _normalize(city.label);
    return ChoiceChip(
      label: Text(city.label, maxLines: 1, overflow: TextOverflow.ellipsis),
      selected: selected,
      onSelected: (_) => _openSavedLocation(city),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w900,
        color: selected ? const Color(0xFF0F172A) : const Color(0xFF1D4ED8),
      ),
      selectedColor: const Color(0xFFDBEAFE),
      backgroundColor: const Color(0xFFE0ECFF),
      side: selected
          ? const BorderSide(color: Color(0xFF0F172A), width: 2)
          : BorderSide.none,
      shape: const StadiumBorder(),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _cityChip(String city, {bool ellipsis = false}) {
    final selected =
        _normalize(_cityController.text) == _normalize(city) ||
        _normalize(_cityController.text.split(',').first) == _normalize(city);
    return ChoiceChip(
      label: Text(
        city,
        maxLines: 1,
        overflow: ellipsis ? TextOverflow.ellipsis : TextOverflow.clip,
      ),
      selected: selected,
      onSelected: (_) => _quickSearch(city),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w900,
        color: selected ? const Color(0xFF0F172A) : const Color(0xFF1D4ED8),
      ),
      selectedColor: const Color(0xFFDBEAFE),
      backgroundColor: const Color(0xFFE0ECFF),
      side: selected
          ? const BorderSide(color: Color(0xFF0F172A), width: 2)
          : BorderSide.none,
      shape: const StadiumBorder(),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _searchBox() {
    final keyboardVisible = _isSoftwareKeyboardVisible(context);
    final controls = _searchControls(keyboardVisible: keyboardVisible);

    return LayoutBuilder(
      builder: (context, constraints) {
        final controlsHeight = keyboardVisible && constraints.hasBoundedHeight
            ? (constraints.maxHeight - 43).clamp(0.0, double.infinity)
            : null;

        return Column(
          key: const ValueKey('search-box'),
          mainAxisSize: keyboardVisible ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 36,
              child: Row(
                children: [
                  Expanded(child: _Kicker(context.strings.city)),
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
            const SizedBox(height: 7),
            SizedBox(height: controlsHeight, child: controls),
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
              const SizedBox(height: 10),
              Flexible(
                fit: keyboardVisible && showSuggestions
                    ? FlexFit.tight
                    : FlexFit.loose,
                child: actionArea,
              ),
            ],
          );
        }

        if (showSuggestions) {
          return Column(
            children: [input, const SizedBox(height: 10), actionArea],
          );
        }

        return Row(
          children: [
            Expanded(child: input),
            const SizedBox(width: 10),
            button,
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
          fillColor: Colors.white.withValues(alpha: .88),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0x1F0F172A)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0x1F0F172A)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xAA2563EB)),
          ),
        ),
      ),
    );
  }

  Widget _suggestionsBox() {
    final keyboardVisible = _isSoftwareKeyboardVisible(context);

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
                maxHeight: keyboardVisible ? double.infinity : 210,
              ),
              child: ListView.builder(
                key: const ValueKey('suggestions-list'),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.manual,
                shrinkWrap: true,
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
    );
  }

  Widget _weatherPanel({required bool isDesktop, required bool isOverlay}) {
    return _WeatherPanelShell(
      isOverlay: isOverlay,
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
                isDataStale: _isWeatherDataStale,
                isDesktop: isDesktop,
                onBack: isOverlay ? _showSearchPanel : null,
                isFavorite: _isFavorite(_weather!.savedLocation),
                onToggleFavorite: () => _toggleFavorite(_weather!),
                onScrollActivityChanged: (isScrolling) {
                  _isWeatherPanelScrolling.value = isScrolling;
                },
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
    required this.isDesktop,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onScrollActivityChanged,
    this.onBack,
  });

  final WeatherViewModel weather;
  final ValueListenable<WeatherViewModel?> liveWeather;
  final bool isDataStale;
  final bool isDesktop;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final ValueChanged<bool> onScrollActivityChanged;
  final VoidCallback? onBack;

  @override
  State<_WeatherCard> createState() => _WeatherCardState();
}

class _WeatherCardState extends State<_WeatherCard> {
  final ScrollController _currentScrollController = ScrollController();
  final ScrollController _forecastScrollController = ScrollController();
  _WeatherCardView _selectedView = _WeatherCardView.current;

  bool get _hasForecast =>
      widget.weather.hourlyForecast.isNotEmpty ||
      widget.weather.dailyForecast.isNotEmpty;

  @override
  void didUpdateWidget(covariant _WeatherCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.weather.locationLabel != widget.weather.locationLabel) {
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
    setState(() => _selectedView = view);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _resetScroll(
        view == _WeatherCardView.current
            ? _currentScrollController
            : _forecastScrollController,
      );
    });
  }

  void _resetScroll(ScrollController controller) {
    if (controller.hasClients) controller.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final weather = widget.weather;
    final isMobile = !widget.isDesktop;
    final conditionBadge = Container(
      constraints: const BoxConstraints(minHeight: 34),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFE0F2FE),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: .55)),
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
    final headerActions = <Widget>[
      if (widget.onBack != null) ...[
        const SizedBox(width: 10),
        _BackToSearchButton(onPressed: widget.onBack!),
      ],
      const SizedBox(width: 6),
      favoriteButton,
      if (widget.isDesktop) ...[const SizedBox(width: 18), conditionBadge],
    ];
    final usesLargeText = MediaQuery.textScalerOf(context).scale(14) > 18.2;
    final header = widget.isDesktop
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Kicker(context.strings.location),
                    const SizedBox(height: 6),
                    locationTitle,
                  ],
                ),
              ),
              ...headerActions,
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (usesLargeText) ...[
                _Kicker(context.strings.location),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (widget.onBack != null)
                        _BackToSearchButton(onPressed: widget.onBack!),
                      favoriteButton,
                    ],
                  ),
                ),
              ] else
                Row(
                  children: [
                    Expanded(child: _Kicker(context.strings.location)),
                    ...headerActions,
                  ],
                ),
              const SizedBox(height: 10),
              locationTitle,
            ],
          );

    final currentContent = Column(
      key: const ValueKey('current-weather-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isMobile) ...[
          Align(alignment: Alignment.centerLeft, child: conditionBadge),
          const SizedBox(height: 12),
        ],
        _TemperatureSummary(
          weather: weather,
          liveWeather: widget.liveWeather,
          isDesktop: widget.isDesktop,
        ),
        SizedBox(height: widget.isDesktop ? 14 : 10),
        _DetailsList(
          weather: weather,
          liveWeather: widget.liveWeather,
          isMobile: isMobile,
        ),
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
        if (weather.hourlyForecast.isNotEmpty)
          _HourlyForecastSection(forecast: weather.hourlyForecast),
        if (weather.hourlyForecast.isNotEmpty &&
            weather.dailyForecast.isNotEmpty)
          const SizedBox(height: 18),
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
        final scrollableBody = constraints.hasBoundedHeight
            ? Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    if (notification.depth != 0) return false;
                    if (notification is ScrollStartNotification) {
                      widget.onScrollActivityChanged(true);
                    } else if (notification is ScrollEndNotification) {
                      widget.onScrollActivityChanged(false);
                    }
                    return false;
                  },
                  child: SingleChildScrollView(
                    key: ValueKey(_selectedView),
                    controller: selectedController,
                    child: body,
                  ),
                ),
              )
            : body;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: constraints.hasBoundedHeight
              ? MainAxisSize.max
              : MainAxisSize.min,
          children: [
            header,
            SizedBox(height: widget.isDesktop ? 18 : 12),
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
      },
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
        style: ButtonStyle(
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
        Text(
          context.strings.astronomy,
          style: const TextStyle(
            color: Color(0xFF475467),
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        const _ExternalLink(
          label: 'MET Norway',
          url: 'https://www.met.no/',
          compact: true,
        ),
      ],
    );
  }
}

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
                  text: '\u00b0C',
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
                border: Border.all(color: Colors.white.withValues(alpha: .55)),
                color: Colors.white.withValues(alpha: .42),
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
        color: Colors.white.withValues(alpha: .42),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: .4)),
      ),
      child: content,
    );
  }
}

class _HourlyForecastSection extends StatelessWidget {
  const _HourlyForecastSection({required this.forecast});

  final List<HourlyForecast> forecast;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Kicker(context.strings.next24Hours),
        const SizedBox(height: 10),
        SizedBox(
          key: const ValueKey('hourly-forecast'),
          height: 154 * textScale,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: math.min(24, forecast.length),
            separatorBuilder: (_, _) => const SizedBox(width: 9),
            itemBuilder: (context, index) {
              final item = forecast[index];
              return Container(
                width: 105,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: index == 0
                      ? const Color(0xDDE0F2FE)
                      : Colors.white.withValues(alpha: .42),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: index == 0
                        ? const Color(0xFF7DD3FC)
                        : Colors.white.withValues(alpha: .45),
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      item.timeLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF334155),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Semantics(
                      label: item.description,
                      image: true,
                      child: Image.asset(
                        item.iconUrl,
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.cloud_outlined,
                          size: 38,
                          color: Color(0xFF2563EB),
                        ),
                      ),
                    ),
                    Text(
                      '${item.temperature}°',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const Spacer(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.water_drop_rounded,
                          size: 14,
                          color: Color(0xFF0284C7),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${item.precipitationProbability}%',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0369A1),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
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
        _Kicker(context.strings.next7Days),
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
    final eventDescription = item.eventDescription;
    final eventProbability = item.eventProbability;
    final borderRadius = BorderRadius.circular(18);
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
                  blurRadius: _isPressed ? 12 : 9,
                  offset: const Offset(0, 3),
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
                      top: Radius.circular(17),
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
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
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
                      ),
                      Semantics(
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
                      const SizedBox(width: 6),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Semantics(
                            label: eventDescription == null
                                ? context.strings.maximumPrecipitationChance(
                                    item.precipitationProbability,
                                  )
                                : context.strings.possibleEvent(
                                    eventDescription,
                                    eventProbability ??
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
                                      eventDescription == null
                                          ? 'max ${item.precipitationProbability}%'
                                          : '${_compactDailyEventLabel(context, eventDescription)} · '
                                                '${eventProbability ?? item.precipitationProbability}%',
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
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${item.minimumTemperature}°',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFD8EEFF),
                                ),
                              ),
                              const SizedBox(width: 7),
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
                    ],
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
    final eventDescription = period.eventDescription;
    final conditionLabel = eventDescription == null
        ? period.description
        : '${period.description} · ${context.strings.chanceOf} ${eventDescription.toLowerCase()}';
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

Future<void> _showDailyForecastDetails(
  BuildContext context, {
  required DailyForecast item,
  required String locationLabel,
}) async {
  await Navigator.of(context).push<void>(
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

class _DailyForecastDetailsPage extends StatelessWidget {
  const _DailyForecastDetailsPage({
    required this.item,
    required this.locationLabel,
  });

  final DailyForecast item;
  final String locationLabel;

  @override
  Widget build(BuildContext context) {
    const palette = _DailyDetailsPalette.universal;
    final humidity = _averageValue(
      item.hourlyForecast.map((forecast) => forecast.humidity),
    );
    final cloudCover = _averageValue(
      item.hourlyForecast.map((forecast) => forecast.cloudCover),
    );
    final precipitationDetails = <String>[
      if ((item.rainAmount ?? 0) > 0)
        '${context.strings.rain} ${_decimal(item.rainAmount)} mm',
      if ((item.showersAmount ?? 0) > 0)
        '${context.strings.showers} ${_decimal(item.showersAmount)} mm',
      if ((item.snowfallAmount ?? 0) > 0)
        '${context.strings.snow} ${_decimal(item.snowfallAmount)} cm',
    ].join(' · ');

    return Scaffold(
      key: const ValueKey('daily-details-page'),
      backgroundColor: palette.bottom,
      body: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            key: const ValueKey('daily-details-background'),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: const [0, .32, .68, 1],
                colors: [
                  palette.top,
                  palette.middle,
                  Color.lerp(palette.middle, palette.bottom, .45)!,
                  palette.bottom,
                ],
              ),
            ),
          ),
          const _DailyDetailsAtmosphere(palette: palette),
          SafeArea(
            child: ListView(
              key: const ValueKey('daily-details-scroll'),
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: _BackPillButton(
                    key: const ValueKey('daily-details-back'),
                    label: context.strings.back,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(height: 18),
                _Kicker(context.strings.dailyDetails),
                const SizedBox(height: 5),
                Text(
                  '${item.dayLabel}, ${item.dateLabel}',
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  locationLabel,
                  key: const ValueKey('daily-details-location'),
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 16),
                _DailyOverviewCard(item: item),
                const SizedBox(height: 18),
                _Kicker(context.strings.dayPeriods),
                const SizedBox(height: 9),
                _DailyPeriodsDetails(item: item),
                const SizedBox(height: 18),
                _Kicker(context.strings.allData),
                const SizedBox(height: 9),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 620 ? 4 : 2;
                    const spacing = 8.0;
                    final width =
                        (constraints.maxWidth - spacing * (columns - 1)) /
                        columns;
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
                              : '${_decimal(item.precipitationAmount)} mm',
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
                              : '${item.maximumWindSpeed} km/h',
                        ),
                        _DailyMetricTile(
                          width: width,
                          icon: Icons.storm_rounded,
                          accentColor: const Color(0xFF4F46E5),
                          tintColor: const Color(0xFFEEF2FF),
                          label: context.strings.maximumGusts,
                          value: item.maximumWindGust == null
                              ? context.strings.notAvailable
                              : '${item.maximumWindGust} km/h',
                        ),
                        _DailyMetricTile(
                          width: width,
                          icon: Icons.wb_sunny_rounded,
                          accentColor: const Color(0xFFD97706),
                          tintColor: const Color(0xFFFFF8DE),
                          label: context.strings.maximumUv,
                          value: item.uvIndex == null
                              ? context.strings.notAvailable
                              : _decimal(item.uvIndex),
                        ),
                        _DailyMetricTile(
                          width: width,
                          icon: Icons.light_mode_rounded,
                          accentColor: const Color(0xFFC2410C),
                          tintColor: const Color(0xFFFFF1E6),
                          label: context.strings.sunriseSunset,
                          value:
                              '${item.sunriseLabel ?? '--:--'} · '
                              '${item.sunsetLabel ?? '--:--'}',
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 20),
                _Kicker(context.strings.hourlyForecast),
                const SizedBox(height: 4),
                Text(
                  item.dayLabel == context.strings.today
                      ? context.strings.fromNextHour
                      : context.strings.fromMidnight,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 9),
                if (item.hourlyForecast.isEmpty)
                  const _DetailsUnavailableNotice()
                else
                  for (
                    var index = 0;
                    index < item.hourlyForecast.length;
                    index++
                  ) ...[
                    _HourlyForecastDetailRow(
                      forecast: item.hourlyForecast[index],
                    ),
                    if (index < item.hourlyForecast.length - 1)
                      const SizedBox(height: 7),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyDetailsPalette {
  const _DailyDetailsPalette({
    required this.top,
    required this.middle,
    required this.bottom,
    required this.primaryGlow,
    required this.secondaryGlow,
    required this.warmGlow,
  });

  final Color top;
  final Color middle;
  final Color bottom;
  final Color primaryGlow;
  final Color secondaryGlow;
  final Color warmGlow;

  static const universal = _DailyDetailsPalette(
    top: Color(0xFFB9DFF7),
    middle: Color(0xFFDDF1FA),
    bottom: Color(0xFFF3F1FF),
    primaryGlow: Color(0xFF22D3EE),
    secondaryGlow: Color(0xFF818CF8),
    warmGlow: Color(0xFF60A5FA),
  );
}

class _DailyDetailsAtmosphere extends StatelessWidget {
  const _DailyDetailsAtmosphere({required this.palette});

  final _DailyDetailsPalette palette;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return ExcludeSemantics(
      child: IgnorePointer(
        child: Stack(
          key: const ValueKey('daily-details-atmosphere'),
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: math.min(350, size.height * .42),
              child: DecoratedBox(
                key: const ValueKey('daily-details-sky-band'),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      palette.top.withValues(alpha: .68),
                      palette.middle.withValues(alpha: .28),
                      Colors.transparent,
                    ],
                    stops: const [0, .58, 1],
                  ),
                ),
              ),
            ),
            Positioned(
              top: -size.width * .23,
              right: -size.width * .18,
              child: _AtmosphericGlow(
                size: size.width * .92,
                color: palette.warmGlow,
                opacity: .27,
              ),
            ),
            Positioned(
              top: -size.width * .34,
              left: -size.width * .36,
              child: _AtmosphericGlow(
                size: size.width * 1.05,
                color: palette.primaryGlow,
                opacity: .22,
              ),
            ),
            Positioned(
              top: size.height * .39,
              left: -size.width * .52,
              child: _AtmosphericGlow(
                size: size.width * 1.12,
                color: palette.secondaryGlow,
                opacity: .18,
              ),
            ),
            const Positioned(
              top: 92,
              right: -138,
              child: _AtmosphericRing(size: 282, opacity: .20),
            ),
            const Positioned(
              left: -174,
              bottom: 76,
              child: _AtmosphericRing(size: 330, opacity: .12),
            ),
            Positioned(
              right: -size.width * .46,
              bottom: -size.width * .16,
              child: _AtmosphericGlow(
                size: size.width,
                color: palette.primaryGlow,
                opacity: .10,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AtmosphericGlow extends StatelessWidget {
  const _AtmosphericGlow({
    required this.size,
    required this.color,
    required this.opacity,
  });

  final double size;
  final Color color;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color.withValues(alpha: opacity),
            color.withValues(alpha: 0),
          ],
        ),
      ),
    );
  }
}

class _AtmosphericRing extends StatelessWidget {
  const _AtmosphericRing({required this.size, required this.opacity});

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: opacity),
          width: 1.4,
        ),
      ),
    );
  }
}

class _DailyOverviewCard extends StatelessWidget {
  const _DailyOverviewCard({required this.item});

  final DailyForecast item;

  @override
  Widget build(BuildContext context) {
    final eventDescription = item.eventDescription;
    final eventProbability = item.eventProbability;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .72),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white),
        boxShadow: const [
          BoxShadow(
            color: Color(0x140F172A),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Semantics(
            label: item.description,
            image: true,
            child: Image.asset(
              item.iconUrl,
              width: 70,
              height: 70,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Icon(
                Icons.cloud_outlined,
                size: 58,
                color: Color(0xFF2563EB),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.description,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      '${item.minimumTemperature}° / '
                      '${item.maximumTemperature}°',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.water_drop_rounded,
                          size: 16,
                          color: Color(0xFF0284C7),
                        ),
                        Text(
                          'max ${item.precipitationProbability}%',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0369A1),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (eventDescription != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7ED),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFFDBA74)),
                    ),
                    child: Text(
                      '${context.strings.possibleEventLabel}: '
                      '$eventDescription · '
                      '${eventProbability ?? item.precipitationProbability}%',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF9A3412),
                      ),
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

String _compactDailyEventLabel(BuildContext context, String description) {
  final normalized = description.toLowerCase();
  if (normalized.contains('temporale') || normalized.contains('thunderstorm')) {
    return context.strings.possibleThunderstorm;
  }
  if (normalized.contains('neve') ||
      normalized.contains('nevic') ||
      normalized.contains('snow')) {
    return context.strings.possibleSnow;
  }
  if (normalized.contains('rovesci') || normalized.contains('showers')) {
    return context.strings.possibleShowers;
  }
  if (normalized.contains('pioggia') ||
      normalized.contains('pioviggine') ||
      normalized.contains('rain') ||
      normalized.contains('drizzle')) {
    return context.strings.possibleRain;
  }
  return context.strings.possibleEventLabel;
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
    return Column(
      children: [
        for (var index = 0; index < periods.length; index++) ...[
          _DailyPeriodCard(period: periods[index]),
          if (index < periods.length - 1) const SizedBox(height: 8),
        ],
      ],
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
        constraints: const BoxConstraints(minHeight: 88),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              tintColor.withValues(alpha: .88),
              Colors.white.withValues(alpha: .60),
            ],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: accentColor.withValues(alpha: .38),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: accentColor.withValues(alpha: .10),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: .13),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: accentColor.withValues(alpha: .30),
                    ),
                  ),
                  child: Icon(icon, size: 14, color: accentColor),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF475569),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: Color(0xFF0F172A),
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 3),
              Text(
                subtitle!,
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HourlyForecastDetailRow extends StatelessWidget {
  const _HourlyForecastDetailRow({required this.forecast});

  final HourlyForecast forecast;

  @override
  Widget build(BuildContext context) {
    final hour = forecast.localDateTime.hour;
    final Color accentColor;
    final Color tintColor;
    if (hour < 6) {
      accentColor = const Color(0xFF4F46E5);
      tintColor = const Color(0xFFEEF2FF);
    } else if (hour < 12) {
      accentColor = const Color(0xFFD97706);
      tintColor = const Color(0xFFFFF8DE);
    } else if (hour < 18) {
      accentColor = const Color(0xFF0891B2);
      tintColor = const Color(0xFFECFEFF);
    } else {
      accentColor = const Color(0xFF7C3AED);
      tintColor = const Color(0xFFF5F3FF);
    }
    return Container(
      key: ValueKey('daily-hour-${forecast.localDateTime.toIso8601String()}'),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            tintColor.withValues(alpha: .90),
            Colors.white.withValues(alpha: .60),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accentColor.withValues(alpha: .36),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: .08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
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
                          '${forecast.precipitationAmount == null ? '' : ' · ${_decimal(forecast.precipitationAmount)} mm'}',
                    ),
                    if (forecast.humidity != null)
                      _HourlyDetailValue(
                        icon: Icons.water_rounded,
                        value: '${forecast.humidity}%',
                      ),
                    if (forecast.windSpeed != null)
                      _HourlyDetailValue(
                        icon: Icons.air_rounded,
                        value: '${forecast.windSpeed} km/h',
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
    final detailTiles = [
      _DetailTile(
        label: context.strings.humidity,
        value: '${weather.humidity}%',
        compact: isMobile,
      ),
      _DetailTile(
        label: context.strings.wind,
        value: '${weather.windSpeed} km/h',
        compact: isMobile,
      ),
      ValueListenableBuilder<WeatherViewModel?>(
        valueListenable: liveWeather,
        builder: (context, live, _) => _DetailTile(
          label: context.strings.localTime,
          value: (live ?? weather).localDateTime,
          compact: isMobile,
          smallValue: true,
        ),
      ),
      _DetailTile(
        label: context.strings.sunrise,
        value: weather.sunRiseLabel,
        compact: isMobile,
      ),
      _DetailTile(
        label: context.strings.sunset,
        value: weather.sunSetLabel,
        compact: isMobile,
      ),
      _DetailTile(
        label: context.strings.moonrise,
        value: weather.moonRiseLabel,
        compact: isMobile,
      ),
      _DetailTile(
        label: context.strings.moonset,
        value: weather.moonSetLabel,
        compact: isMobile,
      ),
      _DetailTile(
        label: context.strings.weatherUpdated,
        value: weather.updatedAtLabel,
        compact: isMobile,
        smallValue: true,
        centered: isMobile,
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
        final columns = constraints.maxWidth >= 680 ? 4 : 2;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: columns == 2 ? 2.25 : 1.48,
          children: detailTiles,
        );
      },
    );
  }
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
        border: Border.all(color: Colors.white.withValues(alpha: .62)),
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
                  color: const Color(0xFF0F172A).withValues(alpha: .18),
                  blurRadius: 50,
                  offset: const Offset(0, 18),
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
      radius: 24,
      padding: EdgeInsets.all(compact ? 18 : 24),
      fills: const [Color(0x7AFFFFFF), Color(0x5CFFFFFF)],
      shadow: false,
      child: child,
    );
  }
}

class _WeatherPanelShell extends StatelessWidget {
  const _WeatherPanelShell({required this.child, required this.isOverlay});

  final Widget child;
  final bool isOverlay;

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
      radius: isOverlay ? 22 : 24,
      padding: EdgeInsets.all(isOverlay ? 18 : 24),
      fills: isOverlay
          ? const [Color(0x85FFFFFF), Color(0x68FFFFFF)]
          : const [Color(0x7AFFFFFF), Color(0x5CFFFFFF)],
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
          height: 44,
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
                    Text(
                      widget.label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        letterSpacing: .05,
                        color: Color(0xFF0F172A),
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

class _Kicker extends StatelessWidget {
  const _Kicker(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w900,
        letterSpacing: 1.2,
        color: Color(0xFF334155),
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
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Text(
        message,
        style: const TextStyle(
          color: Color(0xFF991B1B),
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _DetailTile extends StatelessWidget {
  const _DetailTile({
    required this.label,
    required this.value,
    this.compact = false,
    this.smallValue = false,
    this.centered = false,
  });

  final String label;
  final String value;
  final bool compact;
  final bool smallValue;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minHeight: compact ? 66 : 74),
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .38),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: .36)),
      ),
      child: Column(
        crossAxisAlignment: centered
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _Kicker(label),
          SizedBox(height: compact ? 8 : 9),
          Text(
            value,
            textAlign: centered ? TextAlign.center : TextAlign.left,
            maxLines: 2,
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
        _Kicker(context.strings.readyForSearch),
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
