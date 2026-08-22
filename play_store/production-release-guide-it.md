# Primo aggiornamento in produzione - WeatherApp 1.2.0

Stato al 18 agosto 2026: accesso alla produzione concesso. Questa guida separa le operazioni preparatorie dall'invio finale a Google.

## Fase A - prerequisiti da chiudere

1. Pubblicare `privacy-policy.html` su `https://weather-app-blond-six-70.vercel.app/privacy.html`.
2. Aprire l'URL in una finestra privata e verificare la frase: la webapp non salva la cronologia; soltanto Android mantiene sul dispositivo le ultime cinque città.
3. Completare e inviare la dichiarazione Sicurezza dei dati usando `data-safety-notes-it.md`.
4. Sostituire i vecchi screenshot della scheda Store con i quattro file `phone-*.png` presenti in `assets/screenshots`.
5. Completare pubblico di destinazione, IARC, accesso all'app, annunci, paesi e regioni.

## Fase B - creare la release senza pubblicarla

1. Play Console > WeatherApp > **Testa e rilascia > Produzione**.
2. Se richiesto, scegliere i paesi e le regioni.
3. Premere **Crea nuova release**.
4. Confermare Play App Signing con l'opzione consigliata da Google.
5. Caricare `release/weatherapp-1.2.0+6-release.aab`.
6. Controllare `versionName 1.2.0`, `versionCode 6` e l'assenza di errori sul pacchetto `com.kaonashi98.weatherapp`.
7. Incollare le note italiane e inglesi dai file `release/release-notes-1.2.0-*.txt`.
8. Salvare come bozza e aprire il riepilogo degli errori e avvisi.

## Fase C - controlli e invio

1. Controllare App Bundle Explorer, Pre-launch report e Stato norme.
2. Risolvere ogni errore rosso; leggere e valutare gli avvisi gialli.
3. Verificare scheda Store, email, sito, privacy, categoria Meteo, prezzo Gratis e paesi selezionati.
4. Rivedere il riepilogo della release.
5. Solo dopo una conferma esplicita, premere **Avvia implementazione in produzione** e confermare l'invio in revisione.

L'accesso alla produzione non pubblica automaticamente l'app: consente di creare e inviare una release nel canale Produzione. Google deve comunque esaminarla.
