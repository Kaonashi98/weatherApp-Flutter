# Compilazione Data safety - WeatherApp 1.2.0

Questa scheda descrive la versione `1.2.0+6` verificata il 22 agosto 2026. Le indicazioni sono state ricontrollate sulla guida ufficiale Google Play relativa alla sezione Sicurezza dei dati. Ricontrollare comunque le domande mostrate dalla Play Console prima dell'invio, perché Google può aggiornarne la formulazione.

## Comportamento verificato

- Nessun account, pubblicità, acquisto, analytics o tracking.
- Nessun permesso GPS e nessun accesso alla posizione del dispositivo.
- Unico permesso funzionale: Internet.
- Il testo della città cercata viene trasmesso a Open-Meteo.
- Le coordinate della città scelta vengono trasmesse a Open-Meteo e MET Norway.
- I fornitori ricevono l'indirizzo IP e possono conservarlo nei log tecnici secondo le loro policy.
- Le ultime cinque città sono conservate soltanto sul dispositivo e cancellabili dall'app.
- Le città aggiunte ai Preferiti e la lingua scelta sono conservate soltanto sul dispositivo.
- Backup cloud e trasferimento dei dati dell'app verso un altro dispositivo sono esclusi esplicitamente nella configurazione Android.
- Tutte le richieste usano HTTPS.

## Risposte consigliate nella Console

### Panoramica

- L'app raccoglie o condivide tipi di dati utente richiesti? **Sì**.
- Tutti i dati raccolti sono cifrati durante il trasferimento? **Sì**.
- Gli utenti possono richiedere l'eliminazione dei dati? **No** per i log tecnici conservati autonomamente dai fornitori. La cronologia locale è eliminabile dall'app, cancellando i dati o disinstallando.
- Condivisione con terze parti: **No** per il testo della città inviato in seguito alla specifica azione di ricerca o selezione avviata dall'utente, applicando l'eccezione Google per l'azione avviata dall'utente. Non basarsi sull'eccezione "fornitore di servizio": essa richiede che il soggetto elabori i dati per conto dello sviluppatore e secondo le sue istruzioni, condizione che non è stata dimostrata per questi servizi pubblici.

### Attività nell'app - Cronologia delle ricerche in-app

- Raccolto: **Sì**.
- Condiviso: **No** secondo l'eccezione per la specifica azione avviata dall'utente, che si aspetta l'invio della città per ricevere il meteo richiesto.
- Trattamento effimero: **No**, in modo conservativo, perché i fornitori possono conservare log tecnici.
- Obbligatorio o facoltativo: **Obbligatorio per usare la ricerca meteo**.
- Finalità: **Funzionalità dell'app**.

### Posizione

- Posizione approssimativa: **No**, in base al comportamento verificato. WeatherApp non usa GPS o altre fonti per determinare la posizione fisica dell'utente; la città cercata può essere qualunque località e non equivale alla posizione dell'utente. Il solo fatto che un server riceva l'IP per instradamento, sicurezza o log tecnici non trasforma automaticamente l'IP in posizione approssimativa: Google richiede di dichiararlo come posizione quando viene usato per determinarla.
- Posizione precisa: **No**.

Se in futuro un fornitore userà l'IP per inferire la posizione fisica, oppure verrà aggiunto il GPS, questa sezione e la privacy policy dovranno essere aggiornate prima di distribuire tale versione.

### Dati che non risultano raccolti dall'app

- nome, email, telefono o indirizzo dell'utente;
- posizione precisa;
- informazioni finanziarie o sanitarie;
- contatti, foto, video, audio o file;
- messaggi;
- cronologia web;
- app installate;
- crash log, diagnostica o analytics;
- identificatori pubblicitari o persistenti del dispositivo.

## Note interpretative verificate

- La cronologia delle ultime cinque città, i Preferiti e la lingua scelta, trattati esclusivamente sul dispositivo, non sono di per sé una raccolta da dichiarare nella scheda Data safety.
- Il testo della ricerca è invece trasmesso fuori dal dispositivo a Open-Meteo e va dichiarato come **Attività nell'app - Cronologia delle ricerche in-app**.
- Le coordinate della città selezionata descrivono il luogo richiesto per il meteo, non necessariamente la posizione fisica dell'utente.
- Non selezionare il badge relativo alla possibilità di richiedere la cancellazione: WeatherApp può cancellare la cronologia locale, ma non controlla i log tecnici conservati autonomamente da tutti i fornitori.

## Coerenza richiesta

Prima dell'invio verificare che la pagina pubblica `https://weather-app-blond-six-70.vercel.app/privacy.html` corrisponda a `play_store/privacy-policy.html` e dichiari Recenti, Preferiti, lingua locale e assenza di sincronizzazione tra dispositivi.
