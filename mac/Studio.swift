import SwiftUI
import AppKit
import ServiceManagement
import UniformTypeIdentifiers
import CryptoKit
import Network

final class Studio: ObservableObject {
    @Published var draft:Profile
    @Published var ports:[String]=[]
    @Published var preferredPort:String=""
    @Published var status="In attesa del Slate"
    @Published var battery="—"
    @Published var message=""
    @Published var loginEnabled=false
    @Published var autoConnect=true
    @Published var synced=false
    @Published private(set) var connectedTransport: String? = nil
    var connectionSymbol: String {
        switch connectedTransport {
        case "wifi": return "wifi"
        case "usb": return "bolt.fill"
        default: return "wifi.slash"
        }
    }
    var connectionName: String {
        switch connectedTransport {
        case "wifi": return "Wi-Fi"
        case "usb": return "USB"
        default: return "Non collegato"
        }
    }
    @Published var audioStatus="Non verificato"
    @Published var displayStatus="In attesa del dispositivo"
    @Published var settingsSynced=false
    private var settingsRevision=UUID().uuidString.replacingOccurrences(of:"-",with:"").lowercased()
    private var lastSettingsSend=Date.distantPast
    @Published var photoStatus="In attesa del dispositivo"
    private var photoData:[Data?]=[nil,nil]
    private var photoDigests=["", ""]
    private var remotePhotos=["?", "?"]
    private var photoTransfer:PhotoTransfer?
    private var photoRetry=Date.distantPast
    private func preparePhotos(){
        photoData=[Wallpapers.rgb(root.device.homePhoto,darken:false),Wallpapers.rgb(root.device.lockPhoto,darken:true)]
        photoDigests=photoData.map{Wallpapers.digest($0)}
    }
    func choosePhoto(lock:Bool,fill:Bool){
        let panel=NSOpenPanel();panel.allowedContentTypes=[.image];panel.allowsMultipleSelection=false
        guard panel.runModal() == .OK,let url=panel.url else{return}
        guard let data=Wallpapers.importImage(url,fill:fill) else{message="Impossibile leggere l’immagine.";return}
        if lock{deviceDraft.lockPhoto=data}else{deviceDraft.homePhoto=data}
        message="Foto pronta. Applica le impostazioni per trasferirla."
    }
    private func syncPhotos(_ now:Date){
        guard otaData==nil,firmwareOK,now>=photoRetry else{return}
        if let t=photoTransfer {if now.timeIntervalSince(t.last)>20{photoTransfer=nil;photoRetry=now.addingTimeInterval(5);photoStatus="Timeout foto; nuovo tentativo tra 5 s"};return}
        guard settingsSynced,synced else{return}
        guard !usb.pending,let i=(0..<2).first(where:{remotePhotos[$0] != photoDigests[$0]}) else{if remotePhotos==photoDigests && photoStatus != "Sfondi sincronizzati"{photoStatus="Sfondi sincronizzati"};return}
        if let data=photoData[i] {
            photoTransfer=PhotoTransfer(slot:i,digest:photoDigests[i],data:data)
            usb.enqueue(["type":"photo_begin","slot":i,"digest":photoDigests[i]])
            photoStatus="Trasferimento foto 0%"
        }else{
            usb.enqueue(["type":"photo_clear","slot":i]);photoRetry=now.addingTimeInterval(2)
        }
    }
    private func photoAck(_ m:[String:Any]){
        guard var t=photoTransfer,m["slot"] as? Int == t.slot,m["digest"] as? String == t.digest,let offset=m["offset"] as? Int,offset==t.expected,!t.finishSent else{return}
        t.last=Date()
        if offset==t.data.count{t.finishSent=true;photoTransfer=t;usb.enqueue(["type":"photo_commit","slot":t.slot,"digest":t.digest]);return}
        let end=min(offset+2048,t.data.count);t.expected=end;photoTransfer=t
        usb.enqueue(["type":"photo_chunk","slot":t.slot,"digest":t.digest,"offset":offset,"data":LAN.hex(t.data[offset..<end])])
        photoStatus="Trasferimento foto \(offset*100/t.data.count)%"
    }

    @Published var library=LayoutLibrary()
    @Published var editingID="root"
    @Published var activeID="root"
    @Published var deviceDraft:DeviceSettings
    @Published var batteryDraft:String
    private var root:Profile
    private var history:[String]=[]
    private var lastFront=""
    private var lastMetrics=Date.distantPast
    private let metrics=SystemMetrics()
    private var libraryURL:URL {configURL.deletingLastPathComponent().appendingPathComponent("layouts.json")}
    private var applied:Profile
    private var displayedProfile:Profile?
    private var displayedRevision=""
    private var sentProfiles:[String:Profile]=[:]
    private var sentOrder:[String]=[]
    private var revision=UUID().uuidString.replacingOccurrences(of:"-",with:"").lowercased()
    private var timer:Timer?
    private var usb=Link()
    private var usbProbe: (link: Link, deadline: Date)?
    private var nextUSBProbe = Date.distantPast
    private static let hideDockKey = "slate.hideDockIcon"
    @Published private(set) var hideDockIcon = UserDefaults.standard.bool(forKey: Studio.hideDockKey)

    func setHideDockIcon(_ hidden: Bool) {
        guard NSApp.setActivationPolicy(hidden ? .accessory : .regular) else {
            message = "Impossibile cambiare la visibilità dell’icona nel Dock."
            return
        }
        hideDockIcon = hidden
        UserDefaults.standard.set(hidden, forKey: Self.hideDockKey)
    }

    static func restoreDockPreference() {
        if UserDefaults.standard.bool(forKey: hideDockKey) {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    enum ConnectionMode: String, CaseIterable, Identifiable {
        case auto, usb, wifi

        var id: Self { self }

        var label: String {
            switch self {
            case .auto: return "Auto"
            case .usb: return "USB"
            case .wifi: return "Wi-Fi"
            }
        }

        static func load(from defaults: UserDefaults) -> Self {
            if let stored = defaults.string(forKey: "slate.connectionMode"),
               let mode = Self(rawValue: stored) {
                return mode
            }
            return defaults.bool(forKey: "slate.preferWiFi") ? .wifi : .auto
        }
    }

    @Published private(set) var connectionMode = ConnectionMode.load(from: .standard)
    @Published var wifiIP=UserDefaults.standard.string(forKey:"slate.wifiIP") ?? ""
    @Published private(set) var wifiName=UserDefaults.standard.string(forKey:"slate.wifiName") ?? ""
    private var preferIPNext=false
    private var wifiAttemptIndex=0
    private let discovery=SlateDiscovery()
    var validManualWiFiIP:Bool {IPv4Address(wifiIP.trimmingCharacters(in:.whitespacesAndNewlines)) != nil}
    @Published var detectedIP=""
    @Published private(set) var wifiSetupInProgress=false
    @Published private(set) var wifiSetupError=""
    private var wifiSetupDeadline:Date?
    private var wifiSetupAccepted=false
    var remembersWiFiDevice:Bool {!wifiName.isEmpty || validManualWiFiIP}
    var canSetUpWiFi:Bool {
        connectedTransport=="usb" && firmwareOK && otaData==nil && !wifiSetupInProgress && !selectingFirmware
    }
    @Published private(set) var wifiRadioStatus=""
    @Published private(set) var wifiEvidence:WiFiEvidence?
    @Published var otaProgress:Double?=nil
    @Published private(set) var otaFinalizing=false
    @Published private(set) var otaStatus="Nessun aggiornamento in corso."
    @Published private(set) var deviceFirmwareVersion="—"
    @Published private(set) var usbFirmwareUpdate=false
    @Published private(set) var deviceSupportsTileSpans=false
    @Published private(set) var deviceSupportsQuickBar=false
    @Published private(set) var deviceSupportsQuickBarActions=false
    @Published private(set) var deviceSupportsWiFiRetry=false
    private var deviceShowsStandaloneIcons=false
    private var otaData:Data?,otaExpected=0,otaFinishSent=false,otaLast=Date.distantPast
    private var otaChunkStart=0,otaChunkSize=512,otaRetries=0,otaLegacyRestarted=false,otaWaitingChunk=false
    private var otaCanRetry=false,otaFastSupported=false,otaBase64Supported=false,otaUsesBase64=false
    private var otaStarted=Date.distantPast,otaLastUIUpdate=Date.distantPast
    private var otaActivity:NSObjectProtocol?
    private var selectingFirmware=false
    private var otaReconnectDeadline:Date?
    private var otaReconnectUsesWiFi=false
    var canUpdateFirmware:Bool {
        usb.connected && firmwareOK && (usb.wifi || usbFirmwareUpdate) &&
            otaData==nil && otaReconnectDeadline==nil && !selectingFirmware && !wifiSetupInProgress && usbProbe==nil
    }
    @discardableResult
    func provisionWiFi(_ ssid:String,_ password:String)->Bool{
        guard canSetUpWiFi,!ssid.isEmpty,ssid.utf8.count<=32,
              (8...63).contains(password.utf8.count) else{return false}
        do{
            let key=try PairingKey.read() ?? PairingKey.new()
            usb.enqueue(["type":"wifi_config","ssid":ssid,"password":password,"key":key])
            wifiSetupError=""
            wifiEvidence=nil
            wifiSetupInProgress=true
            wifiSetupAccepted=false
            wifiSetupDeadline=Date().addingTimeInterval(45)
            return true
        }catch{
            wifiSetupError=error.localizedDescription
            return false
        }
    }
    private func finishWiFiSetup(error:String=""){
        wifiSetupDeadline=nil
        wifiSetupAccepted=false
        wifiSetupInProgress=false
        wifiSetupError=error
    }
    func retryDeviceWiFi(){
        guard otaData==nil,connectedTransport=="usb",deviceSupportsWiFiRetry else{return}
        usb.enqueue(["type":"wifi_retry"])
        message="Slate sta riprovando la rete salvata."
    }
    private var pendingTransportReset=false
    private var canSwitchTransport:Bool {otaData==nil && !selectingFirmware && otaReconnectDeadline==nil && !wifiSetupInProgress && photoTransfer==nil && !usb.pending && (!firmwareOK || (settingsSynced && (deviceRevision==revision || sentProfiles[revision]==nil)))}
    func selectWiFi(_ enabled: Bool, manualIP: Bool = false) {
        setConnectionMode(enabled ? .wifi : .usb, manualIP: manualIP)
    }

    func setConnectionMode(_ mode: ConnectionMode, manualIP: Bool = false) {
        guard otaData==nil, otaReconnectDeadline==nil, !selectingFirmware, !wifiSetupInProgress else { return }
        guard mode != connectionMode || manualIP else { return }
        wifiSetupError=""
        let enabled = mode == .wifi
        let useDetected=enabled && !manualIP && !detectedIP.isEmpty && !usb.wifi
        if useDetected {wifiIP=detectedIP}
        wifiIP=wifiIP.trimmingCharacters(in:.whitespacesAndNewlines)
        connectionMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: "slate.connectionMode")
        UserDefaults.standard.set(wifiIP,forKey:"slate.wifiIP")
        autoConnect=true;preferIPNext=enabled && (manualIP || useDetected);wifiAttemptIndex=0
        lastTransport = nil
        lastAttempt = .distantPast
        nextUSBProbe = .distantPast
        if mode == .auto {
            // A confirmed Wi-Fi link can stay in service until USB responds.
            pendingTransportReset = usb.connected && connectedTransport == nil
        } else {
            pendingTransportReset = usb.connected && (manualIP || usb.wifi != enabled)
        }
    }
    func chooseFirmware(){
        guard canUpdateFirmware else{otaStatus="Collega Slate con un firmware che supporti l’aggiornamento tramite la connessione scelta.";return}
        guard photoTransfer==nil,!usb.pending else{otaStatus="Attendi il completamento della sincronizzazione e riprova.";return}
        let transport=usb.wifi
        selectingFirmware=true
        defer{selectingFirmware=false}
        let p=NSOpenPanel()
        p.allowedContentTypes=[UTType(filenameExtension:"bin") ?? .data]
        p.canChooseDirectories=false;p.allowsMultipleSelection=false
        p.message="Seleziona il firmware applicativo per Freenove FNK0104B."
        guard p.runModal() == .OK,let url=p.url else{return}
        guard let size=(try? url.resourceValues(forKeys:[.fileSizeKey]))?.fileSize,
              (FirmwareImage.minimumSize...FirmwareImage.maximumSize).contains(size),
              let data=try? Data(contentsOf:url),FirmwareImage.isESP32S3Application(data) else {
            otaStatus="File non valido: scegli DeskPad.ino.bin o Slate-fnk0104b.bin per ESP32-S3, non bootloader o merged."
            return
        }
        let alert=NSAlert()
        alert.messageText="Aggiornare il firmware via "+(transport ? "Wi-Fi" : "USB")+"?"
        alert.informativeText="Usa solo firmware Slate compilato per Freenove FNK0104B e di provenienza fidata. Mantieni Slate alimentato; non scollegare il cavo o chiudere l’app durante l’installazione. SHA-256 non sostituisce una firma del produttore."
        alert.addButton(withTitle:"Aggiorna");alert.addButton(withTitle:"Annulla")
        guard alert.runModal() == .alertFirstButtonReturn else{return}
        guard usb.connected,firmwareOK,usb.wifi==transport,(transport||usbFirmwareUpdate),
              photoTransfer==nil,!usb.pending,otaData==nil,otaReconnectDeadline==nil else {
            otaStatus="Connessione cambiata o trasferimento in corso. Riprova.";return
        }
        otaData=data;otaExpected=0;otaFinishSent=false;otaFinalizing=false;otaLast=Date();otaProgress=0
        otaUsesBase64 = otaFastSupported && otaBase64Supported
        otaChunkStart=0;otaChunkSize=FirmwareImage.chunkCapacity(wifi:transport,fastChunks:otaFastSupported,supportsBase64:otaBase64Supported);otaRetries=0;otaLegacyRestarted=false;otaWaitingChunk=false
        otaStarted=Date();otaLastUIUpdate = .distantPast
        setOTAFastMode(true)
        otaStatus="Preparazione aggiornamento via "+(transport ? "Wi-Fi" : "USB")+"…"
        usb.enqueue(["type":"ota_begin","size":data.count,"sha256":LAN.hex(SHA256.hash(data:data))])
    }
    func cancelFirmwareUpdate(){
        guard otaData != nil,!otaFinishSent else{return}
        stopOTA("Aggiornamento annullato prima dell’attivazione.")
    }
    func stopOTA(_ reason:String){
        if otaData != nil && !otaFinishSent{usb.enqueue(["type":"ota_abort"])}
        otaData=nil;otaProgress=nil;otaFinalizing=false;otaFinishSent=false;otaWaitingChunk=false;otaStatus=reason;message=reason
        setOTAFastMode(false)
    }
    private func sendOTAChunk(from offset:Int){
        guard let data=otaData,offset>=0,offset<data.count else{return}
        let end=min(offset+otaChunkSize,data.count)
        otaChunkStart=offset;otaExpected=end;otaWaitingChunk=true;otaLast=Date()
        usb.enqueue(FirmwareImage.packet(data.subdata(in:offset..<end),offset:offset,base64:otaUsesBase64))
    }
    private func retryOTAChunk(_ reason:String){
        guard otaCanRetry,otaWaitingChunk,!otaFinishSent,otaRetries<3 else{
            stopOTA("Aggiornamento interrotto: "+reason+" · offset "+String(otaChunkStart)+" byte.");return
        }
        otaRetries+=1
        otaStatus="Ritrasmissione blocco "+String(otaChunkStart)+" · tentativo "+String(otaRetries)+"/3 ("+reason+")"
        sendOTAChunk(from:otaChunkStart)
    }
    private func otaAck(_ m:[String:Any]){
        guard let data=otaData,let offset=m["offset"] as? Int,offset==otaExpected,offset<=data.count,!otaFinishSent else{return}
        otaLast=Date();lastStatus=otaLast;otaRetries=0;otaWaitingChunk=false
        if offset==data.count {
            otaProgress=1;otaFinishSent=true;otaFinalizing=true;otaStatus="Verifica e attivazione del firmware…"
            usb.enqueue(["type":"ota_finish"]);return
        }
        if otaLast.timeIntervalSince(otaLastUIUpdate)>=0.25 {
            otaLastUIUpdate=otaLast;otaProgress=Double(offset)/Double(data.count)
            let speed=Double(offset)/1024/max(0.1,otaLast.timeIntervalSince(otaStarted))
            let remaining = Int(ceil(Double(data.count-offset)/1024/max(speed,0.1)))
            let eta = offset >= 32768 ? " · ~ "+String(remaining/60)+"m "+String(remaining%60)+"s" : ""
            otaStatus="Trasferimento via "+(usb.wifi ? "Wi-Fi" : "USB")+" · "+String(offset/1024)+" / "+String((data.count+1023)/1024)+" KiB · "+String(format:"%.1f KiB/s",speed)+eta
        }
        sendOTAChunk(from:offset)
    }
    private func otaRejected(_ m:[String:Any]){
        guard let data=otaData else{return}
        let reason=m["reason"] as? String
        let code=m["esp_error"] as? String
        let offset=m["offset"] as? Int ?? otaChunkStart
        // Legacy firmware cannot safely accept duplicates. Restart once from
        // zero on an early rejection, with smaller USB chunks, never after activation.
        if !usb.wifi && !otaCanRetry && reason==nil && !otaLegacyRestarted && !otaFinishSent && offset>0 && offset<data.count/10 {
            otaLegacyRestarted=true;otaUsesBase64=false;otaWaitingChunk=false;otaExpected=0;otaChunkStart=0;otaRetries=0;otaChunkSize=256;otaProgress=0;otaLast=Date();otaStarted=otaLast;otaLastUIUpdate = .distantPast
            otaStatus="Primo tentativo rifiutato. Nuovo trasferimento da zero con blocchi USB da 256 byte…"
            usb.enqueue(["type":"ota_abort"])
            usb.enqueue(["type":"ota_begin","size":data.count,"sha256":LAN.hex(SHA256.hash(data:data))])
            return
        }
        let detail=[reason,code == "ESP_OK" ? nil : code].compactMap{$0}.joined(separator:" · ")
        stopOTA("Aggiornamento firmware rifiutato · offset "+String(offset)+" byte"+(detail.isEmpty ? " (firmware precedente: dettaglio non disponibile).":" · "+detail))
    }
    private var lastPing=Date.distantPast,lastStatus=Date.distantPast,lastAttempt=Date.distantPast,lastSync=Date.distantPast,lastTransport:Bool?=nil
    private var deviceRevision=""
    private var firmwareOK=false
    private var deviceCapacity=Profile.maxPages
    private var deviceSupportsDetailedIcons=false
    private var deviceSupportsLargeIcons=false
    private let configURL:URL
    init(){
        let folder=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("DeskPad Studio",isDirectory:true)
        configURL=folder.appendingPathComponent("profile.json")
        var p=Profile.defaults
        for i in p.tiles.indices where p.tiles[i].kind=="app" {
            let bundleIDs=["com.apple.finder","com.apple.Safari","com.apple.Terminal","com.apple.Music"]
            if i<bundleIDs.count,let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:bundleIDs[i]) {p.tiles[i].target=url.path}
            p.tiles[i].icon=Icons.appPNG(at:p.tiles[i].target)
        }
        if let data=try? Data(contentsOf:configURL),var saved=try? JSONDecoder().decode(Profile.self,from:data),saved.validTileLayout {
            Icons.restoreLegacyAppIcons(in:&saved)
            p=saved
        }
        draft=p;applied=p;root=p;deviceDraft=p.device;batteryDraft=p.battery
        preparePhotos()
        if let data=try? Data(contentsOf:libraryURL),var saved=try? JSONDecoder().decode(LayoutLibrary.self,from:data),saved.layouts.allSatisfy({$0.profile.validTileLayout}) {
            for i in saved.layouts.indices {Icons.restoreLegacyAppIcons(in:&saved.layouts[i].profile)}
            library=saved
        }
        loginEnabled=SMAppService.mainApp.status == .enabled
        configureTimer(fast:false)
    }
    private func configureTimer(fast:Bool){
        timer?.invalidate()
        let next=Timer(timeInterval:fast ? 0.004 : 0.05,repeats:true){[weak self] _ in self?.tick()}
        timer=next;RunLoop.main.add(next,forMode:.common)
    }
    private func setOTAFastMode(_ enabled:Bool){
        if enabled {
            if otaActivity==nil {otaActivity=ProcessInfo.processInfo.beginActivity(options:[.userInitiated,.idleSystemSleepDisabled],reason:"Slate firmware update")}
            configureTimer(fast:true)
        } else if let activity=otaActivity {
            ProcessInfo.processInfo.endActivity(activity);otaActivity=nil;configureTimer(fast:false)
        }
    }
    deinit{timer?.invalidate();if let activity=otaActivity{ProcessInfo.processInfo.endActivity(activity)}}
    func profile(_ id:String)->Profile? {id=="root" ? root : library.layouts.first(where:{$0.id==id})?.profile}
    func persistLibrary() throws {try FileManager.default.createDirectory(at:configURL.deletingLastPathComponent(),withIntermediateDirectories:true);try JSONEncoder().encode(library).write(to:libraryURL,options:.atomic)}
    func activate(_ id:String, push:Bool=false){
        guard var p=profile(id) else {message="Cartella non trovata";return}
        if push {history.append(activeID)}
        p.device=root.device;p.battery=root.battery
        activeID=id;applied=p
        invalidateProfileSync()
    }
    private func invalidateProfileSync(){
        revision=UUID().uuidString.replacingOccurrences(of:"-",with:"").lowercased();synced=false;lastSync = .distantPast
    }
    func editLayout(_ id:String){guard let p=profile(id) else{return};editingID=id;draft=p}
    var hasDraftChanges:Bool { profile(editingID).map { $0 != draft } ?? false }
    var hasDeviceChanges:Bool { deviceDraft != root.device || batteryDraft != root.battery }
    var activeName:String { activeID == "root" ? "Principale" : library.layouts.first(where:{$0.id==activeID})?.name ?? "—" }
    var editingName:String { editingID == "root" ? "Principale" : library.layouts.first(where:{$0.id==editingID})?.name ?? "—" }
    func discardDraft(){editLayout(editingID);message="Modifiche ai pulsanti annullate."}
    func discardDevice(){deviceDraft=root.device;batteryDraft=root.battery;message="Impostazioni annullate."}
    func saveDevice(){
        var next=root;next.device=deviceDraft;next.battery=batteryDraft
        let iconStyleChanged = root.device.showsGrayscaleIcons != next.device.showsGrayscaleIcons
            || (deviceSupportsLargeIcons && root.device.iconEdgeBackground != next.device.iconEdgeBackground)
        do {try FileManager.default.createDirectory(at:configURL.deletingLastPathComponent(),withIntermediateDirectories:true);try JSONEncoder().encode(next).write(to:configURL,options:.atomic)}
        catch {message=error.localizedDescription;return}
        root=next
        preparePhotos()
        if editingID == "root" {draft.device=next.device;draft.battery=next.battery}
        applied.device=next.device;applied.battery=next.battery
        if iconStyleChanged {invalidateProfileSync()}
        settingsRevision=UUID().uuidString.replacingOccurrences(of:"-",with:"").lowercased();settingsSynced=false;lastSettingsSend = .distantPast
        message="Impostazioni salvate sul Mac. In attesa di conferma da Slate."
    }
    func testStandby(){guard settingsSynced,usb.connected,!usb.pending,root.device.standby != "never",otaData==nil else{message="Applica le impostazioni e attendi la conferma prima della prova.";return};usb.enqueue(["type":"standby_test"])}
    func wakeSlate(){guard firmwareOK,usb.connected,otaData==nil else{return};usb.enqueue(["type":"display_wake"])}
    func newLayout(_ name:String,folder:Bool=true){
        let name=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !name.isEmpty else {message="Inserisci un nome.";return}
        var p=Profile(tiles:Profile.blankPage())
        if folder {p.tiles[0]=Tile(label:"Indietro",kind:"back",target:"",color:0x414758)}
        var l=SavedLayout(name:name,profile:p);l.category=folder ? "folder" : "profile"
        library.layouts.append(l)
        do{try persistLibrary();editLayout(l.id)}catch{library.layouts.removeAll{$0.id==l.id};message=error.localizedDescription}
    }
    // Creates a folder without leaving or discarding the layout being edited.
    func createFolder(at index:Int,name:String)->Bool {
        let name=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard otaData==nil,draft.tiles.indices.contains(index),!name.isEmpty else{
            message="Inserisci un nome valido per la cartella.";return false
        }
        var p=Profile(tiles:Profile.blankPage())
        p.tiles[0]=Tile(label:"Indietro",kind:"back",target:"",color:0x414758)
        var folder=SavedLayout(name:name,profile:p);folder.category="folder"
        library.layouts.append(folder)
        do{try persistLibrary()}catch{
            library.layouts.removeAll{$0.id==folder.id};message=error.localizedDescription;return false
        }
        return assignFolder(folder.id,at:index)
    }
    @discardableResult
    func assignFolder(_ id:String,at index:Int)->Bool {
        guard otaData==nil,draft.tiles.indices.contains(index),id != editingID,
              let folder=library.layouts.first(where:{$0.id==id && $0.isFolder}) else{return false}
        let current=draft.tiles[index]
        if current.kind=="folder" && current.target==id{return true}
        let keepAppearance=current.kind=="folder"
        draft.tiles[index]=Tile(label:folder.name,kind:"folder",target:id,
            color:keepAppearance ? current.color : 0x37536F,
            icon:keepAppearance ? (current.icon ?? Icons.folder()) : Icons.folder(),
            columns:current.columns,rows:current.rows)
        message="Cartella collegata. Salva e sincronizza per mostrarla sullo Slate."
        return true
    }
    func folderLocations(_ id:String)->[String] {
        let entries=[("root","Principale",root)]+library.layouts.map{($0.id,$0.name,$0.profile)}
        return entries.flatMap{layoutID,name,saved in
            let p=layoutID==editingID ? draft : saved
            return p.tiles.enumerated().compactMap{index,tile in
                tile.kind=="folder" && tile.target==id ? "\(name) · Pagina \(index/9+1), pulsante \(index%9+1)" : nil
            }
        }
    }
    // Delete only the selected folder; linked subfolders remain in the library.
    @discardableResult
    func deleteFolder(_ id:String)->Bool {
        guard otaData==nil,!selectingFirmware,otaReconnectDeadline==nil,
              let nextLibrary=library.removingFolder(id) else{
            message="Impossibile eliminare la cartella in questo momento.";return false
        }
        let nextRoot=root.removingFolderLinks(to:id)
        let nextDraft=draft.removingFolderLinks(to:id)
        let activeBefore=profile(activeID)
        let rootChanged=nextRoot != root
        let folderName=library.layouts.first(where:{$0.id==id})?.name ?? "Cartella"
        var rootWritten=false
        do {
            let encoder=JSONEncoder()
            let libraryData=try encoder.encode(nextLibrary)
            let rootData=try encoder.encode(nextRoot)
            let previousRootData=try encoder.encode(root)
            try FileManager.default.createDirectory(at:configURL.deletingLastPathComponent(),withIntermediateDirectories:true)
            // Persist link removal from the main layout before removing the folder.
            // If the second atomic write fails, restore the first file.
            if rootChanged {try rootData.write(to:configURL,options:.atomic);rootWritten=true}
            do {try libraryData.write(to:libraryURL,options:.atomic)}
            catch {
                if rootWritten {
                    do {try previousRootData.write(to:configURL,options:.atomic)}
                    catch {
                        // The folder still exists, so there are no dangling references.
                        root=nextRoot
                        if editingID=="root" {draft=nextDraft}
                        if activeID=="root" {activate("root")}
                        message="Cartella non eliminata: alcuni collegamenti principali sono stati rimossi. Errore di ripristino: "+error.localizedDescription
                        return false
                    }
                }
                throw error
            }
        }catch{message="Cartella non eliminata: "+error.localizedDescription;return false}
        root=nextRoot;library=nextLibrary
        if editingID==id {editLayout("root")}
        else {draft=nextDraft}
        // Do not discard unrelated edits. Re-send only if the visible layout changed.
        if activeID==id || history.contains(id) {
            history.removeAll();activate("root")
        }else if activeBefore != profile(activeID) {
            activate(activeID)
        }
        message="Cartella eliminata: "+folderName+". Collegamenti rimossi; sincronizzazione automatica."
        return true
    }
    func chooseRuleApp(_ layoutID:String?=nil){
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.application];panel.directoryURL=URL(fileURLWithPath:"/Applications")
        panel.allowsMultipleSelection=true;panel.canChooseDirectories=false
        guard panel.runModal() == .OK else{return}
        let ids=panel.urls.compactMap{Bundle(url:$0)?.bundleIdentifier}
        guard !ids.isEmpty else{message="Nessuna applicazione valida selezionata.";return}
        guard let i=library.layouts.firstIndex(where:{$0.id==(layoutID ?? editingID) && !$0.isFolder}) else{return}
        for id in ids {
            if let owner=library.owner(of:id,excluding:library.layouts[i].id){
                message="\(id) è già associata a “\(owner.name)”. Rimuovi prima quell’associazione.";return
            }
        }
        updateApps(library.layouts[i].associatedApps+ids,layoutID:library.layouts[i].id)
    }
    func removeRuleApp(_ bundle:String,layoutID:String){
        guard let layout=library.layouts.first(where:{$0.id==layoutID && !$0.isFolder}) else{return}
        updateApps(layout.associatedApps.filter{$0 != bundle},layoutID:layoutID)
    }
    private func updateApps(_ bundles:[String],layoutID:String){
        guard let i=library.layouts.firstIndex(where:{$0.id==layoutID && !$0.isFolder}) else{return}
        let old=library.layouts[i]
        library.layouts[i].associatedApps=bundles
        do{try persistLibrary();lastFront="";message="Applicazioni associate aggiornate."}
        catch{library.layouts[i]=old;message=error.localizedDescription}
    }
    func setAutoProfiles(_ enabled:Bool){library.autoProfiles=enabled;lastFront="";try? persistLibrary()}
    private func autoProfile(){
        guard library.autoProfiles,let id=NSWorkspace.shared.frontmostApplication?.bundleIdentifier,id != Bundle.main.bundleIdentifier,id != lastFront else{return}
        lastFront=id
        let next=library.profileID(for:id)
        // Switching between apps in the same profile keeps the current page/folder.
        guard (history.first ?? activeID) != next else{return}
        history.removeAll();activate(next)
    }
    @discardableResult
    func moveTile(_ from:Int,_ to:Int)->Bool{
        guard draft.tiles.indices.contains(from),draft.tiles.indices.contains(to),
              from != to,draft.tileAnchor(at:from)==from,draft.tileAnchor(at:to)==to else{return false}
        var moved=draft
        moved.tiles.swapAt(from,to)
        guard moved.validTileLayout else{message="I pulsanti non entrano nello spazio disponibile.";return false}
        draft=moved
        return true
    }
    func save(){
        guard draft.validTileLayout else {message="Dimensioni o posizione dei pulsanti non valide.";return}
        if let i=draft.tiles.firstIndex(where:{!Actions.validate($0)}) {message="Pagina \(i/9+1), pulsante \(i%9+1) (\(draft.tiles[i].label)): azione o percorso non valido.";return}
        if draft.tiles.contains(where:{$0.kind=="folder" && (profile($0.target)==nil || $0.target==editingID)}) {message="Scegli una cartella esistente diversa da questa.";return}
        do{try FileManager.default.createDirectory(at:configURL.deletingLastPathComponent(),withIntermediateDirectories:true)
            if editingID=="root" {draft.device=root.device;draft.battery=root.battery;try JSONEncoder().encode(draft).write(to:configURL,options:.atomic);root=draft}
            else if let i=library.layouts.firstIndex(where:{$0.id==editingID}) {library.layouts[i].profile=draft;try persistLibrary()}
        }catch{message=error.localizedDescription;return}
        history.removeAll();activate(editingID)
        message="Profilo salvato. Sincronizzazione automatica."
    }
    func setLogin(_ on:Bool){
        do{if on{try SMAppService.mainApp.register()}else{try SMAppService.mainApp.unregister()}}catch{message=error.localizedDescription}
        loginEnabled=SMAppService.mainApp.status == .enabled
        if SMAppService.mainApp.status == .requiresApproval {message="Autorizza Slate Studio in Impostazioni di Sistema > Generali > Elementi login."}
    }
    func changePort(_ value:String){preferredPort=value;autoConnect=true;pendingTransportReset=true}
    func resetConnection(){
        cancelUSBProbe()
        if wifiSetupInProgress {finishWiFiSetup(error:"Collegamento USB interrotto. Ricollega Slate e riprova.")}
        if otaData != nil {otaStatus=otaFinishSent ? "Connessione persa durante la verifica: esito non confermato." : "Aggiornamento interrotto; riconnetti Slate e riprova.";otaData=nil;otaProgress=nil;otaFinalizing=false;otaFinishSent=false;message=otaStatus};setOTAFastMode(false);usb.disconnect();connectedTransport=nil;detectedIP="";otaCanRetry=false;otaFastSupported=false;otaBase64Supported=false;otaUsesBase64=false;otaWaitingChunk=false;displayedProfile=nil;displayedRevision="";sentProfiles.removeAll();sentOrder.removeAll();usbFirmwareUpdate=false;deviceSupportsTileSpans=false;deviceSupportsQuickBar=false;deviceSupportsQuickBarActions=false;deviceSupportsWiFiRetry=false;deviceShowsStandaloneIcons=false;deviceSupportsDetailedIcons=false;deviceSupportsLargeIcons=false;deviceFirmwareVersion="—";photoTransfer=nil;remotePhotos=["?", "?"];photoRetry = .distantPast;photoStatus="In attesa del dispositivo";synced=false;settingsSynced=false;displayStatus="In attesa del dispositivo";lastSettingsSend = .distantPast;firmwareOK=false;deviceRevision="";lastPing = .distantPast;lastStatus = .distantPast;lastAttempt = .distantPast;lastSync = .distantPast;battery="—";status="Disconnesso"}
    private func buildWiFiCandidates()->(candidates:[NWEndpoint],ipEndpoint:NWEndpoint?){
        var candidates:[NWEndpoint]=[]
        if let service=discovery.endpoint(matching:wifiName) {candidates.append(service)}
        if let name=LAN.endpoint(for:wifiName) {candidates.append(name)}
        let address=LAN.endpoint(for:wifiIP)
        if let address {candidates.append(address)}
        return (candidates,address)
    }
    private func selectUSBPort(from ports: [String]) -> String? {
        if preferredPort.isEmpty {
            return ports.count == 1 ? ports.first : nil
        }
        return ports.contains(preferredPort) ? preferredPort : nil
    }

    private func cancelUSBProbe() {
        guard let probe = usbProbe else { return }
        probe.link.disconnect()
        lastPing = .distantPast
        usbProbe = nil
    }

    // The firmware assigns transport ownership on ping. Pause Wi-Fi writes until
    // USB confirms ownership or the next Wi-Fi ping reclaims it.
    private func advanceUSBHandoff(now: Date, enqueuePing: (Link) -> Void) -> Bool {
        guard autoConnect, connectionMode == .auto, usb.connected, usb.wifi,
              connectedTransport == "wifi", canSwitchTransport else {
            cancelUSBProbe()
            return false
        }

        if usbProbe == nil {
            guard now >= nextUSBProbe else { return false }
            nextUSBProbe = now.addingTimeInterval(8)
            guard let path = selectUSBPort(from: USB.ports()) else { return false }
            let candidate = Link()
            do {
                try candidate.connect(path)
            } catch {
                return false
            }
            enqueuePing(candidate)
            usbProbe = (candidate, now.addingTimeInterval(3))
        }

        guard let probe = usbProbe, now < probe.deadline else {
            cancelUSBProbe()
            return false
        }

        var confirmedStatus: [String: Any]?
        do {
            try probe.link.pump { packet in
                guard packet["v"] as? Int == 1, packet["type"] as? String == "status",
                      !firmwareOK || packet["firmware"] as? Int == 6,
                      wifiName.isEmpty || packet["wifi_name"] as? String == wifiName else { return }
                confirmedStatus = packet
            }
        } catch {
            cancelUSBProbe()
            return false
        }

        guard let confirmedStatus else { return true }
        usbProbe = nil
        usb.disconnect()
        usb = probe.link
        lastPing = now
        receive(confirmedStatus)
        return true
    }

    private func tick(){
        let now=Date()
        if let deadline=wifiSetupDeadline,now>=deadline {
            let detail=wifiSetupAccepted ? wifiRadioStatus : ""
            finishWiFiSetup(error:detail.isEmpty ? "Slate non ha completato la connessione. Controlla la rete e riprova." : detail)
        }
        discovery.setEnabled(autoConnect)
        if let deadline=otaReconnectDeadline,now>=deadline {
            otaReconnectDeadline=nil;otaStatus="Firmware ricevuto, ma il riavvio non è stato confermato. Controlla la connessione."
        }
        if pendingTransportReset && canSwitchTransport {pendingTransportReset=false;if usb.connected {resetConnection()}}
        func enqueuePing(on link: Link) {
            link.enqueue(["type":"ping","local_epoch":Int(now.timeIntervalSince1970)+TimeZone.current.secondsFromGMT(for:now)])
        }
        if advanceUSBHandoff(now: now, enqueuePing: enqueuePing(on:)) { return }
        if otaData==nil && !selectingFirmware {autoProfile()}
        if otaData != nil && otaCanRetry && otaWaitingChunk && !usb.pending && now.timeIntervalSince(otaLast)>5 {retryOTAChunk("ACK non ricevuto")}
        if otaData != nil && now.timeIntervalSince(otaLast)>30 {
            stopOTA(otaFinishSent ? "Timeout durante la verifica: esito non confermato." : "Timeout aggiornamento; il dispositivo non ha confermato il blocco.")
        }
        if connectedTransport != nil {lastTransport=nil}
        if !usb.connected {
            guard now.timeIntervalSince(lastAttempt)>1.5 else{return};lastAttempt=now;ports=USB.ports()
            guard autoConnect else{return}
            let usbAvailable = selectUSBPort(from: ports) != nil
            let wifiEligible = PairingKey.read() != nil && !discovery.permissionDenied && !buildWiFiCandidates().candidates.isEmpty
            let normalSelection: Bool
            switch connectionMode {
            case .auto:
                normalSelection = wifiEligible && (!usbAvailable || lastTransport == false)
            case .usb:
                normalSelection = false
            case .wifi:
                normalSelection = true
            }
            if otaReconnectDeadline == nil ? normalSelection : otaReconnectUsesWiFi {
                guard let key=PairingKey.read() else {
                    status="Configura prima Wi-Fi via USB";return
                }
                if discovery.permissionDenied {
                    status="Abilita Slate Studio in Privacy e Sicurezza → Rete locale."
                    return
                }
                let (candidates,address)=buildWiFiCandidates()
                guard !candidates.isEmpty else {status="Ricerca di Slate sulla rete locale…";return}
                let endpoint: NWEndpoint
                if preferIPNext,let address {
                    endpoint=address
                } else {
                    endpoint=candidates[wifiAttemptIndex%candidates.count]
                    wifiAttemptIndex=(wifiAttemptIndex+1)%candidates.count
                }
                preferIPNext=false
                do{
                    lastTransport=true
                    try usb.connectWiFi(endpoint,key:key)
                    status="Connessione Wi-Fi a Slate…"
                    lastStatus=now;lastPing = .distantPast
                }catch{status=error.localizedDescription}
                return
            }
            let path=selectUSBPort(from: ports)
            if path != nil {lastTransport=false}
            guard let path else{status=ports.count>1 ? "Seleziona la porta USB":"Collega il Slate";return}
            do{try usb.connect(path);status="USB collegata · handshake";lastStatus=now;lastPing = .distantPast}catch{status=error.localizedDescription};return
        }
        if otaData==nil && !selectingFirmware && now.timeIntervalSince(lastStatus)>(usb.wifi || connectedTransport != nil ? 9 : 45){
            let wifi=usb.wifi
            resetConnection();lastAttempt=now
            if wifi {status="Slate non risponde via Wi-Fi. Nuovo tentativo…"}
            return
        }
        if otaData==nil && !selectingFirmware && firmwareOK && applied.pageCount <= deviceCapacity && deviceRevision != revision && !usb.pending && now.timeIntervalSince(lastSync)>15 {sendProfile();lastSync=now}
        if now.timeIntervalSince(lastPing)>2{enqueuePing(on:usb);lastPing=now}
        if otaData==nil && !selectingFirmware && firmwareOK && !settingsSynced && !usb.pending && now.timeIntervalSince(lastSettingsSend)>3 {
            usb.enqueue(["type":"device_settings","settings_revision":settingsRevision,"settings":root.device.packet,"battery":root.battery]);lastSettingsSend=now
        }
        if otaData==nil && !selectingFirmware && firmwareOK && !usb.pending && now.timeIntervalSince(lastMetrics)>2 {usb.enqueue(metrics.packet());lastMetrics=now}
        if !selectingFirmware {syncPhotos(now)}
        do{try usb.pump(fast:(otaData != nil || firmwareOK && deviceRevision != revision) && otaFastSupported) { [weak self] msg in self?.receive(msg) }}catch{
            let detail=error.localizedDescription
            resetConnection();lastAttempt=now
            status=detail;message="Errore connessione: "+detail
        }
    }
    private func sendProfile(){
        sentProfiles[revision]=applied
        sentOrder.removeAll{$0==revision};sentOrder.append(revision)
        while sentOrder.count>8 {sentProfiles.removeValue(forKey:sentOrder.removeFirst())}
        usb.enqueue(["type":"config_begin","revision":revision,"pages":applied.pageCount,"settings":applied.device.packet])
        for (i,t) in applied.tiles.enumerated(){
            let largeIcon=deviceSupportsLargeIcons && t.icon != nil
            let icon=Icons.rgb565(t.icon,background:t.color,detailed:deviceSupportsDetailedIcons,large:largeIcon,
                                  standalone:deviceShowsStandaloneIcons && t.kind=="app",
                                  grayscale:applied.device.showsGrayscaleIcons,
                                  edgeBackground:largeIcon ? applied.device.iconEdgeBackground : nil)
            var tile:[String:Any]=["type":"config_tile","revision":revision,"slot":i,"kind":t.kind,
                                  "media":t.kind=="media" ? t.target:"",
                                  "widget":t.kind=="widget" ? t.target:"",
                                  "label":Icons.label(t.label),"color":t.color,
                                  "columns":t.spanColumns,"rows":t.spanRows,"icon":icon]
            if !icon.isEmpty {
                if largeIcon {tile["icon_encoding"]="rgb565_b64_52"}
                else if deviceSupportsDetailedIcons {tile["icon_encoding"]="rgb565_b64"}
            }
            usb.enqueue(tile)
        }
        usb.enqueue(["type":"config_commit","revision":revision])
        status="Sincronizzazione in corso";synced=false
    }
    private func receive(_ m:[String:Any]){
        guard m["v"] as? Int == 1 else{return}
        switch m["type"] as? String {
        case "status":
            lastStatus=Date()
            let receivedIP=m["wifi_ip"] as? String ?? ""
            let validIP=IPv4Address(receivedIP) == nil || receivedIP=="0.0.0.0" ? "" : receivedIP
            if detectedIP != validIP {detectedIP=validIP}
            let radioStatus: String
            switch m["wifi_state"] as? String {
            case "connected":
                radioStatus=(m["wifi_rssi"] as? Int).map { "Slate collegato al router · segnale \($0) dBm" } ?? "Slate collegato al router"
            case "network_missing":radioStatus="Slate non trova la rete Wi-Fi"
            case "join_failed":radioStatus="Slate non riesce a collegarsi al router"
            case "lost", "disconnected":radioStatus="Slate scollegato dal router"
            case "joining":radioStatus="Slate sta ottenendo un indirizzo IP"
            case "unconfigured":radioStatus="Wi-Fi di Slate da configurare"
            default:radioStatus=""
            }
            let reason=m["wifi_reason"] as? String ?? ""
            let diagnostic: String
            if reason == "AUTH_EXPIRE" {
                diagnostic="Il router non ha risposto all’autenticazione di Slate (AUTH_EXPIRE)"
            } else {
                diagnostic=reason.isEmpty ? radioStatus : radioStatus+" · "+reason
            }
            if !wifiSetupInProgress || wifiSetupAccepted {
                let evidence=WiFiEvidence(
                    ssid:m["wifi_ssid"] as? String ?? "",
                    scan:m["wifi_scan"] as? String ?? "",
                    auth:m["wifi_auth"] as? String ?? "",
                    state:m["wifi_state"] as? String ?? "",
                    reason:reason
                )
                let shown=evidence.hasDetails ? evidence : nil
                if wifiEvidence != shown {wifiEvidence=shown}
            }
            if diagnostic != wifiRadioStatus {wifiRadioStatus=diagnostic}
            if let name=m["wifi_name"] as? String, name != wifiName {
                wifiName=name
                UserDefaults.standard.set(name,forKey:"slate.wifiName")
            }
            if wifiSetupAccepted && !usb.wifi && !detectedIP.isEmpty {
                finishWiFiSetup()
            }
            if usb.wifi {wifiAttemptIndex=0;preferIPNext=false}
            if usb.wifi && !detectedIP.isEmpty && wifiIP != detectedIP {
                wifiIP=detectedIP
                UserDefaults.standard.set(wifiIP,forKey:"slate.wifiIP")
            }
            let transport=usb.wifi ? "wifi" : "usb";if connectedTransport != transport{connectedTransport=transport};firmwareOK=m["firmware"] as? Int == 6
            deviceFirmwareVersion=m["firmware_version"] as? String ?? (firmwareOK ? "0.5.0 (protocollo 6)" : "—")
            usbFirmwareUpdate=m["ota_usb"] as? Bool == true
            deviceSupportsTileSpans=m["tile_spans"] as? Bool == true
            deviceSupportsQuickBar=m["quick_bar_supported"] as? Bool == true
            deviceSupportsQuickBarActions=m["quick_bar_actions_supported"] as? Bool == true
            deviceSupportsWiFiRetry=m["wifi_retry_supported"] as? Bool == true
            deviceShowsStandaloneIcons=m["plain_app_icons"] as? Bool == true
            deviceSupportsDetailedIcons=m["icon_40"] as? Bool == true
            deviceSupportsLargeIcons=m["icon_52"] as? Bool == true
            otaCanRetry=m["ota_retry"] as? Bool == true
            otaFastSupported=m["ota_fast"] as? Bool == true
            otaBase64Supported=m["ota_base64"] as? Bool == true
            if otaReconnectDeadline != nil {otaReconnectDeadline=nil;otaStatus="Slate riconnesso dopo il riavvio · firmware "+deviceFirmwareVersion}
            guard firmwareOK else {status="Firmware non compatibile: aggiorna Slate";synced=false;return}
            remotePhotos=[m["home_photo"] as? String ?? "?",m["lock_photo"] as? String ?? "?"]
            let previousSettings=settingsSynced
            settingsSynced=(m["settings_revision"] as? String == settingsRevision)
            if !previousSettings && settingsSynced {message="Impostazioni confermate dal dispositivo."}
            if m["pwm_ready"] as? Bool == true,let level=m["brightness_applied"] as? Int,let duty=m["pwm_duty"] as? Int {
                displayStatus="\(m["standby_active"] as? Bool == true ? "Standby" : "Attivo") · \(level)% · PWM \(duty)"
            } else {displayStatus="PWM non disponibile (solo acceso/spento)"}
            audioStatus = (m["audio_ready"] as? Bool == true) ? "Codec inizializzato" : "Codec non disponibile"
            deviceCapacity=m["max_pages"] as? Int ?? 1
            deviceRevision=m["revision"] as? String ?? ""
            if deviceRevision != displayedRevision {
                displayedProfile=sentProfiles[deviceRevision]
                displayedRevision=displayedProfile == nil ? "" : deviceRevision
            }
            if deviceRevision==revision && displayedProfile==nil {displayedProfile=applied;displayedRevision=revision}
            let wasSynced=synced;synced=deviceRevision==revision
            if synced && !wasSynced {message="Profilo sincronizzato sul Slate."}
            status=applied.pageCount > deviceCapacity ? "PSRAM non disponibile: riduci a \(deviceCapacity) pagina/e" : synced ? "Slate sincronizzato":"Slate collegato · sincronizzazione"
            if let p=m["battery_percent"] as? Int,let mv=m["battery_mv"] as? Int {battery="~\(p)% · \(mv) mV"}
            else {battery=(m["battery_mode"] as? String)=="absent" ? "Non presente":"Non rilevata / da configurare"}
        case "photo_ack":photoAck(m)
        case "photo_done":
            if let t=photoTransfer,m["slot"] as? Int == t.slot,m["digest"] as? String == t.digest {remotePhotos[t.slot]=t.digest;photoTransfer=nil;photoStatus="Foto ricevuta"}
        case "photo_error":photoTransfer=nil;photoRetry=Date().addingTimeInterval(10);photoStatus="Trasferimento foto rifiutato; riprovo tra 10 s"
        case "wifi_result":
            guard wifiSetupInProgress,!usb.wifi else{return}
            if m["ok"] as? Bool == true {
                wifiSetupAccepted=true
                detectedIP=""
            } else {
                finishWiFiSetup(error:"Slate ha rifiutato la configurazione della rete. Controlla il nome e la password.")
            }
        case "ota_ack":otaAck(m)
        case "ota_retry":
            if otaData != nil && otaWaitingChunk {
                let reason=m["reason"] as? String ?? "Blocco non ricevuto"
                if let offset=m["offset"] as? Int,offset==otaChunkStart {
                    // Only fall back when the device explicitly confirms that the
                    // current offset was NOT written. Never change encoding on a lost ACK.
                    if otaUsesBase64 && (reason=="invalid_chunk_encoding" || reason=="invalid_chunk_base64") {
                        otaUsesBase64=false;otaChunkSize=FirmwareImage.maxHexChunk;otaRetries=0
                        otaStatus="Modalità compatibile: blocchi esadecimali."
                        sendOTAChunk(from:offset)
                    } else {retryOTAChunk(reason)}
                }
                else {stopOTA("Offset non coerente durante la ritrasmissione. Ripeti l’aggiornamento.")}
            }
        case "ota_error":otaRejected(m)
        case "ota_done":
            guard otaData != nil,otaFinishSent else{return}
            otaReconnectUsesWiFi=usb.wifi
            otaData=nil;otaProgress=nil;otaFinalizing=false;otaFinishSent=false
            otaStatus="Firmware ricevuto e verificato. In attesa del riavvio.";message=otaStatus
            resetConnection();lastAttempt=Date();otaReconnectDeadline=Date().addingTimeInterval(60)
        case "config_error":
            guard m["revision"] as? String == revision else{return}
            let missing=m["missing"] as? Int ?? 0
            message="Errore USB: \(m["reason"] as? String ?? "profilo incompleto") (\(missing) pulsanti mancanti). Nuovo tentativo automatico."
        case "quick_action":
            guard otaData==nil,firmwareOK,root.device.showsQuickBar,
                  let action=m["action"] as? String else{return}
            if action=="home" {
                let base=history.first ?? "root"
                history.removeAll()
                if activeID != base {activate(base)}
                return
            }
            let target: String
            switch action {
            case "play":target=root.device.selectedQuickBarPlayer+"_play"
            case "next":target=root.device.selectedQuickBarPlayer+"_next"
            case "previous":target=root.device.selectedQuickBarPlayer+"_prev"
            case "mute":target="mute"
            case "volume_down":target="volume_down"
            case "volume_up":target="volume_up"
            default:return
            }
            let t=Tile(label:Actions.mediaLabel(target),kind:"media",target:target,color:0)
            Actions.run(t){[weak self] result in self?.message=result}
        case "tap":
            guard otaData==nil,let shown=displayedProfile,let r=m["revision"] as? String,r==displayedRevision,
                  let i=m["slot"] as? Int,shown.tiles.indices.contains(i) else{return}
            let t=shown.tiles[i]
            if t.kind=="folder" {if synced && r==revision && history.count<12{activate(t.target,push:true)};return}
            if t.kind=="back" {if synced && r==revision{activate(history.popLast() ?? "root")};return}
            if t.kind=="widget" {return}
            Actions.run(t){[weak self] result in self?.message=result}
        default:break
        }
    }
    func chooseApp(_ i:Int){
        let panel=NSOpenPanel();panel.allowedContentTypes=[.application];panel.directoryURL=URL(fileURLWithPath:"/Applications");panel.canChooseDirectories=false;panel.allowsMultipleSelection=false
        guard panel.runModal() == .OK,let url=panel.url else{return}
        draft.tiles[i].kind="app";draft.tiles[i].target=url.path;draft.tiles[i].label=url.deletingPathExtension().lastPathComponent
        draft.tiles[i].icon=Icons.appPNG(at:url.path)
        draft.tiles[i].importedIcon=nil
    }
    func chooseFile(_ i:Int){
        let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=true
        guard panel.runModal() == .OK,let url=panel.url else{return}
        draft.tiles[i].kind="file";draft.tiles[i].target=url.path;draft.tiles[i].label=url.lastPathComponent;draft.tiles[i].icon=Icons.png(NSWorkspace.shared.icon(forFile:url.path))
    }
    func chooseIcon(_ i:Int){
        let panel=NSOpenPanel();panel.allowedContentTypes=[.png,.jpeg,.tiff,.gif,.image];panel.canChooseDirectories=false
        guard panel.runModal() == .OK,let url=panel.url,let image=NSImage(contentsOf:url),let png=Icons.png(image) else{return}
        draft.tiles[i].icon=png
        draft.tiles[i].importedIcon=true
    }
    func appIcon(_ i:Int){
        let tile=draft.tiles[i]
        guard FileManager.default.fileExists(atPath:tile.target) else{return}
        let icon:Data?
        switch tile.kind {
        case "app": icon=Icons.appPNG(at:tile.target)
        case "file": icon=Icons.png(NSWorkspace.shared.icon(forFile:tile.target))
        default: return
        }
        guard let icon else {message="Icona del Mac non disponibile.";return}
        draft.tiles[i].icon=icon
        draft.tiles[i].importedIcon=nil
    }
    func test(_ i:Int){Actions.run(draft.tiles[i]){[weak self] result in self?.message=result}}
}

extension Color {
    init(rgb:UInt32){self.init(red:Double((rgb>>16)&255)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255)}
    var rgb:UInt32 {guard let c=NSColor(self).usingColorSpace(.deviceRGB) else{return 0x373D49};return UInt32((c.redComponent*255).rounded())<<16 | UInt32((c.greenComponent*255).rounded())<<8 | UInt32((c.blueComponent*255).rounded())}
}
final class AppDelegate:NSObject,NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification:Notification){
        Studio.restoreDockPreference()
        AppUpdater.shared.start()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{false}
}
@main struct SlateStudio:App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var studio=Studio()
    var body:some Scene {
        WindowGroup(id:"editor"){Editor(studio:studio)}
            .defaultSize(width:1120,height:760)
            .windowResizability(.contentMinSize)
        MenuBarExtra("Slate",systemImage:"rectangle.grid.3x2"){MenuContent(studio:studio)}
    }
}
struct MenuContent:View{
    @ObservedObject var studio:Studio
    @Environment(\.openWindow) var openWindow
    var body:some View{Text(studio.status);Text("Batteria: \(studio.battery)");Divider();Button("Apri Slate Studio"){NSApp.activate(ignoringOtherApps:true);openWindow(id:"editor")};if AppUpdater.shared.enabled {Button("Controlla aggiornamenti…"){AppUpdater.shared.check()}} else {Button("Aggiornamenti (non configurati)"){studio.message="Il feed degli aggiornamenti firmati non è ancora configurato."}};Button("Esci"){NSApp.terminate(nil)}}
}

