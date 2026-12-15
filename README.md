# Tactical Radio

Radio tattica PTT self-hosted per Android e iOS. L'app si collega a un relay Docker sul tuo Umbrel (o a qualsiasi host Docker) e offre canali, push-to-talk, messaggi cifrati, posizione live, mappa e SOS. Nessun servizio cloud proprietario: il relay è tuo, le chiavi dei canali restano sui telefoni.

> **Stato**: app 1.7.0, relay 1.7.0. Radio da campo in stile FIELD scuro con controlli audio reali (muto, volume, squelch, monitor, scan), mappe online/offline, notifiche locali e centro notifiche, collegamento solo HTTPS/WSS. Il relay è un centro operativo web in stile FIELD scuro con mappa live, dispatch CAD, esiti di chiusura, unità consigliate, zone di allerta, registro attività, rapporti e statistiche, roster, SOS, chat e PTT dal browser, più operatori multi-dispositivo e QR per ogni dispositivo. Verificato con `flutter analyze`, test client e test end-to-end del relay; build native e consegna FCM reale richiedono SDK, firma e un progetto Firebase esterni al repository.

## Funzioni

- **PTT reale** con PCM16 mono 16 kHz, frame da 40 ms e più operatori in trasmissione contemporanea, miscelati sul dispositivo.
- **Canali aperti** senza chiave: chi è connesso al relay può parlare e scrivere. Il roster mostra solo gli operatori online.
- **E2EE opzionale**: AES-256-GCM lato dispositivo per i canali con chiave; il relay vede solo `nonce` + `ciphertext`.
- **Priorità/interrupt**: il comandante può interrompere un canale occupato.
- **SOS** con sirena, posizione live, acknowledge, risoluzione e SMS one-tap a un contatto configurato.
- **Mappa operativa** con marker della squadra, distanza/rotta, stili DARK/SATELLITE/TOPO, cache persistente su disco, comando "salva area" e modalità solo offline.
- **Controlli radio** sul frontale: muto, volume, squelch regolabile, monitor squelch, scansione canali, blocco ghiera, roger beep e sidetone.
- **Centro notifiche** in-app con registro eventi (SOS, traffico, sistema), badge non letti e routing al canale o alla mappa.
- **Presenza e status code** (`10-8`, `10-6`, `10-7`, `CODE-3`, `CODE-4`).
- **Chat e PTT diretti 1:1**: messaggi e voce solo con un operatore scelto. La chat di canale è cifrata AES-256-GCM; la chat e la voce dirette non sono cifrate end-to-end.
- **Dispatch 911**: scheda dedicata a comandante e dispatcher con chiamate CAD P1–P3, mappa live di unità e chiamate, assegnazione unità, stati (nuova, assegnata, in route, sul posto, chiusa), cronologia note, invio coordinate in chat diretta, broadcast a tutte le unità e rubrica operatori.
- **Console operativa web `/console`**: il Docker del relay diventa la centrale, con lo stesso stile FIELD scuro dell'app. Mappa live di unità, chiamate e zone, coda CAD con priorità, assegnazione e note, roster con stato e batteria, registro SOS con presa in carico, chat diretta con ogni operatore, PTT dal browser e broadcast. La configurazione (operatori, QR, canali, zone) è nella stessa pagina.
- **Centrale in stile Axon**: esito di chiusura delle chiamate (risolta, falso allarme, trasferita, nessuna azione, altro), tempi di presa in carico, arrivo sul posto e chiusura, unità consigliate in base alla posizione GPS della chiamata, zone di allerta geografiche con avviso quando un'unità entra, registro attività filtrabile ed esportabile in CSV, cruscotto con statistiche operative, rapporto scaricabile per ogni chiamata e modelli rapidi per aprire le chiamate. Sono flussi ispirati a sistemi come Axon Respond/Fusus, senza integrare prodotti Axon, telecamere o servizi esterni.
- **Postazione CENTRALE**: la console web entra nel relay come dispositivo dispatcher `CENTRALE`. Le unità la vedono nell'app e possono rispondere in chat o PTT diretto dall'app; non serve un telefono dedicato alla centrale.
- **Registrazioni locali** WAV di TX/RX, con riproduzione e cancellazione.
- **Background**: foreground service Android, watchdog WebSocket con riconnessione rapida, audio background iOS, notifiche locali di sistema e push FCM quando configurate.
- **Configurazione web** nella scheda CONFIGURAZIONE di `/console`: operatori con nominativo, ruolo (`operator`, `commander`, `dispatcher`), note e canali; più dispositivi per operatore; QR dedicato per ogni dispositivo; modifica, revoca e cancellazione.
- **Solo HTTPS**: l'app rifiuta indirizzi `http://` e apre il WebSocket in WSS. Il relay può terminare TLS da solo o stare dietro un reverse proxy/Tailscale Serve.
- **Icona dedicata**: radio da campo verde/ambra generata da `app/assets/branding/app_icon.png`, con adaptive icon Android e set completo iOS.

## Architettura

```
┌────────────────────┐        WSS / HTTPS         ┌────────────────────────┐
│ App Flutter        │  ───────────────────────▶  │ Relay Node/TS          │
│ Android / iOS      │                            │ Express + ws            │
│                    │  ◀───────────────────────  │ JSON store su /data     │
│ AES-256-GCM        │   eventi canale / presenza │ pairing, hub, push FCM  │
│ chiavi nel keystore│                            │ console web /console    │
└────────────────────┘                            └────────────────────────┘
          │                                                   │
          └───────────── Tailscale / LAN / TLS ───────────────┘
```

- `app/`: client Flutter (`tactical_radio`).
- `server/`: relay TypeScript con Express, WebSocket, store JSON atomico, console web (`public/`), FCM HTTP v1.
- `umbrel/tactical-radio-relay/`: manifest e compose per l'installazione Umbrel.
- `docker-compose.yml`: relay standalone.
- Protocollo WebSocket: autenticazione con token HMAC, `join_channel`, `ptt_start`/`ptt_end`, envelope audio, messaggi, presenza, posizione, status, SOS, `direct_message`, `direct_ptt_start`/`direct_ptt_end`, `direct_audio`, `direct_history`, `incident_create`/`incident_update`/`incident_assign`/`incident_note`, `dispatch_broadcast` e `console_auth` (biglietto a breve scadenza per la console web).
- Il relay non decifra audio o messaggi di canale. Non conserva le chiavi dei canali; conserva metadati minimi (nominativi, canali, presenza, ultimo fix, messaggi cifrati, SOS). Le chat dirette arrivano al relay in base64 e restano sul disco del relay finché non vengono ruotate: non sono E2EE. Le chiamate CAD sono metadati operativi (titolo, priorità, stato, esito, tempi, note, assegnazioni, posizione) e restano nel JSON del relay. Anche il registro attività e le zone di allerta restano nel JSON del relay.

## Avvio rapido del relay (standalone)

Requisiti: Node 20+ (consigliato 22) e npm.

```bash
cd server
npm ci
npm run build
npm test
ADMIN_TOKEN="$(openssl rand -base64 32)" DATA_DIR="./data" npm start
```

Apri `http://localhost:3000/console` (centrale locale), inserisci il token e crea il primo operatore dalla scheda CONFIGURAZIONE. Per il telefono serve invece l'URL HTTPS pubblico. In alternativa usa Docker:

```bash
cp .env.example .env
# modifica ADMIN_TOKEN e PUBLIC_BASE_URL
docker compose up -d --build
docker compose logs relay | grep -i token
```

Il primo avvio crea `data/meta.json`. Se non imposti `ADMIN_TOKEN`, il token amministratore viene generato lì e stampato nei log. Conservalo: serve per creare pairing, canali e revocare dispositivi.

### Variabili del relay

| Variabile | Default | Uso |
|---|---|---|
| `PORT` | `3000` | Porta HTTP/HTTPS e WebSocket. |
| `DATA_DIR` | `./data` | Store JSON e chiave admin. In Docker: `/data`. |
| `SERVER_NAME` | `Tactical Relay` | Nome mostrato in console e QR. |
| `PUBLIC_BASE_URL` | — | URL raggiungibile dal telefono, usato nei QR. Impostalo sempre dietro proxy o Tailscale. |
| `ADMIN_TOKEN` | generato | Token della console web (admin). |
| `PAIRING_TTL_MINUTES` | `15` | Scadenza codici pairing. |
| `TOKEN_TTL_DAYS` | `90` | Durata token dispositivo. |
| `FCM_SERVICE_ACCOUNT` | — | Path al JSON del service account Firebase. |
| `TRUST_PROXY` | `0` | `1` dietro reverse proxy (Umbrel/app proxy). Decide anche lo schema del QR tramite `X-Forwarded-Proto`. |
| `TLS_CERT_FILE` | — | Certificato PEM per servire HTTPS direttamente dal relay. |
| `TLS_KEY_FILE` | — | Chiave privata PEM abbinata a `TLS_CERT_FILE`. |

## Primo pairing e operatori

1. Apri `/console`, inserisci il token e vai in **CONFIGURAZIONE**: crea un **operatore** con nominativo e ruolo (`operator`, `commander` o `dispatcher`). Per usare la centrale dall'app assegna `commander` o `dispatcher`: la scheda **Dispatch** compare solo a questi ruoli. La console web è già una postazione dispatcher `CENTRALE`.
2. Dalla card dell'operatore premi **QR dispositivo**: dai un nome al telefono (es. "iPhone ALFA"), genera il QR e scanionalo dall'app. In alternativa inserisci a mano indirizzo HTTPS e codice di 8 caratteri.
3. Per aggiungere un secondo telefono allo **stesso operatore** premi di nuovo **QR dispositivo**: ogni QR aggiunge un dispositivo, con lo stesso nominativo, ruolo e canali. Non serve creare un doppione del nominativo.
4. Da **Modifica** puoi cambiare nominativo, ruolo, note e canali dell'operatore: i dispositivi collegati ricevono subito i nuovi canali. **Rimuovi** scollega un singolo dispositivo; **Elimina** cancella l'operatore e tutti i suoi dispositivi.
5. Crea o scegli un canale. Il canale seed è `ALPHA` (`446.031`).
6. Il canale è subito aperto: chi è connesso può parlare e scrivere. Per un canale riservato genera una chiave (Canali → icona chiave → Genera) e condividila via QR con i membri fidati.
7. Un canale con chiave resta cifrato AES-256-GCM; senza chiave resta aperto e chiunque sia connesso al relay può ascoltare e trasmettere.

Il QR contiene `baseUrl`; se la console viene aperta da `localhost`, il QR punterà a `localhost` e non funzionerà dal telefono. Imposta `PUBLIC_BASE_URL` all'indirizzo **HTTPS** corretto e rigenera il pairing.

### Usare la centrale

La centrale principale è la pagina web `/console` del relay. La scheda **Dispatch** dell'app resta disponibile come centrale mobile per `commander` e `dispatcher`. Entrambe vedono le stesse chiamate e gli stessi operatori in tempo reale.

1. **Mappa e stato**: la scheda **OPERATIVO** mostra unità, ultime posizioni GPS, stato, batteria, chiamate P1–P3 e SOS. Tocca un'unità o una chiamata per aprire il dettaglio.
2. **Nuova chiamata**: apri **+ NUOVA CHIAMATA**, inserisci titolo, luogo, tipo e priorità. Le coordinate sono opzionali: puoi usare la posizione del browser o indicare l'indirizzo a testo. Il relay assegna l'ID `CAD-001`, `CAD-002`, …
3. **Assegna**: seleziona una o più unità dalla scheda della chiamata. Lo stato passa a *Assegnata*; l'unità riceve un avviso e un banner in alto con stato, luogo e note, apribile in sola lettura.
4. **Coordina**: cambia stato (*In route*, *Sul posto*, *Chiusa*), priorità e aggiungi note alla cronologia. Ogni modifica arriva in tempo reale a tutti i client connessi.
5. **Parla con un operatore**: in **CONTATTI** scegli l'unità, scrivi un messaggio o tieni premuto **PTT** per parlare dal microfono del browser. L'operatore riceve la chiamata nell'app e può rispondere in chat o PTT diretto. La postazione `CENTRALE` è visibile nella rubrica dell'app.
6. **Broadcast**: dal contatto **TUTTE LE UNITÀ** invia un messaggio a tutte le unità collegate; compare come notifica nella centrale notifiche dell'app.
7. **SOS**: la console mostra gli SOS attivi, permette di prenderli in carico e di chiuderli.

La chat e l'audio diretti della console usano payload in chiaro (`plain`) verso la postazione CENTRALE: non sono E2EE. Il PTT dal browser richiede HTTPS e il permesso del microfono. Le chiamate e le note sono metadati operativi salvati nel relay. Le funzioni di centrale (unità consigliate, esiti di chiusura, registro attività, zone di allerta, rapporti) si ispirano ai flussi operativi di sistemi come Axon Respond/Fusus, ma non integrano prodotti Axon, telecamere, acquisizione prove, trascrizione AI o CAD/RMS esterni.

## Tailscale (consigliato)

Il relay deve essere raggiungibile dal telefono anche fuori casa, senza esporre porte su Internet.

L'app accetta **solo HTTPS** su Android e iOS (WebSocket in WSS, `usesCleartextTraffic=false`, ATS senza eccezioni). Serve quindi un certificato attendibile dal telefono. Tre modi supportati:

1. **Tailscale Serve** (consigliato): `tailscale serve --bg 3000`, poi `PUBLIC_BASE_URL=https://<host>.<tailnet>.ts.net` e apri la console da quell'URL.
2. **Reverse proxy TLS** (Caddy/Nginx/Umbrel app proxy): imposta `TRUST_PROXY=1` e `PUBLIC_BASE_URL=https://...`; il QR userà `X-Forwarded-Proto`.
3. **TLS diretto del relay**: monta certificato e chiave e imposta `TLS_CERT_FILE`/`TLS_KEY_FILE`. Il relay ascolta in HTTPS e reindirizza la console locale di conseguenza.

Per lo sviluppo locale si può usare un certificato self-signed installato come attendibile sul telefono. La crittografia E2EE protegge audio e messaggi, ma token di sessione e metadati viaggiano sul trasporto: TLS resta obbligatorio.

## Umbrel

La cartella `umbrel/tactical-radio-relay/` contiene `umbrel-app.yml`, `docker-compose.yml` e l'icona. L'immagine `ghcr.io/gigiomiccio425/tactical-radio-relay` la pubblica il workflow `.github/workflows/relay-image.yml` a ogni push su `main` e a ogni tag `v*`, per amd64 e arm64, con i tag `latest`, `1.7.0` (dal tag Git `v1.7.0`) e `sha-…`.

```bash
docker build -t ghcr.io/<tuo-utente>/tactical-radio-relay:1.7.0 ./server
docker push ghcr.io/<tuo-utente>/tactical-radio-relay:1.7.0
```

Poi:

1. Aggiorna `image:` nel compose Umbrel e i campi `repo`/`website`/`support` nel manifest.
2. Installa la cartella in una Community App Store Umbrel, oppure avvia il compose con Umbrel.
3. Imposta `PUBLIC_BASE_URL` nell'ambiente dell'app (il valore deve essere raggiungibile dal telefono).
4. Apri la dashboard Umbrel → Tactical Radio Relay. La centrale è su `/console` (anche `/` reindirizza lì).
5. Per FCM metti il service account in `${APP_DATA_DIR}/data/fcm-service-account.json` e riavvia.

Il relay usa un entrypoint che corregge i permessi del volume `/data` e poi scende all'utente non privilegiato. Non eseguire il container come root in produzione.

## Firebase / push

Le push FCM sono opzionali. L'app include comunque **notifiche locali di sistema** per SOS e traffico quando è in background, più il **centro notifiche** interno; senza Firebase tutto questo funziona già, mentre le push servono a svegliare l'app quando è chiusa o sospesa dal sistema. Per attivare FCM segui i passi sotto.

### Android

1. Crea un progetto Firebase e aggiungi l'app Android con package `com.tacticalradio.tactical_radio`.
2. Scarica `google-services.json` in `app/android/app/`.
3. Aggiungi il plugin Google Services al progetto Gradle (quando il file esiste):
   - `android/settings.gradle.kts`: dichiara `com.google.gms.google-services` tra i plugin.
   - `android/app/build.gradle.kts`: applica `com.google.gms.google-services`.
4. Ricostruisci l'app. Senza il file, `Firebase.initializeApp()` fallisce in modo controllato e le push restano disattivate.

### iOS

1. Aggiungi l'app iOS con bundle id del progetto.
2. Scarica `GoogleService-Info.plist` in `app/ios/Runner/` (aggiungilo al target Runner in Xcode).
3. Abilita **Push Notifications** e **Background Modes → Remote notifications / Audio** nel target.
4. Carica la chiave APNs nel progetto Firebase.
5. Ricorda: su iOS la connessione WebSocket non resta attiva per sempre in background e non esiste dopo un force-quit. Le notifiche push svegliano l'app, ma l'audio live in background è garantito solo finché il sistema non sospende il processo.

### Server

1. Firebase → Impostazioni progetto → Service accounts → genera una nuova chiave JSON.
2. Salva il file come `data/fcm-service-account.json` (o indica un path in `FCM_SERVICE_ACCOUNT`). Non committarlo.
3. Riavvia il relay. I log mostrano `push FCM: attivo`. Se il file manca, il relay resta operativo e logga `disattivato`.

## Build dell'app

```bash
cd app
flutter pub get
flutter analyze       # 0 errori; restano info di stile
flutter test
flutter run
```

### Firma Android delle release

La release Android usa una chiave stabile, non più la debug. Gradle legge `app/android/key.properties` in locale oppure queste variabili in CI: `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.

Il workflow `.github/workflows/mobile-release.yml` richiede i secret `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, decodifica il keystore e produce APK + AAB firmati. Se i secret mancano, il job fallisce prima della build.

Conserva una copia offline di `upload-keystore.jks` e di `key.properties`: senza la stessa chiave non potrai più aggiornare l'app. Dalla 1.3.0+5 gli aggiornamenti si installano sopra; chi arriva da 1.2.0 o precedenti deve disinstallare una volta perché quelle build usavano chiavi debug diverse.

Requisiti: Flutter 3.50+ (Dart 3.14), Android SDK per Android, Xcode su macOS per iOS. Il progetto è portrait-only.

- Android: `minSdk 24`, `compileSdk 37`, desugaring Java abilitato per le notifiche locali; servono i permessi microfono, posizione, foreground service e notifiche già dichiarati nel manifest. Il traffico in chiaro è disabilitato e il backup Android è spento per non esportare sessione e chiavi.
- iOS: i permessi (`NSMicrophoneUsageDescription`, `NSLocationWhenInUseUsageDescription`, fotocamera) sono già in `Info.plist`. Per una build di release serve un team di firma; il workflow `mobile-release.yml` produce anche un IPA **non firmato** (`flutter build ios --release --no-codesign`), da firmare con AltStore/Sideloadly.
- La sirena è `app/assets/audio/siren.wav`; i font sono in `app/assets/fonts`.
- Gli effetti radio (PTT, roger beep, squelch, cambio canale) sono sintetizzati in `app/lib/services/radio_sfx.dart`: nessun campione audio di terzi, quindi nessun vincolo di licenza.
- Le registrazioni finiscono nella cartella documenti privata dell'app e non vengono sincronizzate.

## Sicurezza e limiti

- **E2EE reale ma senza forward secrecy**: la chiave del canale è una PSK condivisa via QR. Chi la ottiene può decifrare il traffico di quel canale finché non la rigeneri.
- **Nessun recupero chiavi**: se perdi il telefono o la chiave, serve una nuova chiave distribuita dai membri.
- **Metadati visibili al relay**: nominativi, canali, presenza, orari, posizione e dimensioni dei pacchetti. Audio e testo dei canali restano cifrati quando il canale ha una chiave.
- **Console web**: il token admin dà accesso completo alla centrale. La pagina usa un biglietto a breve scadenza per aprire il WebSocket e non mette il token nell'URL. Chat diretta e PTT della console verso `CENTRALE` usano payload in chiaro e non sono E2EE.
- **SOS**: il relay conserva l'evento finché non viene risolto; la sirena è locale. L'SMS viene aperto nell'app SMS del telefono e richiede un contatto configurato.
- **iOS**: background audio e push hanno limiti di sistema; l'app non può garantire ricezione continua dopo force-quit o sospensione aggressiva.
- **Android**: alcuni produttori uccidono i foreground service; escludi l'app dall'ottimizzazione batteria.
- **Posizione in background**: l'app richiede il permesso "durante l'uso" e aggiorna la mappa mentre è attiva; i sistemi mobili possono sospendere il fix GPS quando l'app è in background. Il SOS acquisisce un fix one-shot al momento dell'invio.
- **Modalità LAN "stessa WiFi"**: esplicitamente rimandata. Oggi si usa il relay via LAN/Tailscale/HTTPS; non c'è ancora discovery mDNS o PTT diretto peer-to-peer.
- **Build native e push reali non verificate in questo ambiente**: mancano Android SDK/emulatore, host macOS/Xcode, file Firebase e credenziali APNs. Il codice è analizzato staticamente e il relay è testato end-to-end.
- **Icona app**: asset originale in `app/assets/branding/app_icon.png`; rigenera le icone Android/iOS con `python3 tools/generate_app_icons.py` (richiede Pillow).
- **Mappe offline**: le tessere sono in `ApplicationSupport/map_tiles_v3`. Il comando "salva area" scarica al massimo 160 tessere intorno alla vista corrente; la modalità offline non fa richieste di rete e mostra un riquadro segnaposto per le tessere mancanti.

## Test

```bash
cd server
npm run build
npm test

cd ../app
flutter analyze
flutter test
```

Il relay ha test end-to-end su pairing, operatori multi-dispositivo, cancellazione, WebSocket, PTT, chat dirette, cifratura, SOS e console web (biglietto, CAD, esiti, registro attività, zone di allerta, chat e PTT). L'app ha test su PTT, mixer PCM, cifratura, effetti radio, widget e screenshot di layout a 390×844. Non sono inclusi test su dispositivo reale, background iOS o consegna FCM, perché richiedono hardware e credenziali.

## Struttura

```
app/
  lib/
    core/          tema, formattazione
    models/        sessione, canali, membri, messaggi, SOS
    screens/       pairing, radio, canali, mappa, squadra, chat, SOS, impostazioni, centro notifiche
    services/      relay WS, audio, crypto, posizione, push, background, recorder
    state/         RadioController
    widgets/       componenti tattici
server/
  public/          console web (HTML, CSS, JavaScript)
  src/             API, hub WS, admin, store, push, auth
  test/            test end-to-end
umbrel/            packaging Umbrel
```

## Licenza

Il relay dichiara licenza MIT in `server/package.json`. Aggiungi un file `LICENSE` prima della pubblicazione.
