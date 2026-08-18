import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/weather_models.dart';
import '../services/recent_cities_store.dart';
import '../services/weather_service.dart';
import '../widgets/weather_scene.dart';

enum _SearchHeader { complete, titleOnly, none }

class WeatherScreen extends StatefulWidget {
  const WeatherScreen({
    super.key,
    this.recentCitiesRepository,
    this.weatherService,
  });

  final RecentCitiesRepository? recentCitiesRepository;
  final WeatherService? weatherService;

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  static const _destructiveActionColor = Color(0xFFB42318);

  late final WeatherService _weatherService;
  final TextEditingController _cityController = TextEditingController();
  final FocusNode _cityFocusNode = FocusNode();
  late final RecentCitiesRepository _recentCitiesRepository;

  final List<String> _quickCities = const [
    'Roma',
    'Milano',
    'Londra',
    'Parigi',
    'Madrid',
    'Berlino',
    'Amsterdam',
    'Bruxelles',
    'Vienna',
    'Praga',
    'Atene',
    'Lisbona',
    'Dublino',
    'Oslo',
    'Stoccolma',
    'Copenaghen',
    'Helsinki',
    'Varsavia',
    'Zurigo',
    'New York',
    'Los Angeles',
    'Toronto',
    'Citt\u00e0 del Messico',
    'Buenos Aires',
    'Rio de Janeiro',
    'Tokyo',
    'Seoul',
    'Pechino',
    'Shanghai',
    'Hong Kong',
    'Singapore',
  ];

  WeatherViewModel? _weather;
  List<String> _recentCities = [];
  List<CitySuggestion> _suggestions = [];
  CitySuggestion? _selectedSuggestion;
  Timer? _suggestionTimer;
  Timer? _clockTimer;
  AppLifecycleListener? _lifecycleListener;
  bool _ownsWeatherService = false;
  bool _isLoading = false;
  bool _isSuggesting = false;
  bool _showSuggestions = false;
  bool _isWeatherPanelOpen = false;
  String _errorMessage = '';
  int _weatherRequestId = 0;

  @override
  void initState() {
    super.initState();
    _recentCitiesRepository =
        widget.recentCitiesRepository ?? RecentCitiesStore();
    _ownsWeatherService = widget.weatherService == null;
    _weatherService = widget.weatherService ?? WeatherService();
    _lifecycleListener = AppLifecycleListener(
      onStateChange: _handleLifecycleChange,
    );
    unawaited(_loadRecentCities());
  }

  @override
  void dispose() {
    _cityController.dispose();
    _cityFocusNode.dispose();
    _suggestionTimer?.cancel();
    _clockTimer?.cancel();
    _lifecycleListener?.dispose();
    if (_ownsWeatherService) _weatherService.dispose();
    super.dispose();
  }

  /// L'orologio aggiorna ora locale e sfondo ogni secondo: fuori schermo
  /// consumerebbe batteria senza che nessuno veda il risultato.
  void _handleLifecycleChange(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_weather != null) _startClock();
      return;
    }
    _clockTimer?.cancel();
  }

  Future<void> _getWeather() async {
    final city = _cityController.text.trim();

    if (city.isEmpty) {
      _showValidation('Inserisci il nome di una citt\u00e0.');
      return;
    }

    if (city.length < 4) {
      _showValidation(
        'Scrivi almeno 4 lettere, cos\u00ec evitiamo risultati casuali.',
      );
      return;
    }

    _cityFocusNode.unfocus();
    _suggestionTimer?.cancel();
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
      });
      unawaited(_rememberCity(data));
      _startClock();
    } catch (error) {
      if (!mounted || requestId != _weatherRequestId) return;
      final message = error is WeatherConnectionException
          ? 'Nessuna connessione. Collega il dispositivo a Internet per consultare il meteo.'
          : error is WeatherServiceException
          ? 'Il servizio meteo non \u00e8 disponibile. Riprova tra poco.'
          : 'Citt\u00e0 non trovata. Controlla il nome oppure prova con un nome pi\u00f9 specifico.';
      if (error is WeatherConnectionException) {
        _resetSearchPanel(errorMessage: message);
        return;
      }

      setState(() {
        _weather = null;
        _isLoading = false;
        _isWeatherPanelOpen = false;
        _errorMessage = message;
      });
      _clockTimer?.cancel();
    }
  }

  void _showValidation(String message) {
    setState(() {
      _suggestions = [];
      _showSuggestions = false;
      _isSuggesting = false;
      _weather = null;
      _isWeatherPanelOpen = false;
      _errorMessage = message;
    });
    _clockTimer?.cancel();
  }

  void _onCityChanged(String value) {
    _weatherRequestId++;
    _selectedSuggestion = null;
    setState(() {
      _errorMessage = '';
      _weather = null;
      _isWeatherPanelOpen = false;
    });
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
    });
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
          _resetSearchPanel(
            errorMessage:
                'Nessuna connessione. Collega il dispositivo a Internet per consultare il meteo.',
          );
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

  Future<void> _loadRecentCities() async {
    try {
      final cities = await _recentCitiesRepository.load();
      if (!mounted) return;
      setState(() => _recentCities = cities);
    } catch (_) {
      // La cronologia è una comodità: un errore locale non blocca il meteo.
    }
  }

  Future<void> _rememberCity(WeatherViewModel weather) async {
    final label = weather.locationLabel.trim();
    if (label.isEmpty) return;

    try {
      final updated = await _recentCitiesRepository.remember(label);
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
    });
  }

  void _startClock() {
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _weather == null) return;
      setState(() => _weather = _weatherService.refreshLiveFields(_weather!));
    });
  }

  Future<void> _showLegalInformation() {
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
                    const Expanded(
                      child: Text(
                        'Privacy, fonti e licenze',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Chiudi',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const _LegalSection(
                  title: 'Sviluppatore e contatti',
                  body:
                      'WeatherApp è sviluppata da Nicola Zingaro. L’app è gratuita, senza pubblicità e senza acquisti in-app. Assistenza e privacy: nicolazingaro.dev@gmail.com. Sito: weather-app-blond-six-70.vercel.app.',
                ),
                const _LegalSection(
                  title: 'Dati trattati',
                  body:
                      'WeatherApp non richiede account e non usa sistemi di tracciamento. Il nome della località viene inviato a Open-Meteo; coordinate e dati tecnici vengono trasmessi a Open-Meteo e MET Norway. Icone e immagini atmosferiche sono risorse locali e non generano richieste verso altri fornitori. Le città cercate vengono memorizzate soltanto sul dispositivo per creare l’elenco Recenti e possono essere cancellate dall’app in qualsiasi momento.',
                ),
                const _LegalSection(
                  title: 'Fonti e licenze',
                  body:
                      'Meteo e geocodifica: Open-Meteo, con dati attribuiti secondo CC BY 4.0 e località basate anche su GeoNames. Eventi di sole e luna: MET Norway, dati NLOD 2.0/CC BY 4.0. Icone meteo, logo e immagini atmosferiche sono risorse originali di WeatherApp.',
                ),
                const Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _ExternalLink(
                      label: 'Informativa privacy',
                      url:
                          'https://weather-app-blond-six-70.vercel.app/privacy.html',
                    ),
                    _ExternalLink(
                      label: 'Open-Meteo',
                      url: 'https://open-meteo.com/en/terms',
                    ),
                    _ExternalLink(
                      label: 'MET Norway',
                      url: 'https://docs.api.met.no/doc/License.html',
                    ),
                    _ExternalLink(
                      label: 'GeoNames',
                      url: 'https://www.geonames.org/',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'Le informazioni meteorologiche sono indicative e non devono essere usate per decisioni di sicurezza o emergenza.',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
              child: WeatherScene(theme: sceneTheme, orbTop: orbTop),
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
                                    height: isDesktop ? 108 : 66,
                                    child: Center(
                                      child: _BrandMark(
                                        width: isDesktop ? 520 : 330,
                                      ),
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
                                        label: const Text(
                                          'Privacy e fonti',
                                          style: TextStyle(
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
                const _Kicker('Ricerca'),
                const SizedBox(height: 8),
                Text(
                  'Controlla il meteo attuale della tua citt\u00e0',
                  style: TextStyle(
                    fontSize: isMobile ? 28 : 34,
                    height: .98,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFF101828),
                  ),
                ),
                if (headerDetail == _SearchHeader.complete) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Temperatura, vento, umidit\u00e0 e condizioni attuali in pochi secondi.',
                    style: TextStyle(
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
                    const Expanded(child: _Kicker('Recenti')),
                    TextButton.icon(
                      onPressed: _clearRecentCities,
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('Cancella'),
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
              const _Kicker('Città suggerite'),
              const SizedBox(height: 7),
              _cityChips(_quickCities),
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
            child: _cityChip(city, ellipsis: true),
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
                  const Expanded(child: _Kicker('Citt\u00e0')),
                  Visibility(
                    visible: keyboardVisible,
                    maintainState: true,
                    child: TextButton.icon(
                      key: const ValueKey('close-keyboard'),
                      onPressed: _dismissKeyboard,
                      icon: const Icon(Icons.keyboard_hide_rounded, size: 18),
                      label: const Text('Chiudi'),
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
              _isLoading ? 'Attendi...' : 'Cerca',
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
          hintText: 'Roma, Milano, New York',
          suffixIcon: _cityController.text.isEmpty
              ? null
              : IconButton(
                  key: const ValueKey('clear-city-input'),
                  onPressed: _clearCityInput,
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Cancella testo',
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
          ? const Padding(
              padding: EdgeInsets.all(10),
              child: Text(
                'Ricerca localit\u00e0...',
                style: TextStyle(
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
                isDesktop: isDesktop,
                onBack: isOverlay ? _showSearchPanel : null,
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

class _WeatherCard extends StatelessWidget {
  const _WeatherCard({
    super.key,
    required this.weather,
    required this.isDesktop,
    this.onBack,
  });

  final WeatherViewModel weather;
  final bool isDesktop;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final isMobile = !isDesktop;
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: onBack == null ? null : 38,
                    child: const Align(
                      alignment: Alignment.centerLeft,
                      child: _Kicker('Localit\u00e0'),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    weather.locationLabel,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: isDesktop ? 39 : 24,
                      height: 1.04,
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
            ),
            if (onBack != null) ...[
              const SizedBox(width: 10),
              _BackToSearchButton(onPressed: onBack!),
            ],
            if (isDesktop) ...[const SizedBox(width: 18), conditionBadge],
          ],
        ),
        if (isMobile) ...[
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerLeft, child: conditionBadge),
        ],
        SizedBox(height: isDesktop ? 18 : 12),
        _TemperatureSummary(weather: weather, isDesktop: isDesktop),
        SizedBox(height: isDesktop ? 14 : 10),
        _DetailsList(weather: weather, isMobile: isMobile),
        const SizedBox(height: 12),
        const Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          runSpacing: 2,
          children: [
            Text(
              'Dati meteo:',
              style: TextStyle(
                color: Color(0xFF475467),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            _ExternalLink(
              label: 'Open-Meteo',
              url: 'https://open-meteo.com/',
              compact: true,
            ),
            Text(
              '· astronomia:',
              style: TextStyle(
                color: Color(0xFF475467),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            _ExternalLink(
              label: 'MET Norway',
              url: 'https://www.met.no/',
              compact: true,
            ),
          ],
        ),
      ],
    );
  }
}

class _TemperatureSummary extends StatelessWidget {
  const _TemperatureSummary({required this.weather, required this.isDesktop});

  final WeatherViewModel weather;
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
        Container(
          width: isDesktop ? 132 : 96,
          height: isDesktop ? 132 : 96,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(isDesktop ? 34 : 24),
            border: Border.all(color: Colors.white.withValues(alpha: .55)),
            color: Colors.white.withValues(alpha: .42),
          ),
          child: Semantics(
            label: weather.description,
            image: true,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(isDesktop ? 34 : 24),
              child: Image.asset(
                weather.iconUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    const Icon(Icons.cloud, size: 62, color: Color(0xFF2563EB)),
              ),
            ),
          ),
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

class _DetailsList extends StatelessWidget {
  const _DetailsList({required this.weather, required this.isMobile});

  final WeatherViewModel weather;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    final detailTiles = [
      _DetailTile(
        label: 'Umidit\u00e0',
        value: '${weather.humidity}%',
        compact: isMobile,
      ),
      _DetailTile(
        label: 'Vento',
        value: '${weather.windSpeed} km/h',
        compact: isMobile,
      ),
      _DetailTile(
        label: 'Ora locale',
        value: weather.localDateTime,
        compact: isMobile,
        smallValue: true,
      ),
      _DetailTile(
        label: 'Alba sole',
        value: weather.sunRiseLabel,
        compact: isMobile,
      ),
      _DetailTile(
        label: 'Tramonto sole',
        value: weather.sunSetLabel,
        compact: isMobile,
      ),
      _DetailTile(
        label: 'Alba luna',
        value: weather.moonRiseLabel,
        compact: isMobile,
      ),
      _DetailTile(
        label: 'Tramonto luna',
        value: weather.moonSetLabel,
        compact: isMobile,
      ),
      _DetailTile(
        label: 'Meteo aggiornato',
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
              const SnackBar(
                content: Text('Impossibile aprire il collegamento.'),
              ),
            );
          }
        } catch (_) {
          if (context.mounted) {
            messenger?.showSnackBar(
              const SnackBar(
                content: Text('Impossibile aprire il collegamento.'),
              ),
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
    Widget logo({Color? tint}) {
      final image = Image.asset(
        'assets/images/weatherapp-logo-cropped.png',
        width: width,
        fit: BoxFit.contain,
      );
      if (tint == null) return image;
      return ColorFiltered(
        colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
        child: image,
      );
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
          child: Opacity(
            opacity: .55,
            child: logo(tint: const Color(0xFF04101F)),
          ),
        ),
        logo(),
      ],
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
    final content = SingleChildScrollView(child: child);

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
    return SizedBox(
      height: 38,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.arrow_back, size: 16),
        label: const Text('Cambia citt\u00e0'),
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFF0F172A),
          backgroundColor: Colors.white.withValues(alpha: .55),
          side: BorderSide(color: Colors.white.withValues(alpha: .7)),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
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
    final copy = const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Kicker('Pronto per la ricerca'),
        SizedBox(height: 10),
        Text(
          'Cerca una citt\u00e0 per visualizzare il meteo.',
          style: TextStyle(
            fontSize: 46,
            height: .96,
            fontWeight: FontWeight.w900,
            color: Color(0xFF101828),
          ),
        ),
        SizedBox(height: 12),
        Text(
          'La dashboard mostrer\u00e0 temperatura, umidit\u00e0, vento, ora locale, sole, luna e condizioni attuali.',
          style: TextStyle(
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
    return AnimatedBuilder(
      animation: _shimmerController,
      builder: (context, child) {
        final progress = _shimmerController.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _Skeleton(width: 150, height: 16, progress: progress),
                ),
                if (widget.onBack != null) ...[
                  const SizedBox(width: 10),
                  _BackToSearchButton(onPressed: widget.onBack!),
                ],
              ],
            ),
            const SizedBox(height: 14),
            _Skeleton(width: double.infinity, height: 64, progress: progress),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _Skeleton(
                    width: double.infinity,
                    height: 112,
                    progress: progress,
                  ),
                ),
                const SizedBox(width: 24),
                _Skeleton(width: 124, height: 124, progress: progress),
              ],
            ),
            const SizedBox(height: 18),
            _Skeleton(width: double.infinity, height: 84, progress: progress),
            const SizedBox(height: 10),
            _Skeleton(width: double.infinity, height: 84, progress: progress),
            const SizedBox(height: 16),
            const Text(
              'Aggiorno il meteo in tempo reale...',
              style: TextStyle(
                color: Color(0xFF1E3A8A),
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
          ],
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
