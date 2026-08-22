# Checklist di rilascio WeatherApp

## Identità e firma

- [x] Application ID definitivo: `com.kaonashi98.weatherapp`.
- [x] Nome sviluppatore: Nicola Zingaro.
- [x] Email pubblica: nicolazingaro.dev@gmail.com.
- [x] Upload key RSA 4096 generata in un file `.jks` privato e ignorato da Git.
- [x] `android/key.properties` configurato con credenziali casuali robuste e ignorato da Git.
- [ ] Conservare keystore e password in almeno due backup cifrati.
- [ ] Abilitare Play App Signing.

## Privacy e licenze

- [x] Informativa completata con identità e contatti.
- [x] Pagina HTML aggiornata pronta in `play_store/privacy-policy.html`.
- [ ] Ripubblicare `play_store/privacy-policy.html` sulla pagina HTTPS `https://weather-app-blond-six-70.vercel.app/privacy.html` e verificarla in una finestra privata.
- [ ] Inserire lo stesso URL nella Play Console.
- [x] Accesso a privacy, fonti e licenze reintrodotto sotto l'elenco delle città e verificato sull'emulatore.
- [ ] Compilare e verificare la dichiarazione Data safety.
- [x] Uso gratuito non commerciale e attribuzione Open-Meteo verificati il 28 luglio 2026; monitorare i limiti del servizio.
- [x] Diritti di logo e immagini atmosferiche confermati dal proprietario.

## Scheda Play Store

- [x] Icona Play 512 × 512 PNG, massimo 1 MB.
- [x] Feature graphic 1024 × 500 PNG/JPEG.
- [x] Otto screenshot aggiornati (quattro IT e quattro EN) catturati dalla build release 1.2.0+6 e verificati visivamente il 22 agosto 2026; set finali in `assets/screenshots/it` e `assets/screenshots/en`.
- [x] Descrizioni italiana e inglese complete e nei limiti Google Play.
- [x] Categoria Meteo e contatti sviluppatore definiti.
- [x] Dichiarazione annunci prevista: No.
- [x] Prezzo: gratuita; nessuna pubblicità o acquisto in-app.
- [ ] Completare target audience e questionario IARC.
- [ ] Scegliere paesi e distribuzione.

## Verifica tecnica

- [x] Formattazione verificata, `flutter analyze` senza problemi e tutti gli 80 test superati sulla candidata 1.2.0+6.
- [x] Android `lintRelease` corretto: nessun errore applicativo; il falso positivo `PropertyEscape` sul `local.properties` generato da Flutter è escluso esplicitamente.
- [x] `flutter build appbundle --release` — AAB definitivo 1.2.0+6 rigenerato il 22 agosto 2026.
- [x] Firma AAB e certificato upload verificati; certificato pubblico esportato.
- [x] Target API 36 e allineamento 16 KB verificati sugli artefatti release.
- [x] APK release x86_64 installato e verificato visivamente sull'emulatore, anche a 720 × 1280 con font di sistema al 160%.
- [x] Layout verificato da test automatici su sei formati di schermo e font da 1x a 2x.
- [x] Ricerca con suggerimenti, meteo reale e font grandi provati sulla build release.
- [ ] Installare una build generata da Play Internal Testing su almeno un telefono reale.
- [ ] Provare errori di rete e rotazione su telefono reale.

## Pubblicazione

- [ ] Caricare l'AAB in Internal testing.
- [ ] Controllare Pre-launch report e App Bundle Explorer.
- [ ] Correggere eventuali avvisi Play Console.
- [x] Test chiuso completato con 12 tester e accesso alla produzione concesso da Google Play il 18 agosto 2026.
- [x] Note, hash e pacchetto definitivo della versione 1.2.0+6 verificati.
- [ ] Promuovere in produzione solo dopo esito positivo dei controlli.
