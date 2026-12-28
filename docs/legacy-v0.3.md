# DeskPad Studio v0.3 — 6 pagine / 54 pulsanti

Progetto indipendente per Freenove FNK0104B da 2,8 pollici. Aggiornamento della v0.1. Firmware con LovyanGFX e ArduinoJson, applicazione nativa SwiftUI per macOS 13+.

## Aggiornamento sul Mac

1. Estrai DeskPad_v0.3.zip in Downloads. Ferma il vecchio `bridge.py` con Ctrl+C nel suo terminale; chiudi monitor seriali e altre copie di DeskPad Studio. Collega l'ESP32 via USB-C dati.
2. In Terminale:
   ```bash
   cd ~/Downloads/deskpad-v03/firmware
   ./build.sh flash
   ```
   Se vengono rilevate piu porte, indica quella corretta: `./build.sh flash /dev/cu.usbmodemXXXX`. Puoi individuarla con `arduino-cli board list`. Lo script conserva le impostazioni del core ESP32 e del display della v0.1. Non modifica i file della v0.1.
3. Compila e installa l'app (macOS 13 o successivo):
   ```bash
   cd ../mac
   ./build.sh install
   ```
   Se mancano gli strumenti Apple, esegui `xcode-select --install` e poi riprova dopo l'installazione. L'app si apre automaticamente da ~/Applications. Non e necessario eseguire Python. L'app e firmata ad hoc localmente, non distribuita/notarizzata da Apple.
4. Attendi lo stato "DeskPad sincronizzato". Se ci sono piu schede USB seleziona la porta. Seleziona un pulsante, scegli l'azione, modifica nome e colore, quindi **Salva e sincronizza**.

## Pagine e icone

- Il profilo iniziale contiene 9 pulsanti. Premi + sopra l'anteprima dell'app per aggiungere pagine vuote, fino a 6 (54 pulsanti). Usa le frecce dell'editor per selezionare la pagina. Il cestino elimina la pagina, previa conferma; almeno una pagina resta disponibile.
- Dopo il salvataggio, scorri a sinistra/destra sul touchscreen o premi le frecce in basso. Una pressione con movimento significativo non esegue un'azione. Non ci sono pagine circolari.
- Scegli un'applicazione .app e l'icona nativa viene importata automaticamente. Puoi sostituirla con PNG/JPEG o altra immagine supportata da macOS. Il display converte le icone in RGB565 32x32; PNG trasparente consigliato. Il nome sul display e limitato a 15 caratteri ASCII (accenti normalizzati).
- Azioni: app, file/cartella, URL HTTP(S), Apple Music, Spotify, volume, scorciatoie da tastiera, slot vuoto. Le azioni eseguite sono quelle salvate sul Mac, non comandi arbitrari ricevuti dal dispositivo. Per le scorciatoie concedi Accessibilita in Privacy e Sicurezza; per le app musicali autorizza Automazione quando richiesto. Le scorciatoie si applicano all'app in primo piano.
- La configurazione e salvata in ~/Library/Application Support/DeskPad Studio/profile.json. Le icone originali sono ridimensionate e incorporate nel profilo. Nessuna nuova compilazione per modificare i pulsanti.
- Attiva "Avvia al login" nell'app se desideri il collegamento automatico. Chiudendo la finestra, il servizio resta in esecuzione nella barra menu. "Esci" termina il servizio. Per eventuali autorizzazioni richieste apri Impostazioni di Sistema > Generali > Elementi login.

## Impostazioni dispositivo (v0.3)

Apri **Impostazioni dispositivo…** nella finestra principale. Scegli standby (orologio, spegnimento, attenuazione o sempre acceso), timeout, luminosita normale e standby, suono (click/pop/tono morbido/off), volume, orario 12/24h, data, visibilita di connessione/batteria/etichette, stile navigazione e colori. Premi **Applica e sincronizza**. Il profilo v0.2 e compatibile: le nuove opzioni hanno valori predefiniti. Le impostazioni del display sono memorizzate nella NVS dell'ESP32 solo quando cambiano. Le pagine restano nella RAM, come nella v0.2.1.

L'orario viene sincronizzato ogni due secondi dal Mac (ora locale, incluso offset di fuso/DST). Continua a scorrere finche la scheda resta alimentata; dopo un avvio a freddo senza Mac appare --:--. Lo standby e solo grafico, non deep sleep. La luminosita in standby non supera quella normale. A batteria il display sempre acceso aumenta i consumi.

Il click e generato localmente via I2S e codec ES8311, non dal Mac, al rilascio di un tocco valido (non durante swipe o risveglio). Collega lo speaker a scheda spenta al connettore dedicato, non ai GPIO. La diagnostica audio nell'app indica la riuscita della configurazione I2C/I2S, non garantisce che l'altoparlante sia connesso o udibile. Audio sperimentale: se il codec non risponde, il firmware continua senza audio. L'inizializzazione usa i pin FNK0104B documentati da Freenove: https://docs.freenove.com/projects/fnk0104/en/latest/fnk0104/codes/MAIN/7_Music.html . Nessuna libreria aggiuntiva oltre a quelle gia installate (ESP_I2S e Wire nel core Arduino ESP32 3.2.0).

## Batteria e limiti

La percentuale e stimata via ADC GPIO9 con la stessa logica della v0.1. La presenza della batteria si imposta manualmente nell'app, oppure con BOOT. Non e ancora possibile certificare presenza o stato di carica. Prima di collegarla verifica polarita, connettore e corrente di carica ammessa. Non usare una batteria danneggiata. Il comportamento dopo inattivita e configurabile. Il primo tocco riattiva il display senza eseguire azioni.

Questa versione usa USB, non Wi-Fi. Le pagine sono in RAM/PSRAM sulla scheda e vengono risincronizzate dal Mac dopo un riavvio; a batteria senza Mac le azioni macOS non funzionano e un avvio a freddo mostra i pulsanti di fabbrica. Due buffer in PSRAM permettono una sincronizzazione atomica; se la PSRAM non e disponibile il firmware accetta solo 1 pagina. Per molte icone la sincronizzazione puo richiedere diversi secondi.

## Verifiche e collaudo

- Dopo aggiornamento prova prima la sincronizzazione, poi il click e le quattro modalita standby con timeout 15 secondi. Controlla che il primo tocco non esegua azioni e che uno swipe non produca suono. La compatibilita dell'audio e del bus touch deve essere verificata fisicamente.


- Il codice Swift e stato sottoposto al parser Swift in ambiente Linux, non compilato contro il SDK macOS. Il firmware non e stato compilato con la toolchain ESP32 in questo ambiente. Nessun test fisico; servono compilazione sul Mac e prova su Freenove. 
- Test C++ della logica di navigazione: passati (swipe, limiti pagina, indici globali e maschera di sincronizzazione).
- Se il caricamento fallisce, controlla il cavo e la porta; entra in bootloader tenendo BOOT, premendo/rilasciando RESET e rilasciando BOOT. Se la app non apre la porta, chiudi altri programmi seriali.
- Per tornare alla v0.1, chiudi Studio, ricarica il firmware v0.1 e usa il vecchio bridge Python.

## Protocollo

JSON per riga su USB CDC, v=1. Firmware schema 4. `config_begin` con revision (32 cifre hex), pages (1..6) e oggetto settings, `config_tile` con slot globale 0..53, kind, label, color, icon RGB565 hex (4096 caratteri o stringa vuota), `config_commit` con revision. Il firmware applica il profilo solo se sono stati ricevuti tutti gli slot. `tap` contiene slot globale, page e revision; l'app scarta eventi non sincronizzati. `ping` include local_epoch (Unix epoch + offset locale); `status` include audio_ready. `battery` imposta installed/absent/unknown. 

Riferimenti hardware: https://github.com/Freenove/Freenove_ESP32_S3_Display e https://randomnerdtutorials.com/freenove-esp32-s3-display-capacitive-touchscreen-fnk0104b/.
