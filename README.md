# WeatherApp Flutter

Applicazione meteo Android realizzata in Flutter. Consente di cercare una località, visualizzare le condizioni meteorologiche attuali e mostrare informazioni astronomiche locali con una UI responsive e animazioni coerenti con le condizioni meteo.

## Funzionalità

- Ricerca manuale con suggerimenti di località privi di duplicati tecnici.
- Località omonime distinte nei risultati di ricerca e mostrate in forma compatta come città, regione e Paese dopo la selezione.
- Selezione rapida delle città più comuni.
- Cronologia delle città cercate salvata soltanto sul dispositivo, senza doppioni, con accesso rapido e comando di cancellazione.
- Città preferite salvate soltanto sul dispositivo e richiamabili dalla ricerca.
- Temperatura, umidità, vento, ora locale e dati di sole e luna.
- Previsioni orarie per le prossime 24 ore con temperatura e probabilità di pioggia.
- Previsioni giornaliere per 7 giorni con minime, massime, condizioni e probabilità di pioggia.
- Temi e animazioni per sereno, nuvoloso, pioggia, neve, nebbia, temporale, alba e tramonto.
- Gestione esplicita di assenza di rete, servizio non disponibile e località non trovata.
- Prevenzione delle risposte di rete obsolete: una ricerca precedente non può sovrascrivere quella più recente.
- Layout adattivo per telefono, tablet e desktop.
- Italiano e inglese con selezione automatica dalla lingua del dispositivo.
- Impostazioni della lingua con scelta Sistema, Italiano o English salvata sul dispositivo.

## Architettura

```text
lib/
  main.dart                    Avvio e tema Material
  models/weather_models.dart   Modelli immutabili della UI
  services/recent_cities_store.dart Memoria locale delle città recenti
  services/favorite_cities_store.dart Memoria locale delle città preferite
  services/app_language_store.dart Preferenza locale della lingua
  services/weather_service.dart Integrazione API e trasformazione dati
  screens/weather_screen.dart  Stato e interazioni della schermata
  widgets/weather_scene.dart   Sfondo e animazioni meteo
```

L'app usa Open-Meteo per geocoding e condizioni correnti, e MET Norway Sunrise API per gli eventi di sole e luna. Le icone meteo sono una famiglia grafica originale creata appositamente per WeatherApp e inclusa negli asset locali, quindi non richiedono servizi esterni durante l'uso. Se i dati astronomici non sono temporaneamente disponibili, le condizioni meteo principali vengono comunque mostrate.

## Avvio locale

```powershell
flutter pub get
flutter run
```

## Test

```powershell
flutter analyze
flutter test
```

I test coprono i casi di connessione assente, località non trovata, indisponibilità del servizio, deduplicazione delle località, cronologia locale, preferiti, lingua automatica e manuale, previsioni orarie e giornaliere e interazioni principali della schermata iniziale.

`test/responsive_layout_test.dart` ripete la schermata iniziale su sei formati di schermo con i caratteri di sistema da 1x a 2x e fallisce se compare un overflow, se la ricerca finisce fuori dalla piega o se le città non sono raggiungibili: è il test che protegge le soglie dell'intestazione in `weather_screen.dart`, da ritarare se ne cambiano testi o stili. `test/lifecycle_test.dart` verifica che l'orologio interno si fermi con l'app in background e che la schermata non chiuda un servizio meteo ricevuto dall'esterno.

## Note per la release

I materiali di lavoro per Google Play sono in `play_store/`. L'accesso a privacy, fonti e licenze è disponibile sotto l'elenco delle città, senza alterare l'interfaccia originale ripristinata.

L'application ID definitivo è `com.kaonashi98.weatherapp`. La chiave privata di caricamento e il file `android/key.properties` sono configurati e ignorati da Git. La privacy policy bilingue aggiornata è pronta in `play_store/privacy-policy.html` e va pubblicata all'indirizzo `https://weather-app-blond-six-70.vercel.app/privacy.html` prima dell'invio a Google Play. Il testo pubblico deve dichiarare Recenti, Preferiti, lingua locale e assenza di sincronizzazione tra dispositivi.

Per ogni nuova release su Google Play occorre aumentare il numero di build nel `pubspec.yaml` e generare un nuovo App Bundle firmato. I file di firma privati restano esclusi da Git.
