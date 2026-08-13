# WeatherApp Flutter

Applicazione meteo Android realizzata in Flutter. Consente di cercare una località, visualizzare le condizioni meteorologiche attuali e mostrare informazioni astronomiche locali con una UI responsive e animazioni coerenti con le condizioni meteo.

## Funzionalità

- Ricerca manuale con suggerimenti di località privi di duplicati tecnici.
- Località omonime distinte nei risultati di ricerca e mostrate in forma compatta come città, regione e Paese dopo la selezione.
- Selezione rapida delle città più comuni.
- Cronologia delle città cercate salvata soltanto sul dispositivo, senza doppioni, con accesso rapido e comando di cancellazione.
- Temperatura, umidità, vento, ora locale e dati di sole e luna.
- Temi e animazioni per sereno, nuvoloso, pioggia, neve, nebbia, temporale, alba e tramonto.
- Gestione esplicita di assenza di rete, servizio non disponibile e località non trovata.
- Prevenzione delle risposte di rete obsolete: una ricerca precedente non può sovrascrivere quella più recente.
- Layout adattivo per telefono, tablet e desktop.

## Architettura

```text
lib/
  main.dart                    Avvio e tema Material
  models/weather_models.dart   Modelli immutabili della UI
  services/recent_cities_store.dart Memoria locale delle città recenti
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

I test coprono i casi di connessione assente, località non trovata, indisponibilità del servizio, deduplicazione delle località, cronologia locale e interazioni principali della schermata iniziale.

## Note per la release

I materiali di lavoro per Google Play sono in `play_store/`. L'accesso a privacy, fonti e licenze è disponibile sotto l'elenco delle città, senza alterare l'interfaccia originale ripristinata.

L'application ID definitivo è `com.kaonashi98.weatherapp`. La chiave privata di caricamento e il file `android/key.properties` sono configurati e ignorati da Git. La privacy policy è pubblicata all'indirizzo `https://weather-app-blond-six-70.vercel.app/privacy.html`.

Per ogni nuova release su Google Play occorre aumentare il numero di build nel `pubspec.yaml` e generare un nuovo App Bundle firmato. I file di firma privati restano esclusi da Git.
