import Foundation
import Network
import CryptoKit
import Security
import dnssd

final class SlateDiscovery {
    private var browser: NWBrowser?
    private var endpoints: Set<NWEndpoint> = []
    private(set) var permissionDenied=false

    func setEnabled(_ enabled:Bool){
        if !enabled {
            browser?.cancel();browser=nil;endpoints.removeAll();permissionDenied=false
            return
        }
        guard browser==nil else{return}
        let next=NWBrowser(for:.bonjour(type:"_slate._tcp",domain:"local."),using:.tcp)
        browser=next
        next.browseResultsChangedHandler={[weak self,weak next] results,_ in
            guard let self,let next,self.browser === next else{return}
            self.endpoints=Set(results.map(\.endpoint))
        }
        next.stateUpdateHandler={[weak self,weak next] state in
            guard let self,let next,self.browser === next else{return}
            switch state {
            case .waiting(.dns(let code)):self.permissionDenied=code == kDNSServiceErr_PolicyDenied
            case .ready:self.permissionDenied=false
            case .failed:
                self.browser=nil;self.endpoints.removeAll()
            default:break
            }
        }
        next.start(queue:.main)
    }

    func endpoint(matching host:String)->NWEndpoint? {
        let target=host.lowercased().replacingOccurrences(of:".local",with:"")
        if target.isEmpty {return endpoints.count==1 ? endpoints.first : nil}
        return endpoints.first {
            guard case .service(let name,_,_,_) = $0 else{return false}
            return name.lowercased()==target
        }
    }

    deinit{browser?.cancel()}
}

final class LAN {
    private var connection: NWConnection?
    private var nonce = "", secret = ""
    private var rx: UInt32 = 0, tx: UInt32 = 0
    private var buffer = Data(), incoming: [[String:Any]] = [], queue: [Data] = []
    private var sending = false
    private var failure: Error?
    var connected: Bool { connection != nil }
    var pending: Bool { sending || !queue.isEmpty }
    private func err(_ message:String) -> NSError { NSError(domain:"Slate Wi-Fi",code:1,userInfo:[NSLocalizedDescriptionKey:message]) }
    static func hex(_ data: some Sequence<UInt8>) -> String {data.map{String(format:"%02x",$0)}.joined()}
    private func mac(_ direction:String,_ seq:UInt32,_ payload:Data)->String {
        var bytes=Data("\(direction)|\(nonce)|\(seq)|".utf8);bytes.append(payload)
        return Self.hex(HMAC<SHA256>.authenticationCode(for:bytes,using:SymmetricKey(data:Data(secret.utf8))))
    }
    static func endpoint(for host:String)->NWEndpoint? {
        let port=NWEndpoint.Port(rawValue:45820)!
        if let ip=IPv4Address(host) {return .hostPort(host:.ipv4(ip),port:port)}
        if host.hasPrefix("slate-") && host.hasSuffix(".local") {
            return .hostPort(host:NWEndpoint.Host(host),port:port)
        }
        return nil
    }
    func connect(_ endpoint:NWEndpoint,key:String) throws {
        disconnect()
        guard key.count==64 else{throw err("Chiave Wi-Fi non valida")}
        secret=key;let c=NWConnection(to:endpoint,using:.tcp);connection=c
        c.stateUpdateHandler={[weak self,weak c] state in
            guard let self,let c,self.connection === c else{return}
            switch state {
            case .failed(let error):self.failure=error
            case .waiting:
                if c.currentPath?.unsatisfiedReason == .localNetworkDenied {
                    self.failure=self.err("Abilita Slate Studio in Privacy e Sicurezza → Rete locale.")
                }
            case .ready:self.read(c)
            default:break
            }
        };c.start(queue:.main)
    }
    func disconnect(){connection?.cancel();connection=nil;nonce="";secret="";rx=0;tx=0;buffer.removeAll();incoming.removeAll();queue.removeAll();sending=false;failure=nil}
    private func read(_ c:NWConnection){
        c.receive(minimumIncompleteLength:1,maximumLength:8192){[weak self,weak c] data,_,done,error in
            guard let self,let c,self.connection === c else{return}
            if let error{self.failure=error;return};if let data{self.buffer.append(data)}
            while let i=self.buffer.firstIndex(of:10){let line=Data(self.buffer[..<i]);self.buffer.removeSubrange(...i);self.handle(line);if self.failure != nil{return}}
            if self.buffer.count>4750||done{self.failure=self.err("Connessione Wi-Fi terminata o pacchetto troppo grande");return};self.read(c)
        }
    }
    private func handle(_ line:Data){
        guard line.count<=4750 else{failure=err("Pacchetto troppo grande");return}
        if nonce.isEmpty {
            guard let text=String(data:line,encoding:.utf8),text.hasPrefix("HELLO "),text.count==38 else{failure=err("Handshake non valido");return}
            let n=String(text.dropFirst(6));guard n.utf8.allSatisfy({(48...57).contains($0)||(97...102).contains($0)}) else{failure=err("Nonce non valido");return}
            var random=[UInt8](repeating:0,count:16);guard random.withUnsafeMutableBytes({SecRandomCopyBytes(kSecRandomDefault,$0.count,$0.baseAddress!)})==errSecSuccess,let c=connection else{failure=err("Generazione nonce fallita");return}
            let peer=Self.hex(random);nonce=n+"|"+peer;sending=true
            let auth=Data("AUTH \(peer) \(mac("A",0,Data()))\n".utf8)
            c.send(content:auth,completion:.contentProcessed{[weak self,weak c] error in guard let self,let c,self.connection === c else{return};self.sending=false;if let error{self.failure=error}});return
        }
        guard let a=line.firstIndex(of:58),let b=line[line.index(after:a)...].firstIndex(of:58),
              let seqText=String(data:line[..<a],encoding:.utf8),let seq=UInt32(seqText),rx<UInt32.max,seq==rx+1,seqText==String(seq),
              let sig=String(data:line[line.index(after:a)..<b],encoding:.utf8) else{failure=err("Sequenza Wi-Fi non valida");return}
        let payload=Data(line[line.index(after:b)...]);let expected=mac("S",seq,payload)
        guard sig.utf8.count==expected.utf8.count,zip(sig.utf8,expected.utf8).reduce(UInt8(0),{$0|($1.0 ^ $1.1)})==0,
              let packet=(try? JSONSerialization.jsonObject(with:payload)) as? [String:Any] else{failure=err("Autenticazione Wi-Fi fallita");return}
        rx=seq;incoming.append(packet)
    }
    func enqueue(_ object:[String:Any]){
        var p=object;p["v"]=1;guard let data=try? JSONSerialization.data(withJSONObject:p,options:[.withoutEscapingSlashes]),data.count<Link.maximumPayload else{return};queue.append(data)
    }
    func pump(_ receive:([String:Any])->Void)throws{
        if let failure{throw failure};let batch=incoming;incoming.removeAll();for p in batch{receive(p);if connection==nil{return}}
        flush()
    }
    private func flush(){
        guard let c=connection,!nonce.isEmpty,!sending,!queue.isEmpty,failure==nil else{return}
        guard tx<UInt32.max else{failure=err("Sessione scaduta");return}
        let payload=queue.removeFirst()
        tx+=1
        var frame=Data("\(tx):\(mac("C",tx,payload)):".utf8)
        frame.append(payload);frame.append(10)
        sending=true
        c.send(content:frame,completion:.contentProcessed{[weak self,weak c] error in
            guard let self,let c,self.connection === c else{return}
            self.sending=false
            if let error{self.failure=error;return}
            // Advance queued frames as the socket accepts them, independently of Studio's timer.
            self.flush()
        })
    }
}
final class Link {
    // A 52 × 52 RGB565 tile takes 7,212 Base64 characters before JSON overhead.
    static let maximumPayload=7800
    private let serial=USB(),lan=LAN()
    private(set) var wifi=false
    var connected:Bool {wifi ? lan.connected:serial.connected}
    var pending:Bool {wifi ? lan.pending:serial.pending}
    static func ports()->[String]{USB.ports()}
    func connect(_ path:String)throws{disconnect();wifi=false;try serial.connect(path)}
    func connectWiFi(_ endpoint:NWEndpoint,key:String)throws{disconnect();wifi=true;try lan.connect(endpoint,key:key)}
    func disconnect(){serial.disconnect();lan.disconnect();wifi=false}
    func enqueue(_ packet:[String:Any]){if wifi{lan.enqueue(packet)}else{serial.enqueue(packet)}}
    func pump(fast:Bool=false,_ receive:([String:Any])->Void)throws{if wifi{try lan.pump(receive)}else{try serial.pump(fast:fast,receive)}}
}

enum PairingKey {
    private static let service="local.deskpad.studio.wifi"
    private static var query:[String:Any] { [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:"device"] }
    static func read()->String? {var q=query;q[kSecReturnData as String]=true;q[kSecMatchLimit as String]=kSecMatchLimitOne;var item:CFTypeRef?;guard SecItemCopyMatching(q as CFDictionary,&item)==errSecSuccess,let d=item as? Data else{return nil};return String(data:d,encoding:.utf8)}
    static func new()throws->String {
        var bytes=[UInt8](repeating:0,count:32);let status=bytes.withUnsafeMutableBytes{SecRandomCopyBytes(kSecRandomDefault,$0.count,$0.baseAddress!)}
        guard status==errSecSuccess else{throw NSError(domain:NSOSStatusErrorDomain,code:Int(status))};let key=LAN.hex(bytes)
        let data=Data(key.utf8);var q=query;q[kSecValueData as String]=data
        var result=SecItemAdd(q as CFDictionary,nil);if result==errSecDuplicateItem {result=SecItemUpdate(query as CFDictionary,[kSecValueData as String:data] as CFDictionary)}
        guard result==errSecSuccess else{throw NSError(domain:NSOSStatusErrorDomain,code:Int(result))};return key
    }
}
