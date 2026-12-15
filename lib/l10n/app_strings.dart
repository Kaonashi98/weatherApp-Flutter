import 'package:flutter/widgets.dart';

class AppStrings {
  const AppStrings(this.locale);

  final Locale locale;

  bool get isEnglish => locale.languageCode != 'it';
  String get languageCode => isEnglish ? 'en' : 'it';

  String text(String italian, String english) => isEnglish ? english : italian;

  String get settings => text('Impostazioni', 'Settings');
  String get language => text('Lingua', 'Language');
  String get languageDescription => text(
    'Scegli se seguire la lingua del telefono oppure usare sempre una lingua specifica.',
    'Choose whether to follow your phone language or always use a specific language.',
  );
  String get systemLanguage => text('Sistema', 'System');
  String get systemLanguageDescription => text(
    'Usa l’italiano se è la lingua principale del telefono, altrimenti usa l’inglese',
    'Italian if your phone’s primary language is Italian, otherwise English',
  );
  String get italian => 'Italiano';
  String get english => 'English';
  String get measurementUnits => text('Unità di misura', 'Measurement units');
  String get measurementUnitsDescription => text(
    'Le unità vengono richieste direttamente al servizio meteo e salvate solo sul dispositivo.',
    'Units are requested directly from the weather service and stored only on this device.',
  );
  String get metricUnits => text('Metriche', 'Metric');
  String get metricUnitsDescription => text('°C · km/h · mm', '°C · km/h · mm');
  String get imperialUnits => text('Imperiali', 'Imperial');
  String get imperialUnitsDescription => text('°F · mph · in', '°F · mph · in');
  String get close => text('Chiudi', 'Close');
  String get search => text('Ricerca', 'Search');
  String get searchTitle => text(
    'Meteo e previsioni per la tua città',
    'Weather and forecasts for your city',
  );
  String get searchSubtitle => text(
    'Condizioni attuali e previsioni fino a 7 giorni, in pochi secondi.',
    'Current conditions and forecasts up to 7 days, in seconds.',
  );
  String get city => text('Città', 'City');
  String get searchButton => text('Cerca', 'Search');
  String get waiting => text('Attendi...', 'Please wait...');
  String get clearText => text('Cancella testo', 'Clear text');
  String get searchingLocations =>
      text('Ricerca località...', 'Searching locations...');
  String get recent => text('Recenti', 'Recent');
  String get favorites => text('Preferiti', 'Favorites');
  String get suggestedCities => text('Città suggerite', 'Suggested cities');
  String get clear => text('Cancella', 'Clear');
  String get manageRecentCities =>
      text('Gestisci recenti', 'Manage recent cities');
  String get reorderFavorites =>
      text('Riordina preferiti', 'Reorder favorites');
  String get recentCitiesHintTitle =>
      text('Recenti, sotto controllo', 'Manage recent cities');
  String get recentCitiesHintBody => text(
    'Tocca “Gestisci recenti” per trascinare le città nell’ordine che vuoi o eliminarne una sola.',
    'Tap “Manage recent cities” to drag cities into your preferred order or remove just one.',
  );
  String get dragToReorder =>
      text('Trascina per riordinare', 'Drag to reorder');
  String get favoriteCitiesHintTitle =>
      text('Preferiti nell’ordine che vuoi', 'Favorites in your order');
  String get favoriteCitiesHintBody => text(
    'Tocca “Riordina preferiti”, trascina le città nella posizione desiderata e salva l’ordine.',
    'Tap “Reorder favorites”, drag cities into place, then save the order.',
  );
  String get todayTomorrowHintTitle =>
      text('Ieri, oggi e domani', 'Yesterday, today and tomorrow');
  String get todayTomorrowHintBody => text(
    'Qui trovi la temperatura media di ieri, oggi e domani. Ieri è una stima del modello meteo; oggi e domani sono previsioni.',
    'See the mean temperature for yesterday, today and tomorrow. Yesterday is a weather model estimate; today and tomorrow are forecasts.',
  );
  String get removeRecentCity =>
      text('Rimuovi dai recenti', 'Remove from recent');
  String get saveOrder => text('Salva ordine', 'Save order');
  String get cancel => text('Annulla', 'Cancel');
  String get privacyAndSources =>
      text('Privacy e fonti', 'Privacy and sources');
  String get privacySourcesLicenses =>
      text('Privacy, fonti e licenze', 'Privacy, sources and licenses');
  String get developerAndContacts =>
      text('Sviluppatore e contatti', 'Developer and contact details');
  String get developerAndContactsBody => text(
    'WeatherApp è sviluppata da Nicola Zingaro. L’app è gratuita, senza pubblicità e senza acquisti in-app. Assistenza e privacy: nicolazingaro.dev@gmail.com. Sito: weather-app-blond-six-70.vercel.app.',
    'WeatherApp is developed by Nicola Zingaro. The app is free, with no ads or in-app purchases. Support and privacy: nicolazingaro.dev@gmail.com. Website: weather-app-blond-six-70.vercel.app.',
  );
  String get processedData => text('Dati trattati', 'Data processed');
  String get processedDataBody => text(
    'WeatherApp non richiede account e non usa sistemi di tracciamento. Durante la ricerca, il testo digitato, la lingua di visualizzazione e il codice Paese/regione della lingua di sistema vengono inviati a Open-Meteo per ordinare e localizzare i risultati. Le coordinate della città scelta e i dati tecnici della connessione vengono inviati a Open-Meteo per ottenere meteo, qualità dell’aria, pollini, fuso orario ed eventi di sole e luna. La posizione del dispositivo viene richiesta soltanto dopo un tocco esplicito su “Usa posizione attuale”: Android determina le coordinate e usa il proprio servizio di geocodifica per il nome della località; le coordinate vengono quindi inviate a Open-Meteo. Se il permesso non viene concesso, la ricerca manuale resta disponibile. Icone e immagini atmosferiche sono risorse locali. Città recenti, Preferiti, città di avvio, lingua, unità e ultimo meteo vengono memorizzati soltanto sul dispositivo. Le previsioni salvate sono consultabili offline per 24 ore dal download. Se attivi il widget automatico, Android invia a Open-Meteo le coordinate salvate dell’ultima città anche ad app chiusa, senza rilevare la posizione in background. La cache meteo e i dati del widget restano separati dai Recenti e si eliminano cancellando i dati dell’app dalle impostazioni Android.',
    'WeatherApp does not require an account and does not use tracking systems. During search, the typed text, display language and the country/region code from the system locale are sent to Open-Meteo to rank and localize results. The selected city coordinates and technical connection data are sent to Open-Meteo to retrieve weather, air quality, pollen, time-zone, sun and moon data. Device location is requested only after an explicit tap on “Use current location”: Android determines the coordinates and uses its geocoding service for the place name; the coordinates are then sent to Open-Meteo. Manual search remains available if permission is denied. Weather icons and atmospheric images are local assets. Recent cities, Favorites, startup city, language, units and the last weather are stored only on the device. Saved forecasts are available offline for 24 hours after download. If automatic widget updates are enabled, Android sends the last city’s saved coordinates to Open-Meteo even when the app is closed, without background location access. Weather cache and widget data remain separate from Recent searches and are removed by clearing app data in Android settings.',
  );
  String get sourcesAndLicenses =>
      text('Fonti e licenze', 'Sources and licenses');
  String get sourcesAndLicensesBody => text(
    'Meteo, fusi orari, eventi di sole e luna e geocodifica delle ricerche: Open-Meteo, con dati attribuiti secondo CC BY 4.0 e località basate anche su GeoNames. Qualità dell’aria e pollini: Open-Meteo Air Quality API, con dati CAMS. La posizione opzionale e la geocodifica inversa usano i servizi Android del dispositivo. Nomi di Paesi e territori: Unicode CLDR, Unicode License v3. Icone meteo, logo e immagini atmosferiche sono risorse originali di WeatherApp.',
    'Weather, time zones, sun and moon events, and search geocoding: Open-Meteo, with data attributed under CC BY 4.0 and locations also based on GeoNames. Air quality and pollen: Open-Meteo Air Quality API with CAMS data. Optional location and reverse geocoding use the device Android services. Country and territory names: Unicode CLDR, Unicode License v3. Weather icons, logo and atmospheric images are original WeatherApp assets.',
  );
  String get privacyPolicy => text('Informativa privacy', 'Privacy policy');
  String get weatherDisclaimer => text(
    'Le informazioni meteorologiche sono indicative e non devono essere usate per decisioni di sicurezza o emergenza.',
    'Weather information is indicative and must not be used for safety or emergency decisions.',
  );
  String get enterCity =>
      text('Inserisci il nome di una città.', 'Enter a city name.');
  String get cityTooShort => text(
    'Scrivi almeno 2 lettere del nome della città.',
    'Enter at least 2 letters of the city name.',
  );
  String get noConnection => text(
    'Nessuna connessione. Collega il dispositivo a Internet per consultare il meteo.',
    'No connection. Connect your device to the Internet to check the weather.',
  );
  String get serviceUnavailable => text(
    'Il servizio meteo non è disponibile. Riprova tra poco.',
    'The weather service is unavailable. Please try again shortly.',
  );
  String get tooManyRequests => text(
    'Il servizio ha ricevuto troppe richieste. Attendi prima di riprovare.',
    'The service received too many requests. Wait before trying again.',
  );
  String get requestTimedOut => text(
    'Il servizio meteo non ha risposto in tempo. Riprova tra poco.',
    'The weather service did not respond in time. Please try again shortly.',
  );
  String get unexpectedError => text(
    'Si è verificato un errore inatteso. Riprova tra poco.',
    'An unexpected error occurred. Please try again shortly.',
  );
  String get dataMayBeOutdated => text(
    'Aggiornamento non riuscito: i dati mostrati potrebbero non essere recenti.',
    'Update failed: the displayed data may be out of date.',
  );
  String get noConnectionNow => text('Sei offline', 'You are offline');
  String get showingSavedData => text(
    'Stai visualizzando l’ultimo meteo salvato sul dispositivo.',
    'You are viewing the latest weather saved on this device.',
  );
  String get forecastsUnavailableOffline => text(
    'Le previsioni non sono disponibili senza connessione.',
    'Forecasts are unavailable without a connection.',
  );
  String get forecastsUnavailable => text(
    'Le previsioni non sono disponibili al momento.',
    'Forecasts are currently unavailable.',
  );
  String get observedWeatherAt => text('Ultimo aggiornamento', 'Last updated');
  String get retry => text('Riprova', 'Retry');
  String get refreshWeather => text('Aggiorna', 'Refresh');
  List<String> get releaseNotesV6 => [
    text(
      'Riepilogo della giornata e fasce di precipitazione.',
      'See your day at a glance and when precipitation is likely.',
    ),
    text(
      'Previsioni continue e grafici interattivi fino a 72 ore.',
      'Explore hourly forecasts and interactive charts for up to 72 hours.',
    ),
    text(
      'Previsioni salvate offline e scorrimento tra preferiti.',
      'View saved forecasts offline and swipe between favorite cities.',
    ),
    text(
      'Aggiornamento automatico del widget attivabile in Impostazioni.',
      'Enable automatic widget updates in Settings.',
    ),
  ];
  String get whatsNewV5 => text('Novità della V5', 'What’s new in V5');
  String get whatsNewDescription => text(
    'Scopri cosa è stato aggiunto in ogni versione.',
    'See what was added in each version.',
  );
  String get releaseHistory =>
      text('Cronologia aggiornamenti', 'Update history');
  String get releaseHistoryDescription => text(
    'Le novità sono elencate per versione, dalla più recente.',
    'Features are listed by version, newest first.',
  );
  String releaseNotesCount(int count) =>
      text('$count novità', '$count updates');
  String get startGuide => text('Inizia la guida', 'Start the guide');
  String get replayV5Guides => text('Rivedi le guide V5', 'Show V5 tips again');
  String get whatsNewGuideIntro => text(
    'Le vignette ti mostreranno queste novità direttamente nelle schermate in cui si trovano.',
    'Short tips will point out these features on the screens where you can use them.',
  );
  List<String> get releaseNotesV5 => isEnglish
      ? const [
          'Startup city: choose, change or remove the city opened at launch with the home icon.',
          'Remove and reorder recent cities, then save the new order.',
          'Reorder Favorite cities and save your choice.',
          'Compare Open-Meteo daily average temperatures for yesterday, today and tomorrow in Forecast.',
          'Contextual tips point to the new controls and can be closed.',
          'Improved layout on compact screens and with larger text.',
          'Fixed the imperial visibility conversion and preserved older offline cache entries.',
        ]
      : const [
          'Città di avvio: scegli, cambia o rimuovi con la casetta la città aperta all’avvio.',
          'Elimina e riordina le città recenti, poi salva il nuovo ordine.',
          'Riordina le città nei Preferiti e salva la scelta.',
          'Confronta nelle Previsioni le temperature medie giornaliere Open-Meteo di ieri, oggi e domani.',
          'Vignette contestuali indicano i nuovi comandi e possono essere chiuse.',
          'Interfaccia migliorata su schermi compatti e con testo ingrandito.',
          'Corretta la conversione della visibilità imperiale e conservata la cache offline precedente.',
        ];
  List<String> get releaseNotesV4 => isEnglish
      ? const [
          'Last saved weather for recent cities is available offline.',
          'Offline status shows when the saved data was updated.',
          'New Sun and Moon timeline and astronomy icons.',
          'What’s new summary for this version, available again from Settings.',
          'Improved offline recovery and astronomy display.',
        ]
      : const [
          'Ultimo meteo salvato consultabile offline per le città recenti.',
          'Stato offline con data e ora dei dati salvati.',
          'Nuova timeline di Sole e Luna e nuove icone astronomiche.',
          'Riepilogo delle novità della versione, richiamabile dalle Impostazioni.',
          'Migliorati il recupero offline e la visualizzazione astronomica.',
        ];
  List<String> get releaseNotesV3 => isEnglish
      ? const [
          'Optional approximate device location.',
          'Metric and imperial units.',
          'Air quality and pollen when available.',
          'Favorites overview and Android widget.',
          'UV index, perceived temperature, gusts, precipitation and visibility details.',
          'Improved city search, time zones, dates and weather animations.',
          'Improved scrolling with clouds, rain, thunderstorms and snow.',
        ]
      : const [
          'Posizione approssimativa facoltativa.',
          'Unità metriche e imperiali.',
          'Qualità dell’aria e pollini quando disponibili.',
          'Panoramica Preferiti e widget Android.',
          'Indice UV, temperatura percepita, raffiche, precipitazioni e visibilità.',
          'Migliorate ricerca, gestione di fusi orari e date e animazioni meteo.',
          'Scorrimento migliorato con nuvole, pioggia, temporali e neve.',
        ];
  List<String> get releaseNotesV2 => isEnglish
      ? const [
          'Hourly forecasts for the next 24 hours and daily forecasts for 7 days.',
          'Save favorite cities on your device.',
          'Italian and English interface, with automatic language selection.',
          'Localized city search and weather descriptions.',
          'Seven-day details and expanded Sun and Moon information.',
          'Improved suggestions and weather scenes.',
        ]
      : const [
          'Previsioni orarie per le prossime 24 ore e giornaliere per 7 giorni.',
          'Città preferite salvate sul dispositivo.',
          'Interfaccia in italiano e inglese, con scelta automatica della lingua.',
          'Ricerca delle città e descrizioni meteo localizzate.',
          'Dettagli dei sette giorni e informazioni ampliate su Sole e Luna.',
          'Suggerimenti e scene meteorologiche migliorati.',
        ];
  List<String> get releaseNotesV1 => isEnglish
      ? const [
          'Current weather with temperature, humidity and wind.',
          'City search with suggestions and the last five cities saved on your device.',
          'Local time and Sun and Moon events.',
          'Adaptive interface with weather animations.',
        ]
      : const [
          'Meteo attuale con temperatura, umidità e vento.',
          'Ricerca delle città con suggerimenti e ultime cinque città salvate sul dispositivo.',
          'Ora locale ed eventi di Sole e Luna.',
          'Interfaccia adattiva con animazioni meteo.',
        ];
  String get discoverWhatsNew => text('Scopri le novità', 'See what’s new');
  String get weatherUpdateFailed => text(
    'Impossibile aggiornare il meteo. I dati precedenti restano disponibili.',
    'Unable to update the weather. Previous data remains available.',
  );
  String get cityNotFound => text(
    'Città non trovata. Controlla il nome oppure prova con un nome più specifico.',
    'City not found. Check the name or try a more specific search.',
  );
  String get favoriteSaveFailed =>
      text('Impossibile salvare i preferiti.', 'Unable to save favorites.');
  String get recentClearFailed => text(
    'Impossibile cancellare i recenti. Riprova.',
    'Unable to clear recent cities. Please try again.',
  );
  String get recentSaveFailed => text(
    'Impossibile salvare l’ordine dei recenti. Riprova.',
    'Unable to save the order of recent cities. Please try again.',
  );
  String get settingsSaveFailed => text(
    'Impossibile salvare l’impostazione sul dispositivo. Potrebbe non essere mantenuta al prossimo avvio.',
    'Unable to save this setting on the device. It may not be kept when the app restarts.',
  );
  String get location => text('Località', 'Location');
  String get addFavorite => text('Aggiungi ai preferiti', 'Add to favorites');
  String get removeFavorite =>
      text('Rimuovi dai preferiti', 'Remove from favorites');
  String get setStartupCity =>
      text('Apri questa città all’avvio', 'Open this city at startup');
  String get removeStartupCity => text(
    'Non aprire questa città all’avvio',
    'Do not open this city at startup',
  );
  String get startupCityHintTitle =>
      text('La tua città, subito', 'Your city, right away');
  String get startupCityHintBody => text(
    'Puoi aprire automaticamente questa città all’avvio dell’app. Scegline una sola: usa la casetta per cambiarla o rimuoverla quando vuoi.',
    'You can open this city automatically when you launch the app. Choose one city; use the home icon to change or remove it anytime.',
  );
  String get startupCityHintSelect =>
      text('Imposta questa città', 'Set this city');
  String get now => text('ADESSO', 'NOW');
  String get forecasts => text('PREVISIONI', 'FORECAST');
  String get modelData => text('Dati e modelli:', 'Data and models:');
  String get todayHourByHour =>
      text('Oggi, ora per ora', 'Today, hour by hour');
  String get untilMidnightLocalTime =>
      text('Fino a mezzanotte · ora locale', 'Until midnight · local time');
  String get nextHour => text('Prossima', 'Next');
  String get todayForecastEnded => text(
    'Le previsioni orarie di oggi sono terminate.',
    "Today's hourly forecast has ended.",
  );
  String get hourlyForecastUnavailable => text(
    'Le previsioni orarie di oggi non sono disponibili.',
    "Today's hourly forecast is unavailable.",
  );
  String get viewTomorrow => text('Vedi domani', 'View tomorrow');
  String get tomorrowForecastUnavailable => text(
    'Le previsioni di domani non sono disponibili. Prova ad aggiornare.',
    "Tomorrow's forecast is unavailable. Try refreshing.",
  );
  String get next7Days => text('Prossimi 7 giorni', 'Next 7 days');
  String get yesterdayTodayTomorrowComparison =>
      text('Ieri, oggi e domani', 'Yesterday, today and tomorrow');
  String get yesterday => text('Ieri', 'Yesterday');
  String get dailyMeanTemperature =>
      text('Temperatura media', 'Average temperature');
  String get dailyMeanTemperatureInfo => text(
    'Le temperature medie giornaliere provengono dai modelli meteo di Open-Meteo. Ieri può essere una stima retrospettiva; oggi e domani possono includere previsioni. I valori possono cambiare dopo un aggiornamento.',
    'Daily average temperatures come from Open-Meteo weather models. Yesterday may be a retrospective estimate; today and tomorrow may include forecasts. Values can change after an update.',
  );
  String get openDailyMeanTemperatureInfo => text(
    'Informazioni sulle temperature medie',
    'Information about average temperatures',
  );
  String dailyMeanTemperatureValue(double? mean, String unit) {
    if (mean == null) return '—';
    final value = mean.toStringAsFixed(1);
    return '${isEnglish ? value : value.replaceAll('.', ',')} $unit';
  }

  String get changeCity => text('Cambia città', 'Change city');
  String get back => text('Indietro', 'Back');
  String get dailyDetails => text('Dettagli giornalieri', 'Daily details');
  String get dayPeriods => text('Fasce della giornata', 'Times of day');
  String get futureDayOverview =>
      text('Come sarà la giornata', 'What the day will be like');
  String get keyData => text('Dati principali', 'Key data');
  String get night => text('Notte', 'Night');
  String get afternoon => text('Pomeriggio', 'Afternoon');
  String get hour => text('Ora', 'Time');
  String get weather => text('Meteo', 'Weather');
  String get clouds => text('Nuvole', 'Clouds');
  String get allData => text('Tutti i dati', 'All data');
  String get feelsLike => text('Temperatura percepita', 'Feels like');
  String get additionalInfo =>
      text('Informazioni aggiuntive', 'Additional information');
  String get expectedAccumulation =>
      text('Accumulo previsto', 'Expected accumulation');
  String get averageHumidity => text('Umidità media', 'Average humidity');
  String get averageCloudCover =>
      text('Nuvolosità media', 'Average cloud cover');
  String get maximumWind => text('Vento massimo', 'Maximum wind');
  String get maximumGusts => text('Raffiche massime', 'Maximum gusts');
  String get maximumWindExplanation =>
      text('Velocità massima a 10 m', 'Maximum speed at 10 m');
  String get maximumGustExplanation =>
      text('Picco breve massimo a 10 m', 'Maximum brief peak at 10 m');
  String get maximumUv => text('Indice UV massimo', 'Maximum UV index');
  String get sunriseSunset => text('Alba · tramonto', 'Sunrise · sunset');
  String get hourlyForecast =>
      text('Previsioni ora per ora', 'Hourly forecast');
  String get noDetails => text(
    'Dati non disponibili per questa giornata.',
    'Data is not available for this day.',
  );
  String get noPeriodDetails => text(
    'Dettagli non disponibili per questa fascia.',
    'Details are unavailable for this time period.',
  );
  String feelsLikeValue(int temperature) =>
      text('percepiti $temperature°', 'feels like $temperature°');
  String get humidity => text('Umidità', 'Humidity');
  String get wind => text('Vento', 'Wind');
  String get localTime => text('Ora locale', 'Local time');
  String get timezone => text('Fuso orario', 'Time zone');
  String get sunrise => text('Alba sole', 'Sunrise');
  String get sunset => text('Tramonto sole', 'Sunset');
  String get moonrise => text('Alba luna', 'Moonrise');
  String get moonset => text('Tramonto luna', 'Moonset');
  String get astronomyTimeline =>
      text('Percorso di Sole e Luna', 'Sun and Moon timeline');
  String get sun => text('Sole', 'Sun');
  String get moon => text('Luna', 'Moon');
  String get solarNoonLabel => text('Mezzogiorno solare', 'Solar noon');
  String get moonHighLabel => text('Luna più alta', 'Moon highest');
  String get estimatedTime => text('≈ Orario stimato', '≈ Estimated time');
  String get weatherUpdated => text('Meteo aggiornato', 'Weather updated');
  String get readyForSearch => text('Pronto per la ricerca', 'Ready to search');
  String get emptyTitle => text(
    'Cerca una città per visualizzare il meteo.',
    'Search for a city to view the weather.',
  );
  String get emptyBody => text(
    'La dashboard mostrerà temperatura, umidità, vento, ora locale, sole, luna e condizioni attuali.',
    'The dashboard will show temperature, humidity, wind, local time, sun, moon and current conditions.',
  );
  String get updatingWeather => text(
    'Aggiorno le condizioni correnti...',
    'Updating current conditions...',
  );
  String get openLinkFailed =>
      text('Impossibile aprire il collegamento.', 'Unable to open the link.');
  String get morning => text('Mattina', 'Morning');
  String get evening => text('Sera', 'Evening');
  String get today => text('Oggi', 'Today');
  String get tomorrow => text('Domani', 'Tomorrow');
  String get maximumTemperatureShort => text('Massima', 'High');
  String get precipitation => text('Precipitazioni', 'Precipitation');
  String get rain => text('Pioggia', 'Rain');
  String get showers => text('Rovesci', 'Showers');
  String get snow => text('Neve', 'Snow');
  String get cloudCover => text('Nuvolosità', 'Cloud cover');
  String get gusts => text('Raffiche', 'Gusts');
  String get uvIndex => text('Indice UV', 'UV index');
  String get notAvailable => text('Non disponibile', 'Not available');
  String get currentConditions =>
      text('Condizioni attuali', 'Current conditions');
  String get precipitationChance =>
      text('Probabilità precipitazioni', 'Precipitation chance');
  String get precipitationChanceShort => text('Prob. pioggia', 'Rain chance');
  String get pressure => text('Pressione', 'Pressure');
  String get visibility => text('Visibilità', 'Visibility');
  String get windDirection => text('Direzione vento', 'Wind direction');
  String get airQuality => text('Qualità dell’aria', 'Air quality');
  String get europeanAqi => text('AQI europeo', 'European AQI');
  String get particulateMatter => text('Particolato', 'Particulate matter');
  String get pollen => text('Pollini', 'Pollen');
  String get environmentalData => text('Dati ambientali', 'Environmental data');
  String get environmentalLoading =>
      text('Caricamento dei dati ambientali…', 'Loading environmental data…');
  String get environmentalTimeout => text(
    'Il servizio dei dati ambientali non ha risposto in tempo.',
    'The environmental data service did not respond in time.',
  );
  String get environmentalError => text(
    'Il servizio dei dati ambientali è temporaneamente indisponibile.',
    'The environmental data service is temporarily unavailable.',
  );
  String get environmentalUnavailable => text(
    'Dati ambientali non disponibili per questa località.',
    'Environmental data is unavailable for this location.',
  );
  String get environmentalDataIntro => text(
    'Apri una voce per vedere i valori e capire in parole semplici che cosa significano.',
    'Open an item to see the values and understand what they mean in plain language.',
  );
  String get openAirQualityDetails => text(
    'Apri i dettagli sulla qualità dell’aria',
    'Open air quality details',
  );
  String get openPollenDetails =>
      text('Apri i dettagli sui pollini', 'Open pollen details');
  String get dataAvailable => text('Dati disponibili', 'Data available');
  String get noPollenDetected =>
      text('Nessun polline rilevato', 'No pollen detected');
  String pollenTypesDetected(int count) => text(
    '$count ${count == 1 ? 'tipo rilevato' : 'tipi rilevati'}',
    '$count ${count == 1 ? 'type' : 'types'} detected',
  );
  String get airQualityIntro => text(
    'Gli indici riassumono quanto l’aria è inquinata: in generale, valori più bassi indicano condizioni migliori.',
    'The indexes summarize how polluted the air is: in general, lower values indicate better conditions.',
  );
  String get europeanAqiInfo => text(
    'Scala europea basata sul peggiore tra cinque inquinanti. Da 0 a 20 la qualità è buona; oltre 100 è estremamente scarsa.',
    'European scale based on the worst of five pollutants. Air quality is good from 0 to 20 and extremely poor above 100.',
  );
  String get usAqiInfo => text(
    'Scala statunitense. Da 0 a 50 la qualità è buona; da 101 iniziano livelli non salutari almeno per i gruppi sensibili.',
    'United States scale. Air quality is good from 0 to 50; from 101 it becomes unhealthy at least for sensitive groups.',
  );
  String get pm25Info => text(
    'Particelle molto fini, con diametro fino a 2,5 micrometri. Il valore indica quanti microgrammi sono stimati in un metro cubo d’aria.',
    'Very fine particles up to 2.5 micrometres wide. The value is the estimated number of micrograms in one cubic metre of air.',
  );
  String get pm10Info => text(
    'Particelle con diametro fino a 10 micrometri. Anche qui, un valore più basso indica in genere meno particolato nell’aria.',
    'Particles up to 10 micrometres wide. Here too, a lower value generally means less particulate matter in the air.',
  );
  String get uvIndexInfo => text(
    'Misura l’intensità dei raggi ultravioletti: 0–2 basso, 3–5 moderato, 6–7 alto, 8–10 molto alto, 11 o più estremo.',
    'Measures ultraviolet radiation intensity: 0–2 low, 3–5 moderate, 6–7 high, 8–10 very high, 11 or more extreme.',
  );
  String get pollenIntro => text(
    'I valori indicano la concentrazione stimata in grani per metro cubo d’aria. Zero significa che il modello non rileva quel polline; valori maggiori indicano una concentrazione più alta. La sensibilità varia da persona a persona.',
    'Values show the estimated concentration in grains per cubic metre of air. Zero means the model does not detect that pollen; higher values indicate a higher concentration. Sensitivity varies from person to person.',
  );
  String get pollenAvailabilityInfo => text(
    'I pollini sono disponibili soltanto in Europa e durante la stagione pollinica.',
    'Pollen data is available only in Europe and during pollen season.',
  );
  String get environmentalModelNotice => text(
    'Sono stime modellistiche Open-Meteo/CAMS, non misurazioni effettuate dal telefono o da una centralina accanto a te.',
    'These are Open-Meteo/CAMS model estimates, not measurements made by your phone or by a monitor next to you.',
  );
  String environmentalUpdatedAt(String value) =>
      text('Dati riferiti a $value', 'Data time: $value');
  String get pollenUnavailable => text(
    'Dati pollinici non disponibili per questa località.',
    'Pollen data is unavailable for this location.',
  );
  String get favoritesOverview =>
      text('Panoramica preferiti', 'Favorites overview');
  String get openFavoritesOverview => text('Confronta', 'Compare');
  String get currentLocation =>
      text('Usa posizione attuale', 'Use current location');
  String get locationPermissionDenied => text(
    'Permesso di posizione non concesso. Puoi continuare a cercare una città manualmente.',
    'Location permission was not granted. You can still search for a city manually.',
  );
  String get locationUnavailable => text(
    'Posizione non disponibile. Verifica che la localizzazione del dispositivo sia attiva.',
    'Location is unavailable. Check that device location is enabled.',
  );
  String openWeatherDetails(String day, String date) => text(
    'Apri i dettagli meteo di $day, $date',
    'Open weather details for $day, $date',
  );
  String prevalentCondition(String condition) => text(
    'Condizione prevalente: $condition',
    'Prevalent condition: $condition',
  );
  String maximumPrecipitationChance(int probability) => text(
    'Probabilità massima di precipitazioni: $probability%',
    'Maximum chance of precipitation: $probability%',
  );
  String get fromMidnight => text(
    'Dalla mezzanotte alla fine della giornata',
    'From midnight to the end of the day',
  );
  String get fromNow => text(
    'Da questo momento alla fine della giornata',
    'From now until the end of the day',
  );
  String get fromNextHour =>
      text('Dalla prossima ora in avanti', 'From the next hour onward');

  List<String> get quickCities => isEnglish
      ? const [
          'Rome',
          'Milan',
          'London',
          'Paris',
          'Madrid',
          'Berlin',
          'Amsterdam',
          'Brussels',
          'Vienna',
          'Prague',
          'Athens',
          'Lisbon',
          'Dublin',
          'Oslo',
          'Stockholm',
          'Copenhagen',
          'Helsinki',
          'Warsaw',
          'Zurich',
          'New York',
          'Los Angeles',
          'Toronto',
          'Mexico City',
          'Buenos Aires',
          'Rio de Janeiro',
          'Tokyo',
          'Seoul',
          'Beijing',
          'Shanghai',
          'Hong Kong',
          'Singapore',
          'San Francisco',
          'Dubai',
          'Mumbai',
          'Cairo',
          'Sydney',
        ]
      : const [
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
          'Città del Messico',
          'Buenos Aires',
          'Rio de Janeiro',
          'Tokyo',
          'Seul',
          'Pechino',
          'Shanghai',
          'Hong Kong',
          'Singapore',
          'San Francisco',
          'Dubai',
          'Mumbai',
          'Il Cairo',
          'Sydney',
        ];
}

extension AppStringsContext on BuildContext {
  AppStrings get strings => AppStrings(Localizations.localeOf(this));
}
