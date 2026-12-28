import Foundation
import AppKit
import ApplicationServices

struct Choice: Identifiable { let id: String; let name: String }
let actionChoices=[Choice(id:"app",name:"Apri applicazione"),Choice(id:"url",name:"Apri sito web"),Choice(id:"file",name:"Apri file o cartella"),Choice(id:"media",name:"Multimedia"),Choice(id:"shortcut",name:"Scorciatoia tastiera"),Choice(id:"mac_shortcut",name:"Comando rapido (macOS)"),Choice(id:"folder",name:"Apri cartella pulsanti"),Choice(id:"back",name:"Torna indietro"),Choice(id:"widget",name:"Widget sistema"),Choice(id:"none",name:"Nessuna azione")]
let mediaChoices=[Choice(id:"music_play",name:"Apple Music: Play / Pausa"),Choice(id:"music_next",name:"Apple Music: Successiva"),Choice(id:"music_prev",name:"Apple Music: Precedente"),Choice(id:"spotify_play",name:"Spotify: Play / Pausa"),Choice(id:"spotify_next",name:"Spotify: Successiva"),Choice(id:"spotify_prev",name:"Spotify: Precedente"),Choice(id:"volume_down",name:"Volume -"),Choice(id:"volume_up",name:"Volume +"),Choice(id:"mute",name:"Mute")]
let shortcutChoices=[Choice(id:"cmd+space",name:"Spotlight"),Choice(id:"cmd+shift+3",name:"Screenshot intero"),Choice(id:"cmd+shift+4",name:"Screenshot selezione"),Choice(id:"cmd+c",name:"Copia"),Choice(id:"cmd+v",name:"Incolla"),Choice(id:"cmd+z",name:"Annulla"),Choice(id:"cmd+tab",name:"Cambia applicazione"),Choice(id:"ctrl+cmd+q",name:"Blocca Mac")]

enum Actions {
    static func mediaLabel(_ target: String) -> String {
        switch target {
        case "music_next", "spotify_next": return "Successiva"
        case "music_prev", "spotify_prev": return "Precedente"
        case "volume_down": return "Volume -"
        case "volume_up": return "Volume +"
        case "mute": return "Mute"
        default: return "Play / pausa"
        }
    }
    static func mediaSymbol(_ target: String) -> String {
        switch target {
        case "music_next", "spotify_next": return "forward.end.fill"
        case "music_prev", "spotify_prev": return "backward.end.fill"
        case "volume_down": return "speaker.wave.1.fill"
        case "volume_up": return "speaker.wave.3.fill"
        case "mute": return "speaker.slash.fill"
        default: return "playpause.fill"
        }
    }
    static let scripts:[String:String] = [
        "music_play":"tell application \"Music\" to playpause", "music_next":"tell application \"Music\" to next track", "music_prev":"tell application \"Music\" to previous track",
        "spotify_play":"tell application \"Spotify\" to playpause", "spotify_next":"tell application \"Spotify\" to next track", "spotify_prev":"tell application \"Spotify\" to previous track",
        "volume_down":"set v to (output volume of (get volume settings)) - 6\nif v < 0 then set v to 0\nset volume output volume v",
        "volume_up":"set v to (output volume of (get volume settings)) + 6\nif v > 100 then set v to 100\nset volume output volume v",
        "mute":"set volume output muted (not (output muted of (get volume settings)))"
    ]
    static let keyCodes:[String:CGKeyCode] = ["a":0,"s":1,"d":2,"f":3,"h":4,"g":5,"z":6,"x":7,"c":8,"v":9,"b":11,"q":12,"w":13,"e":14,"r":15,"y":16,"t":17,"1":18,"2":19,"3":20,"4":21,"6":22,"5":23,"9":25,"7":26,"8":28,"0":29,"o":31,"u":32,"i":34,"p":35,"l":37,"j":38,"k":40,"n":45,"m":46,"tab":48,"space":49,"return":36,"esc":53,"left":123,"right":124,"down":125,"up":126]
    static func shortcut(_ value:String) -> (CGKeyCode,CGEventFlags)? {
        let parts=value.lowercased().split(separator:"+").map{$0.trimmingCharacters(in:.whitespaces)}
        guard let last=parts.last,let code=keyCodes[last] else { return nil }
        var flags=CGEventFlags()
        for modifier in parts.dropLast() { switch modifier { case "cmd":flags.insert(.maskCommand);case "shift":flags.insert(.maskShift);case "ctrl":flags.insert(.maskControl);case "alt","option":flags.insert(.maskAlternate);default:return nil } }
        return (code,flags)
    }
    // Apple Shortcuts CLI: no shell, scripts or access to shortcut contents.
    static func validShortcutName(_ name:String)->Bool {
        !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty &&
            name.utf8.count<=1024 && !name.hasPrefix("-") &&
            !name.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
    }
    static func listMacShortcuts(completion:@escaping([String],String?)->Void) {
        DispatchQueue.global(qos:.userInitiated).async {
            let process=Process(),output=Pipe()
            process.executableURL=URL(fileURLWithPath:"/usr/bin/shortcuts")
            process.arguments=["list"];process.standardOutput=output;process.standardError=FileHandle.nullDevice
            do {
                try process.run()
                let data=output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                let names=String(decoding:data,as:UTF8.self).components(separatedBy:.newlines)
                    .filter{validShortcutName($0)}
                let unique=Array(Set(names)).sorted{$0.localizedStandardCompare($1) == .orderedAscending}
                DispatchQueue.main.async{completion(process.terminationStatus==0 ? unique : [],process.terminationStatus==0 ? nil : "Impossibile leggere i Comandi Rapidi. Apri l’app Comandi Rapidi e riprova.")}
            } catch {
                DispatchQueue.main.async{completion([],error.localizedDescription)}
            }
        }
    }
    static func runMacShortcut(_ name:String,completion:@escaping(String)->Void) {
        guard validShortcutName(name) else{completion("Nome del comando rapido non valido.");return}
        let process=Process()
        process.executableURL=URL(fileURLWithPath:"/usr/bin/shortcuts")
        process.arguments=["run",name]
        process.standardOutput=FileHandle.nullDevice;process.standardError=FileHandle.nullDevice
        process.terminationHandler={ p in
            let status=p.terminationStatus
            DispatchQueue.main.async{completion(status==0 ? "Comando rapido eseguito: "+name : "Comando rapido non riuscito (codice "+String(status)+"). Verifica nome, autorizzazioni e input nell’app Comandi Rapidi.")}
        }
        // Launch off the UI run loop; interactive shortcuts may remain running.
        DispatchQueue.global(qos:.userInitiated).async {
            do{try process.run()}catch{DispatchQueue.main.async{completion(error.localizedDescription)}}
        }
    }
    static func validate(_ t:Tile) -> Bool {
        switch t.kind {
        case "app":return t.target.hasPrefix("/") && t.target.lowercased().hasSuffix(".app") && FileManager.default.fileExists(atPath:t.target)
        case "file":return t.target.hasPrefix("/") && FileManager.default.fileExists(atPath:t.target)
        case "url":guard let u=URL(string:t.target),let scheme=u.scheme?.lowercased() else{return false};return ["https","http"].contains(scheme) && u.host != nil
        case "media":return scripts[t.target] != nil
        case "shortcut":return shortcut(t.target) != nil
        case "mac_shortcut":return validShortcutName(t.target)
        case "folder":return UUID(uuidString:t.target) != nil
        case "widget":return ["cpu","ram","thermal"].contains(t.target)
        case "back","none":return true
        default:return false
        }
    }
    static func run(_ t:Tile, completion:@escaping(String)->Void) {
        guard validate(t) else { completion("Azione non valida: \(t.label)");return }
        switch t.kind {
        case "app":NSWorkspace.shared.openApplication(at:URL(fileURLWithPath:t.target),configuration:NSWorkspace.OpenConfiguration()) { _,error in DispatchQueue.main.async{completion(error?.localizedDescription ?? "Aperta: \(t.label)")} }
        case "file":completion(NSWorkspace.shared.open(URL(fileURLWithPath:t.target)) ? "Aperto: \(t.label)":"Impossibile aprire il file")
        case "url":if let u=URL(string:t.target){completion(NSWorkspace.shared.open(u) ? "Aperto: \(t.label)":"Impossibile aprire il sito")}
        case "media":
            guard let script=scripts[t.target] else{return}
            let p=Process();p.executableURL=URL(fileURLWithPath:"/usr/bin/osascript");p.arguments=["-e",script]
            let errors=Pipe();p.standardError=errors;p.standardOutput=FileHandle.nullDevice
            p.terminationHandler={ process in let data=errors.fileHandleForReading.readDataToEndOfFile();DispatchQueue.main.async{completion(process.terminationStatus==0 ? "Eseguito: \(t.label)":String(data:data,encoding:.utf8) ?? "Errore multimedia")} }
            do{try p.run()}catch{completion(error.localizedDescription)}
        case "mac_shortcut":runMacShortcut(t.target,completion:completion)
        case "shortcut":
            guard CGPreflightPostEventAccess() || CGRequestPostEventAccess() else {
                completion("macOS non autorizza questa copia di Slate Studio a inviare tasti. Se è già attiva in Accessibilità, rimuovi la voce e aggiungi di nuovo l’app installata.")
                return
            }
            guard let (code,flags)=shortcut(t.target),let down=CGEvent(keyboardEventSource:nil,virtualKey:code,keyDown:true),let up=CGEvent(keyboardEventSource:nil,virtualKey:code,keyDown:false) else{return}
            down.flags=flags;up.flags=flags;down.post(tap:.cghidEventTap);up.post(tap:.cghidEventTap);completion("Eseguito: \(t.label)")
        default:completion("Nessuna azione")
        }
    }
}
