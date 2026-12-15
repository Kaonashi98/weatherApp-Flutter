<p align="center">
  <img src="assets/images/weatherapp-logo-cropped.png" alt="WeatherApp" width="320">
</p>

# WeatherApp per Android

[Google Play](https://play.google.com/store/apps/details?id=com.kaonashi98.weatherapp) · [Informativa sulla privacy](https://weather-app-blond-six-70.vercel.app/privacy.html) · [Versione 1.6.1](https://github.com/Kaonashi98/weatherApp-Flutter/tree/v1.6.1)

Ho sviluppato WeatherApp in Flutter per consultare le previsioni di una città nel suo fuso orario. Se a Roma sono le 22 e cerchi Tokyo, il riepilogo della giornata, le fasce orarie e le date dei grafici seguono l’ora di Tokyo.

## Cosa puoi fare

- **Organizza le località.** Cerca una città, scegli quella da aprire all’avvio e scorri tra i preferiti. Puoi anche confrontarli in un’unica schermata.
- **Pianifica la giornata.** Confronta mattina, pomeriggio e sera. Per le precipitazioni puoi vedere la probabilità e le quantità previste nelle prossime 24 ore.
- **Esplora le previsioni.** Scorri sui grafici per leggere i valori orari fino a 72 ore e apri il dettaglio dei prossimi 7 giorni.
- **Consulta i dati locali.** Quando disponibili, trovi qualità dell’aria, pollini, indice UV, orari di alba e tramonto ed eventi lunari.
- **Ritrova le previsioni offline.** Le previsioni salvate restano consultabili per 24 ore dal download. L’orario dell’ultimo aggiornamento ti permette di riconoscere i dati già scaricati.

L’app supporta italiano e inglese, unità metriche e imperiali. Gli sfondi animati cambiano con il meteo e l’ora locale.

## Novità della 1.6.1

Su schermi stretti o con caratteri ingranditi, i comandi della località passano alla riga successiva quando lo spazio è insufficiente. I titoli delle schede mantengono le parole intere. I test di regressione coprono entrambe le lingue con diverse larghezze e dimensioni del testo.

## Avvio in locale

Servono Flutter 3.44 o successivo con Dart 3.12.2 o successivo della serie 3, Android SDK 36, JDK 17 e un dispositivo o emulatore Android 7.0 (API 24) o successivo.

```sh
git clone https://github.com/Kaonashi98/weatherApp-Flutter.git
cd weatherApp-Flutter
flutter pub get
flutter run
```

La build di debug usa il suffisso `.debug` e può convivere con l’app installata da Google Play. Per avviarla non servono chiavi di firma personali.

## Verifiche

```sh
flutter analyze
flutter test
flutter build apk --debug
```

I test Flutter verificano anche la gestione dei cambi di data e dell’ora legale, le risposte di rete fuori ordine, la validità della cache e la resa delle schermate con testo ingrandito.

## Struttura del progetto

| Percorso | Responsabilità |
| --- | --- |
| [lib/screens](lib/screens) | Ricerca, dettaglio meteo e navigazione |
| [lib/widgets](lib/widgets) | Grafici, riepilogo della giornata, animazioni e componenti adattivi |
| [lib/services](lib/services) | Chiamate HTTP, cache, preferenze e comunicazione con Android |
| [lib/models](lib/models) | Modelli dei dati meteorologici |
| [lib/l10n](lib/l10n) | Testi in italiano e inglese |
| [android/app/src/main/kotlin](android/app/src/main/kotlin) | Posizione su richiesta e widget nativo per la schermata Home |
| [test](test) e [android/app/src/test](android/app/src/test) | Test Flutter e test nativi Android |

## Dati e privacy

La ricerca manuale funziona senza permessi di localizzazione. Se scegli di usare la posizione attuale, Android fornisce la posizione approssimativa. Il widget mostra l’ultima località consultata. Se attivi l’aggiornamento automatico, il widget invia periodicamente a Open-Meteo le coordinate salvate anche ad app chiusa, senza rilevare nuovamente la posizione.

Le ricerche delle città e le coordinate necessarie alle previsioni sono inviate a [Open-Meteo](https://open-meteo.com/). I dati ambientali provengono anche da [Copernicus CAMS](https://atmosphere.copernicus.eu/) tramite Open-Meteo. Per i nomi geografici l’app usa anche [GeoNames](https://www.geonames.org/) e [Unicode CLDR](https://cldr.unicode.org/).

Le previsioni sono stime e possono cambiare. Per allerte ed emergenze consulta le autorità competenti.
