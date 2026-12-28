import Foundation
import Darwin

// Nonblocking serial I/O, driven by Studio's main-run-loop timer.
final class USB {
    private var fd: Int32 = -1
    private var previous: termios?
    private var input = Data(), output = Data()
    private var discard = false
    private(set) var port: String?
    var connected: Bool { fd >= 0 }
    static func ports() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: "/dev")) ?? [])
            .filter { $0.hasPrefix("cu.usbmodem") }.sorted().map { "/dev/" + $0 }
    }
    func connect(_ path: String) throws {
        disconnect()
        guard Self.ports().contains(path) else { throw NSError(domain:"DeskPad USB",code:Int(ENOENT)) }
        let handle = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard handle >= 0 else { throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno)) }
        var cfg = termios()
        guard tcgetattr(handle, &cfg) == 0 else { let e=errno; Darwin.close(handle); throw NSError(domain:NSPOSIXErrorDomain,code:Int(e)) }
        let old=cfg
        cfmakeraw(&cfg)
        cfg.c_cflag |= tcflag_t(CLOCAL | CREAD)
        cfsetispeed(&cfg, speed_t(B115200)); cfsetospeed(&cfg, speed_t(B115200))
        guard tcsetattr(handle, TCSANOW, &cfg) == 0 else { let e=errno; Darwin.close(handle); throw NSError(domain:NSPOSIXErrorDomain,code:Int(e)) }
        fd=handle; previous=old; port=path
    }
    func disconnect() {
        if fd >= 0 { if var old=previous { _=tcsetattr(fd,TCSANOW,&old) }; Darwin.close(fd) }
        fd = -1; previous=nil; port=nil; input.removeAll(); output.removeAll(); discard=false
    }
    deinit { disconnect() }
    func enqueue(_ object: [String:Any]) {
        var packet=object; packet["v"]=1
        guard let data=try? JSONSerialization.data(withJSONObject:packet,options:[.withoutEscapingSlashes]),data.count<Link.maximumPayload else { return }
        output.append(data); output.append(10)
    }
    var pending: Bool { !output.isEmpty }
    private func flushOutput(fast:Bool) throws {
        // Nonblocking, bounded writes. Native USB may accept only part of a frame;
        // keep draining while the OS accepts bytes without waiting for another timer.
        var budget=fast ? 8192 : 1024
        for _ in 0..<(fast ? 16 : 1) {
            guard fd >= 0,!output.isEmpty,budget>0 else{return}
            let count=min(output.count,min(budget,fast ? 4608 : 1024))
            let n=output.withUnsafeBytes { bytes in Darwin.write(fd,bytes.baseAddress!,count) }
            if n>0 {output.removeFirst(n);budget-=n}
            else if n==0 {return}
            else if errno==EINTR {continue}
            else if errno==EAGAIN || errno==EWOULDBLOCK {return}
            else {throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))}
        }
    }
    func pump(fast:Bool=false,_ receive: ([String:Any])->Void) throws {
        guard fd >= 0 else { return }
        try flushOutput(fast:fast)
        var chunk=[UInt8](repeating:0,count:4096)
        for _ in 0..<4 {
            let n=chunk.withUnsafeMutableBytes { Darwin.read(fd,$0.baseAddress!, $0.count) }
            if n<0 { if errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR { break }; throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno)) }
            if n==0 { break }
            for b in chunk.prefix(n) {
                if b==10 {
                    if !discard, let obj=(try? JSONSerialization.jsonObject(with:input)) as? [String:Any] { receive(obj); if fd < 0 { return } }
                    input.removeAll(keepingCapacity:true); discard=false
                } else if !discard { if input.count<4096 { input.append(b) } else { discard=true } }
            }
        }
        // A received ACK can enqueue the next frame. Start sending it now;
        // still stop-and-wait, never send a chunk before the prior ACK.
        if fast && fd >= 0 {try flushOutput(fast:true)}
    }
}
