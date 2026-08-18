# Guida operativa Play Console — WeatherApp

## 1. Crea l'app

- Nome app: `WeatherApp`
- Lingua predefinita: Italiano (`it-IT`)
- Tipo: App
- Gratuita o a pagamento: Gratuita
- Application ID del bundle: `com.kaonashi98.weatherapp`
- Prima versione pubblica: `1.0.0` (`versionCode 4`, successivo alle build del test chiuso)

## 2. Presenza nello Store

- Categoria: Meteo
- Email assistenza: `nicolazingaro.dev@gmail.com`
- Sito: `https://weather-app-blond-six-70.vercel.app/`
- Privacy policy: `https://weather-app-blond-six-70.vercel.app/privacy.html`
- Nome sviluppatore: Nicola Zingaro

Copia nome, descrizione breve e descrizione completa da `listing-it.md`.

Carica:

- `assets/play-icon-512x512.png`
- `assets/feature-graphic-1024x500-24bit.png`
- `assets/screenshots/phone-01-search-1350x2400.png`
- `assets/screenshots/phone-02-roma-weather-1350x2400.png`
- `assets/screenshots/phone-03-astronomy-1350x2400.png`
- `assets/screenshots/phone-04-london-weather-1350x2400.png`

Questi quattro file sono in rapporto 9:16 e conservano integralmente le catture
native 1080×2400 del Pixel 8, centrate senza ritagli e senza modificare la
risoluzione dell'emulatore. I file `1080x1920` precedenti non vanno ricaricati.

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
- cronologia delle località conservata soltanto sul dispositivo e cancellabile dall'app;
- icone meteo originali incorporate localmente, senza richieste a servizi esterni;

Non selezionare “nessun dato raccolto”: il testo della ricerca viene trasmesso fuori dal dispositivo e va dichiarato come “Attività nell'app / cronologia delle ricerche in-app” per finalità “Funzionalità dell'app”. Non dichiarare posizione approssimativa o precisa in base al comportamento attuale: la città scelta non è la posizione fisica dell'utente e i fornitori dichiarano l'IP per esigenze tecniche, non per determinare la posizione. Non dichiarare identificatori del dispositivo senza evidenza che un identificatore persistente venga raccolto. Le risposte finali devono restare coerenti con `data-safety-notes-it.md` e con la privacy policy.

## 5. Play App Signing e release

- Accettare Play App Signing con la chiave generata da Google (opzione predefinita consigliata).
- Caricare `release/weatherapp-1.0.0+4-release.aab`.
- Incollare il contenuto di `release/release-notes-1.0.0-it.txt` nelle note di rilascio italiane.
- Dopo il caricamento, confrontare il certificato upload e l'hash con `release/release-info-1.0.0.txt`.

## 6. Test completato e accesso alla produzione

Il test chiuso con 12 tester è stato completato e Google Play ha concesso l'accesso alla produzione il 18 agosto 2026. Non occorre creare una nuova richiesta di accesso.

## 7. Ordine operativo per la prima release in produzione

1. Pubblicare `privacy-policy.html` all'URL dichiarato e verificare da una finestra privata che il testo distingua webapp e Android.
2. In **Norme e programmi > Contenuti dell'app**, completare prima Sicurezza dei dati, accesso all'app, annunci, pubblico di destinazione, classificazione dei contenuti e ogni altra dichiarazione obbligatoria.
3. In **Presenta nello Store > Schede dello Store**, sostituire i quattro vecchi screenshot con i PNG elencati nella sezione 2 e completare testi, icona, immagine in evidenza e contatti.
4. In **Testa e rilascia > Produzione**, scegliere **Crea nuova release** e lasciare attiva Play App Signing.
5. Caricare `release/weatherapp-1.0.0+4-release.aab`, verificare che la Console mostri versione `1.0.0` e codice `4`, quindi inserire le note italiane da `release/release-notes-1.0.0-it.txt`.
6. Correggere tutti gli errori bloccanti e controllare eventuali avvisi in App Bundle Explorer, Pre-launch report e Stato norme.
7. Scegliere i paesi e le regioni di distribuzione e verificare che il prezzo resti **Gratis**.
8. Salvare la release come bozza e rileggere il riepilogo. Il comando finale **Avvia implementazione in produzione** rende la release soggetta a revisione e non va premuto finché tutti i controlli non sono verdi.
9. Dopo l'approvazione, installare la build distribuita da Google Play su almeno un telefono reale e provare ricerca, rete assente, rotazione, font grandi, alba/tramonto e più condizioni meteo.

## 8. Backup obbligatorio della firma

Non caricare mai su Git, email o servizi non cifrati:

- `android/keystore/weatherapp-upload.jks`
- `android/key.properties`

Copiare entrambi i file insieme in almeno due posizioni cifrate separate, ad esempio un archivio cifrato su unità esterna e un archivio cifrato cloud. Verificare che le copie siano leggibili prima di eliminare o modificare gli originali.
