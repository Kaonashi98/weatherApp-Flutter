# Compilazione Data safety - WeatherApp 1.0.0

Questa scheda descrive la versione `1.0.0+3` verificata il 13 agosto 2026. Ricontrollare le domande mostrate dalla Play Console prima dell'invio, perché Google può aggiornarne la formulazione.

## Comportamento verificato

- Nessun account, pubblicità, acquisto, analytics o tracking.
- Nessun permesso GPS e nessun accesso alla posizione del dispositivo.
- Unico permesso funzionale: Internet.
- Il testo della città cercata viene trasmesso a Open-Meteo.
- Le coordinate della città scelta vengono trasmesse a Open-Meteo e MET Norway.
- I fornitori ricevono l'indirizzo IP e possono conservarlo nei log tecnici secondo le loro policy.
- Le ultime cinque città sono conservate soltanto sul dispositivo e cancellabili dall'app.
- Tutte le richieste usano HTTPS.

## Risposte consigliate nella Console

### Panoramica

- L'app raccoglie o condivide tipi di dati utente richiesti? **Sì**.
- Tutti i dati raccolti sono cifrati durante il trasferimento? **Sì**.
- Gli utenti possono richiedere l'eliminazione dei dati? **No** per i log tecnici conservati autonomamente dai fornitori. La cronologia locale è eliminabile dall'app, cancellando i dati o disinstallando.
- Condivisione con terze parti: **No**, se Open-Meteo e MET Norway vengono dichiarati come fornitori che elaborano i dati esclusivamente per erogare la funzione richiesta. Verificare che questa interpretazione resti coerente con i termini correnti dei fornitori.

### Attività nell'app - Cronologia delle ricerche in-app

- Raccolto: **Sì**.
- Condiviso: **No** secondo l'eccezione per fornitori di servizio.
- Trattamento effimero: **No**, in modo conservativo, perché i fornitori possono conservare log tecnici.
- Obbligatorio o facoltativo: **Obbligatorio per usare la ricerca meteo**.
- Finalità: **Funzionalità dell'app**.

### Posizione - Posizione approssimativa

Se la Console considera l'indirizzo IP ricevuto dai fornitori come posizione approssimativa inferita:

- Raccolto: **Sì**.
- Condiviso: **No** secondo l'eccezione per fornitori di servizio.
- Trattamento effimero: **No**, in modo conservativo.
- Obbligatorio o facoltativo: **Obbligatorio per la comunicazione di rete**.
- Finalità: **Funzionalità dell'app** e, soltanto se indicato nelle policy del fornitore, **Prevenzione frodi, sicurezza e conformità**.

Non dichiarare posizione precisa: WeatherApp non usa GPS e la città scelta dall'utente non rappresenta necessariamente la posizione fisica dell'utente.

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

## Coerenza richiesta

Prima dell'invio verificare che la pagina pubblica `https://weather-app-blond-six-70.vercel.app/privacy.html` dichiari la cronologia locale. La versione online precedente al 13 agosto 2026 conteneva un testo obsoleto e non deve essere usata per la revisione.
