# Guida operativa Play Console — WeatherApp

## 1. Identità dell'app e aggiornamento

- Nome app: `WeatherApp`
- Lingua predefinita: Italiano (`it-IT`)
- Tipo: App
- Gratuita o a pagamento: Gratuita
- Application ID del bundle: `com.kaonashi98.weatherapp`
- Aggiornamento corrente: `1.2.0` (`versionCode 6`)

## 2. Presenza nello Store

- Categoria: Meteo
- Email assistenza: `nicolazingaro.dev@gmail.com`
- Sito: `https://weather-app-blond-six-70.vercel.app/`
- Privacy policy: `https://weather-app-blond-six-70.vercel.app/privacy.html`
- Nome sviluppatore: Nicola Zingaro

Copia nome, descrizione breve e descrizione completa da `listing-it.md`.

Per la scheda italiana carica:

- `assets/play-icon-512x512.png`
- `assets/feature-graphic-1024x500-24bit.png`
- `assets/screenshots/it/01-search-1350x2400.png`
- `assets/screenshots/it/02-settings-1350x2400.png`
- `assets/screenshots/it/03-current-weather-1350x2400.png`
- `assets/screenshots/it/04-forecast-1350x2400.png`

Per la scheda inglese usa gli omologhi presenti in `assets/screenshots/en`.
I due set sono in rapporto 9:16 e conservano integralmente le catture native
1080×2400 del Pixel 8, centrate senza ritagli. I vecchi screenshot non devono
essere ricaricati.

## 3. Contenuti dell'app

- Norme sulla privacy: inserire l'URL HTTPS indicato sopra.
- Accesso all'app: tutte le funzionalità sono disponibili senza accesso speciale.
- Annunci: No, l'app non contiene annunci.
- App governativa: No.
- Funzionalità finanziarie: Nessuna.
- Salute: Nessuna funzionalità sanitaria.
- Account: l'app non permette di creare account; la dichiarazione di eliminazione account non si applica.
- Pubblico: l'app è un servizio meteo generale e non è progettata specificamente per bambini. Selezionare le fasce effettivamente desiderate; proposta prudente: 13 anni e oltre.
- IARC: nessuna violenza, sessualità, linguaggio volgare, droghe, gioco d'azzardo, acquisti, contenuti generati dagli utenti o comunicazione tra utenti.

## 4. Data safety — bozza conservativa

Usare `data-safety-notes-it.md` durante la compilazione e controllare le definizioni mostrate dalla Console.

Comportamento dell'app:

- nessun account, analytics, tracking, pubblicità, acquisto o GPS;
- unico permesso Android: Internet;
- testo della città inviato a Open-Meteo;
- coordinate della località scelta inviate a Open-Meteo e MET Norway;
- IP e dati tecnici ricevuti dai due fornitori per erogare il servizio;
- dati trasmessi tramite HTTPS;
- cronologia delle ultime cinque località conservata soltanto sul dispositivo e cancellabile dall'app;
- Preferiti e lingua scelta conservati soltanto sul dispositivo;
- backup cloud e trasferimento verso un altro dispositivo esclusi dalla configurazione Android;
- icone meteo originali incorporate localmente, senza richieste a servizi esterni;

Non selezionare “nessun dato raccolto”: il testo della ricerca viene trasmesso fuori dal dispositivo e va dichiarato come “Attività nell'app / cronologia delle ricerche in-app” per finalità “Funzionalità dell'app”. Non dichiarare posizione approssimativa o precisa in base al comportamento attuale: la città scelta non è la posizione fisica dell'utente e i fornitori dichiarano l'IP per esigenze tecniche, non per determinare la posizione. Non dichiarare identificatori del dispositivo senza evidenza che un identificatore persistente venga raccolto. Le risposte finali devono restare coerenti con `data-safety-notes-it.md` e con la privacy policy.

## 5. Play App Signing e release

- Accettare Play App Signing con la chiave generata da Google (opzione predefinita consigliata).
- Caricare `release/weatherapp-1.2.0+6-release.aab`.
- Incollare i contenuti di `release/release-notes-1.2.0-it.txt` e `release/release-notes-1.2.0-en.txt` nelle rispettive lingue.
- Dopo il caricamento, confrontare certificato upload e hash con `release/release-info-1.2.0.txt`.

## 6. Test completato e accesso alla produzione

Il test chiuso con 12 tester è stato completato e Google Play ha concesso l'accesso alla produzione il 18 agosto 2026. Non occorre creare una nuova richiesta di accesso.

## 7. Ordine operativo per il primo aggiornamento in produzione

1. Pubblicare `privacy-policy.html` all'URL dichiarato e verificare da una finestra privata che il testo distingua webapp e Android.
2. In **Norme e programmi > Contenuti dell'app**, completare prima Sicurezza dei dati, accesso all'app, annunci, pubblico di destinazione, classificazione dei contenuti e ogni altra dichiarazione obbligatoria.
3. In **Presenta nello Store > Schede dello Store**, sostituire i quattro vecchi screenshot con i PNG elencati nella sezione 2 e completare testi, icona, immagine in evidenza e contatti.
4. In **Testa e rilascia > Produzione**, scegliere **Crea nuova release** e lasciare attiva Play App Signing.
5. Caricare `release/weatherapp-1.2.0+6-release.aab`, verificare che la Console mostri versione `1.2.0` e codice `6`, quindi inserire le note italiane e inglesi dai file `release-notes-1.2.0-*.txt`.
6. Correggere tutti gli errori bloccanti e controllare eventuali avvisi in App Bundle Explorer, Pre-launch report e Stato norme.
7. Scegliere i paesi e le regioni di distribuzione e verificare che il prezzo resti **Gratis**.
8. Salvare la release come bozza e rileggere il riepilogo. Il comando finale **Avvia implementazione in produzione** rende la release soggetta a revisione e non va premuto finché tutti i controlli non sono verdi.
9. Dopo l'approvazione, installare la build distribuita da Google Play su almeno un telefono reale e provare ricerca, rete assente, rotazione, font grandi, alba/tramonto e più condizioni meteo.

## 8. Backup obbligatorio della firma

Non caricare mai su Git, email o servizi non cifrati:

- `android/keystore/weatherapp-upload.jks`
- `android/key.properties`

Copiare entrambi i file insieme in almeno due posizioni cifrate separate, ad esempio un archivio cifrato su unità esterna e un archivio cifrato cloud. Verificare che le copie siano leggibili prima di eliminare o modificare gli originali.
