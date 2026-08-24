import 'package:flutter/widgets.dart';

class AppStrings {
  const AppStrings(this.locale);

  final Locale locale;

  bool get isEnglish => locale.languageCode == 'en';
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
    'Segue automaticamente la lingua del telefono',
    'Automatically follows your phone language',
  );
  String get italian => 'Italiano';
  String get english => 'English';
  String get close => text('Chiudi', 'Close');
  String get search => text('Ricerca', 'Search');
  String get searchTitle => text(
    'Controlla il meteo attuale della tua città',
    'Check the current weather in your city',
  );
  String get searchSubtitle => text(
    'Temperatura, vento, umidità e condizioni attuali in pochi secondi.',
    'Temperature, wind, humidity and current conditions in seconds.',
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
    'WeatherApp non richiede account e non usa sistemi di tracciamento. Il nome della località viene inviato a Open-Meteo; coordinate e dati tecnici vengono trasmessi a Open-Meteo e MET Norway. Icone e immagini atmosferiche sono risorse locali e non generano richieste verso altri fornitori. Le città recenti, quelle aggiunte ai Preferiti e la lingua scelta vengono memorizzate soltanto sul dispositivo. La cronologia può essere cancellata dall’app; i preferiti possono essere rimossi con il pulsante a stella.',
    'WeatherApp does not require an account and does not use tracking systems. The place name is sent to Open-Meteo; coordinates and technical data are sent to Open-Meteo and MET Norway. Weather icons and atmospheric images are local assets and do not generate requests to other providers. Recent cities, Favorites and the selected language are stored only on the device. Recent history can be cleared in the app, and favorites can be removed with the star button.',
  );
  String get sourcesAndLicenses =>
      text('Fonti e licenze', 'Sources and licenses');
  String get sourcesAndLicensesBody => text(
    'Meteo e geocodifica: Open-Meteo, con dati attribuiti secondo CC BY 4.0 e località basate anche su GeoNames. Eventi di sole e luna: MET Norway, dati NLOD 2.0/CC BY 4.0. Icone meteo, logo e immagini atmosferiche sono risorse originali di WeatherApp.',
    'Weather and geocoding: Open-Meteo, with data attributed under CC BY 4.0 and locations also based on GeoNames. Sun and moon events: MET Norway, NLOD 2.0/CC BY 4.0 data. Weather icons, logo and atmospheric images are original WeatherApp assets.',
  );
  String get privacyPolicy => text('Informativa privacy', 'Privacy policy');
  String get weatherDisclaimer => text(
    'Le informazioni meteorologiche sono indicative e non devono essere usate per decisioni di sicurezza o emergenza.',
    'Weather information is indicative and must not be used for safety or emergency decisions.',
  );
  String get enterCity =>
      text('Inserisci il nome di una città.', 'Enter a city name.');
  String get cityTooShort => text(
    'Scrivi almeno 4 lettere, così evitiamo risultati casuali.',
    'Enter at least 4 letters to avoid unrelated results.',
  );
  String get noConnection => text(
    'Nessuna connessione. Collega il dispositivo a Internet per consultare il meteo.',
    'No connection. Connect your device to the Internet to check the weather.',
  );
  String get serviceUnavailable => text(
    'Il servizio meteo non è disponibile. Riprova tra poco.',
    'The weather service is unavailable. Please try again shortly.',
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
  String get cityNotFound => text(
    'Città non trovata. Controlla il nome oppure prova con un nome più specifico.',
    'City not found. Check the name or try a more specific search.',
  );
  String get favoriteSaveFailed =>
      text('Impossibile salvare i preferiti.', 'Unable to save favorites.');
  String get location => text('Località', 'Location');
  String get addFavorite => text('Aggiungi ai preferiti', 'Add to favorites');
  String get removeFavorite =>
      text('Rimuovi dai preferiti', 'Remove from favorites');
  String get now => text('ADESSO', 'NOW');
  String get forecasts => text('PREVISIONI', 'FORECAST');
  String get modelData =>
      text('Dati e previsioni modellistiche:', 'Data and model forecasts:');
  String get astronomy => text('· astronomia:', '· astronomy:');
  String get next24Hours => text('Prossime 24 ore', 'Next 24 hours');
  String get next7Days => text('Prossimi 7 giorni', 'Next 7 days');
  String get changeCity => text('Cambia città', 'Change city');
  String get back => text('Indietro', 'Back');
  String get dailyDetails => text('Dettagli giornalieri', 'Daily details');
  String get dayPeriods => text('Fasce della giornata', 'Times of day');
  String get allData => text('Tutti i dati', 'All data');
  String get feelsLike => text('Percepita', 'Feels like');
  String get expectedAccumulation =>
      text('Accumulo previsto', 'Expected accumulation');
  String get averageHumidity => text('Umidità media', 'Average humidity');
  String get averageCloudCover =>
      text('Nuvolosità media', 'Average cloud cover');
  String get maximumWind => text('Vento massimo', 'Maximum wind');
  String get maximumGusts => text('Raffiche massime', 'Maximum gusts');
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
  String get sunrise => text('Alba sole', 'Sunrise');
  String get sunset => text('Tramonto sole', 'Sunset');
  String get moonrise => text('Alba luna', 'Moonrise');
  String get moonset => text('Tramonto luna', 'Moonset');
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
  String get updatingWeather =>
      text('Aggiorno il meteo in tempo reale...', 'Updating live weather...');
  String get openLinkFailed =>
      text('Impossibile aprire il collegamento.', 'Unable to open the link.');
  String get morning => text('Mattina', 'Morning');
  String get evening => text('Sera', 'Evening');
  String get today => text('Oggi', 'Today');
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
  String get chanceOf => text('possibilità di', 'chance of');
  String openWeatherDetails(String day, String date) => text(
    'Apri i dettagli meteo di $day, $date',
    'Open weather details for $day, $date',
  );
  String prevalentCondition(String condition) =>
      text('Condizione prevalente: $condition', 'Main condition: $condition');
  String maximumPrecipitationChance(int probability) => text(
    'Probabilità massima di precipitazioni: $probability%',
    'Maximum chance of precipitation: $probability%',
  );
  String possibleEvent(String event, int probability) => text(
    'Evento possibile: $event, $probability%',
    'Possible event: $event, $probability%',
  );
  String get possibleEventLabel => text('Evento possibile', 'Possible event');
  String get possibleSnow => text('Neve possibile', 'Possible snow');
  String get possibleShowers => text('Rovesci possibili', 'Possible showers');
  String get possibleRain => text('Pioggia possibile', 'Possible rain');
  String get possibleThunderstorm =>
      text('Temporale possibile', 'Possible thunderstorm');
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
          'Sydney',
          'San Francisco',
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
          'Seoul',
          'Pechino',
          'Shanghai',
          'Hong Kong',
          'Singapore',
          'Sydney',
          'San Francisco',
        ];
}

extension AppStringsContext on BuildContext {
  AppStrings get strings => AppStrings(Localizations.localeOf(this));
}
