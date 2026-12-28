# Slate — v0.5.0 beta

Controller touchscreen personalizzabile per macOS e Freenove FNK0104B da 2,8 pollici (ESP32-S3, 16 MB Flash, 8 MB PSRAM). Ex DeskPad Studio. Questa versione è un prototipo da collaudare: il firmware e l'app sono stati modificati insieme e richiedono un aggiornamento coordinato.

## Installazione

Mac: macOS 13 o successivo, Command Line Tools, Arduino CLI, core ESP32 3.2.0, LovyanGFX 1.3.0 e ArduinoJson 7.4.3. Le dipendenze già installate restano valide. LVGL non è ancora utilizzato.

Chiudi il vecchio DeskPad Studio e l'eventuale bridge Python; collega la scheda via USB dati. Se vuoi, salva prima `~/Library/Application Support/DeskPad Studio/` (contiene i tuoi profili precedenti).

```bash
cd ~/Downloads/Slate/firmware
./build.sh flash
cd ../mac
./build.sh install
```

Il bundle si chiama `~/Applications/Slate Studio.app`; identificativo `local.deskpad.studio` e cartella Application Support **DeskPad Studio** mantenuti per migrare i profili. La firma ad hoc è ricreata: macOS potrebbe richiedere nuovamente autorizzazioni Accessibilità, Automazione, Elementi login o Portachiavi. Chiudi la vecchia app e rimuovila manualmente dopo aver verificato la nuova (non eseguire entrambe). La v0.5 richiede protocollo firmware 6. Per tornare indietro ricarica firmware e app della versione precedente insieme. Prima conserva una copia della cartella dei profili.

## Novità v0.5

- Interfaccia adattiva con navigazione laterale su finestra ampia e navigazione compatta su finestra stretta (minimo 460 × 380 punti). L’editor dispone anteprima e configurazione in colonne o in verticale, con scorrimento. Sezioni distinte per pulsanti, cartelle, profili, display, audio, batteria, connessione e aggiornamenti.
- Icona ufficiale fornita dall'utente, inclusa in `mac/AppIcon.icns` e `mac/AppIcon.svg`.
- Display: PWM diretto sul GPIO 45, separato da LovyanGFX; conferma impostazioni via protocollo e diagnostica del duty cycle. Le sincronizzazioni non azzerano più il timer di inattività. Modalità attenuata, orologio, off e sempre acceso. La luminosità standby non supera quella normale. Test manuali: **Display → Applica impostazioni → Prova standby ora → Riattiva display**. Il duty cycle indica l’impostazione del controller, non misura la luminosità fisica.
- **Display → Foto e schermata di blocco**: seleziona separatamente le foto delle pagine e dello standby. Scegli Riempi (ritaglio centrale) oppure Adatta (foto intera con bordi neri). Anteprima, rimozione e applicazione. In modalità orologio la seconda foto viene oscurata del 35% e l’orario appare sopra; data e colore del testo configurabili. I pulsanti attivi restano opachi per leggibilità; gli slot vuoti lasciano visibile lo sfondo. Le immagini sono convertite in RGB565 320 × 240, trasferite in blocchi con ACK e SHA-256, e sostituite soltanto dopo ricezione completa. La sincronizzazione può richiedere decine di secondi per foto via USB. Le foto restano sul Mac; il dispositivo le mantiene in PSRAM finché alimentato e le recupera automaticamente dopo il riavvio quando si ricollega. Non sono ancora salvate nella flash del dispositivo. Per tornare allo sfondo uniforme, rimuovi la foto e applica.
- Correzioni Swift per `runModal() == .OK`, e upload predefinito a 115200 baud. Aggiorna app e firmware insieme via USB.

## Personalizzazione

- 9 pulsanti per pagina, 6 pagine per layout; swipe orizzontale o frecce. Azioni app, URL, file, multimedia, shortcut, widget, cartella e indietro. Le icone originali sono salvate sul Mac e convertite in RGB565 32x32 per il display. Trascina un pulsante su un altro della stessa griglia per scambiarli; Salva e sincronizza.
- Per creare una cartella: inserisci un nome e premi Aggiungi. Il layout nasce con il primo pulsante Indietro. Configura gli altri e salva. Seleziona Principale nel picker, scegli un pulsante, azione Apri cartella pulsanti, seleziona il layout creato e salva. Cartelle e profili condividono la stessa struttura; il Mac gestisce l'albero di navigazione (max 12 aperture consecutive). Non è un file system locale del dispositivo.
- Per un profilo automatico: crea un layout, scegli l'app (o scrivi il suo bundle ID), configura e salva. Attiva Profili automatici. Quando cambia l'app in primo piano, Slate carica il primo layout associato al bundle ID oppure Principale. L'editor non cambia mentre lo usi. Salva le modifiche prima di cambiare il layout nell'editor. Disabilita i profili automatici per la navigazione manuale.
- Widget: azione Widget sistema, seleziona CPU, RAM o Stato termico; imposta il nome e salva. Aggiornamento ogni circa 2 secondi; CPU da differenza dei tick Mach; RAM è una stima active+wired+compressed, non identica a Monitoraggio Attività. Stato termico nominal/fair/serious/critical dal sistema (non gradi Celsius). Se offline compare --.
- Sezione Display e altre impostazioni dispositivo: orologio standby, display off, dim, sempre acceso, timeout, colori, luminosità, suoni, orario, batteria, etichette e indicatori pagina. Configurazioni di display e batteria globali, condivise tra i layout. Batteria presente da impostare manualmente; carica stimata, non misurata da fuel gauge. Audio da collaudare. Dettagli hardware e comportamento: [note v0.3](docs/legacy-v0.3.md).

## Wi-Fi (sperimentale)

1. Sincronizza via USB. Apri **Connessione**. Inserisci SSID e password di una rete WPA personale 2,4 GHz; premi Configura tramite USB. La chiave casuale da 256 bit è conservata nel Portachiavi Mac, le credenziali Wi-Fi e la chiave nella NVS dell'ESP32. Non vengono inserite nel repository.
2. Attendi che appaia l'IP rilevato, premi Usa IP rilevato e Usa Wi-Fi. Il Mac usa TCP porta 45820 sull'IP indicato. Consenti l'accesso alla rete locale se richiesto. Mac e dispositivo devono essere sulla stessa rete, senza isolamento client. In caso di nuovo IP, usa USB o aggiorna l'indirizzo manualmente. Non c'è discovery mDNS in questa release.
3. Alimenta Slate con batteria compatibile o alimentatore USB; stacca il cavo dati dal Mac. L'app si riconnette alla modalità scelta, se Riconnessione automatica è attiva. Usa USB nella stessa finestra per tornare alla connessione cablata.

Sicurezza: provisioning soltanto sulla porta USB fisica; chiave condivisa e HMAC-SHA256 per i pacchetti, nonce casuali di entrambi i peer a ogni sessione, contatori distinti e direzione firmata contro replay/riflessione. **Non è TLS:** nomi, icone, telemetria e file OTA possono essere osservati sulla rete. Non esporre la porta su Internet, non configurare port forwarding; usa solo rete personale fidata. NVS non cifrata: chi ha accesso fisico alla scheda può leggere credenziali. Implementazione sperimentale, non sottoposta ad audit. USB resta un canale fisicamente fidato. Non è previsto controllo remoto via cloud.

## OTA firmware (sperimentale)

La tabella partizioni in uso `app3M_fat9M_16MB` comprende due slot OTA da 3 MiB. Il primo aggiornamento v0.4 va fatto via USB. Compila un firmware compatibile usando `firmware/build.sh compile`. Scegli **solo** `firmware/build/DeskPad.ino.bin` (o asset `Slate-fnk0104b.bin` della release), non `.merged.bin`, bootloader o tabella partizioni. Mantieni alimentazione USB stabile; dopo la sincronizzazione Wi-Fi apri **Aggiornamenti** e seleziona il firmware da file .bin. Conferma. I blocchi sono inviati in sequenza sul canale autenticato; viene verificato SHA-256 prima di selezionare la nuova partizione e riavviare. Timeout o annullamento prima della verifica interrompono il trasferimento. La verifica SHA-256 controlla integrità, **non** firma del produttore: installa solo un binario che hai compilato o verificato tu. Non è attivato il rollback automatico in caso di firmware avviabile ma difettoso: recupera tramite BOOT + RESET e flash USB. Non interrompere l'alimentazione durante l'aggiornamento. Il caricamento USB può ripristinare il firmware.

## Icona dell'app

Copia `AppIcon.png` (quadrato, preferibilmente 1024×1024) oppure `AppIcon.icns` nella cartella `mac/`. Lo script di build converte automaticamente il PNG in ICNS e inserisce l'icona nel bundle. Per conversione manuale: `cd mac && ./make-icon.sh AppIcon.png`. Se entrambi esistono, il PNG prevale. Nessuna icona di terzi viene inclusa automaticamente; usa le tue immagini originali. Se hai un iconset, esegui `iconutil -c icns Nome.iconset -o mac/AppIcon.icns` dalla root. Le icone dei singoli pulsanti si importano invece dall'editor.

## Aggiornamenti automatici macOS (richiede configurazione)

Il codice contiene un'integrazione opzionale **Sparkle 2**; per default non viene compilata né scarica programmi. Per attivarla, ottieni Sparkle.framework dal rilascio ufficiale, genera chiavi EdDSA con gli strumenti Sparkle (mantieni privata la chiave privata) e prepara un feed appcast HTTPS contenente archivi firmati. Configura:

```bash
cd mac
SPARKLE_DIR=/percorso/che/contiene/framework \
SLATE_FEED_URL=https://tuo-server.example/appcast.xml \
SLATE_UPDATE_PUBLIC_KEY=CHIAVE_PUBBLICA_BASE64 \
./build.sh install
```

Sparkle avvia i controlli periodici e offre il menu Controlla aggiornamenti. L'utente gestisce l'installazione e le relative preferenze. Per una distribuzione affidabile usa Developer ID e notarizzazione; la build predefinita è ad hoc, non notarizzata. Le release GitHub di un repository privato non sono un feed pubblico accessibile all'updater: occorre hosting HTTPS autorizzato o pubblicazione separata. Il workflow predefinito non firma appcast e non incorpora credenziali. Non abilitare installazione automatica da artefatti non firmati. Vedi https://sparkle-project.org/documentation/ e https://sparkle-project.org/documentation/publishing/.

## Repository GitHub e CI

Il progetto comprende `firmware/`, `mac/`, `case/` (modello inclinato da stampare), `tests/`, `docs/`, e workflow `.github/workflows/build-release.yml`. Crea inizialmente un repository privato con GitHub CLI, dalla root **Slate**:

```bash
git init -b main
git add .
git status
git commit -m "Initial Slate v0.5 beta"
gh auth login
gh repo create Slate --private --source=. --remote=origin --push
```

Se `gh` manca: `brew install gh`. Verifica prima che non siano presenti file privati. Il workflow compila firmware e app macOS ARM64/x86_64 su push/PR; solo dopo il successo dei job, un tag `v*` pubblica una pre-release con file .bin, ZIP app e SHA-256. Per pubblicarla, dopo la CI e il collaudo: `git tag v0.5.0 && git push origin v0.5.0`. Le build di release predefinite **non sono notarizzate né Sparkle-signed**. I runner macOS possono consumare le quote GitHub Actions. Se desideri rilasci firmati, configura prima certificati, firma e feed come sopra.

## Verifiche e limiti

- Test navigazione e logica PWM/standby C++ e vettori di riferimento Python per framing HMAC (non sono test di integrazione del codice Swift/C++ di rete).
- Parser Swift su Linux, controllo sintassi Bash e validazione YAML. Non è disponibile qui il SDK macOS o la toolchain ESP32, né il dispositivo. La CI va ancora eseguita, e USB, Wi-Fi, OTA, audio, widget, standby e migrazione vanno collaudati fisicamente. Non usare OTA prima di aver provato la nuova versione via USB.
- I layout sono salvati sul Mac, non tutti sulla flash del dispositivo. Per cartelle, profili e comandi macOS serve l'app in background. L'ora locale scorre finché il dispositivo è alimentato; un avvio a freddo richiede sincronizzazione. Le pagine sono in RAM/PSRAM.
- L'archivio include i modelli 3D già progettati, ma non ne certifica la compatibilità fisica. Stampa il fit test prima del case completo.
