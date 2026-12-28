import Foundation
import AppKit
import CoreGraphics

struct Tile: Codable, Equatable {
    var label: String
    var kind: String
    var target: String
    var color: UInt32
    var icon: Data? = nil
    var columns: Int? = nil
    var rows: Int? = nil
    var importedIcon: Bool? = nil
    var spanColumns: Int { kind == "none" ? 1 : columns ?? 1 }
    var spanRows: Int { kind == "none" ? 1 : rows ?? 1 }

    func occupiedCells(at index: Int) -> [Int] {
        let local = index % 9
        guard (1...(3 - local % 3)).contains(spanColumns),
              (1...(3 - local / 3)).contains(spanRows) else { return [] }
        return (0..<spanRows).flatMap { row in
            (0..<spanColumns).map { col in index + row * 3 + col }
        }
    }

}

struct WiFiEvidence: Equatable {
    let network: String?
    let authentication: String?

    init(ssid: String, scan: String, auth: String, state: String, reason: String) {
        let name=ssid.isEmpty ? "La rete indicata" : "«"+ssid+"»"
        if state=="connected" || auth=="accepted" {
            network="Rete trovata · "+name
        } else {
            switch scan {
            case "searching":network="Cerco "+name+"…"
            case "found":network="Rete trovata · "+name
            case "missing":network="Rete non rilevata nella scansione · "+name
            case "unavailable":network="Scansione non disponibile"
            default:network=state=="network_missing" ? "Rete non trovata" : nil
            }
        }

        if state=="connected" || auth=="accepted" {
            authentication="Credenziali accettate dal router"
        } else if scan=="searching" {
            authentication=nil
        } else if auth=="rejected" || reason=="AUTH_FAIL" {
            authentication="Accesso rifiutato dal router. Controlla la password."
        } else if auth=="timeout" || reason=="AUTH_EXPIRE" {
            authentication="Il router non ha risposto. Password non verificata."
        } else if auth=="handshake_timeout" || ["4WAY_HANDSHAKE_TIMEOUT","HANDSHAKE_TIMEOUT"].contains(reason) {
            authentication="Verifica delle credenziali interrotta. Password non verificata."
        } else {
            authentication=scan=="found" ? "In attesa della verifica delle credenziali…" : nil
        }
    }

    var hasDetails: Bool {network != nil || authentication != nil}
}

struct DeviceSettings: Codable, Equatable {
    var standby = "clock"
    var timeout = 60
    var brightness = 67
    var idleBrightness = 20
    var sound = "click"
    var volume = 30
    var showTime = true
    var showConnection = true
    var showBattery = true
    var showDate = true
    var hour24 = true
    var showLabels = true
    var dots = true
    var background: UInt32 = 0x101218
    var accent: UInt32 = 0xF5F7FA
    var homePhoto: Data? = nil
    var lockPhoto: Data? = nil
    var quickBar: Bool? = nil
    var quickBarPlayer: String? = nil
    var quickBarActions: [String]? = nil
    var grayscaleIcons: Bool? = nil
    var showsQuickBar: Bool { quickBar ?? false }
    var showsGrayscaleIcons: Bool { grayscaleIcons ?? false }
    var iconEdgeBackground: UInt32? { homePhoto == nil ? background : nil }
    var selectedQuickBarPlayer: String { quickBarPlayer == "spotify" ? "spotify" : "music" }

    static let validQuickBarActions: Set<String> = ["play", "next", "previous", "volume_down", "volume_up", "mute", "standby", "home", "none"]
    static let defaultQuickBarActions: [String] = ["play", "mute", "standby", "home"]

    var normalizedQuickBarActions: [String] {
        let defaults = DeviceSettings.defaultQuickBarActions
        let source = quickBarActions ?? defaults
        var result: [String] = []
        for i in 0..<4 {
            if i < source.count && DeviceSettings.validQuickBarActions.contains(source[i]) {
                result.append(source[i])
            } else {
                result.append(defaults[i])
            }
        }
        return result
    }

    var packet: [String:Any] {
        ["standby":standby,"timeout":timeout,"brightness":brightness,"idle_brightness":idleBrightness,
         "sound":sound,"volume":volume,"show_time":showTime,"show_connection":true,"show_battery":showBattery,
         "quick_bar":showsQuickBar,"quick_bar_actions":normalizedQuickBarActions,"show_date":showDate,"hour24":hour24,"show_labels":showLabels,"dots":dots,"background":background,"accent":accent]
    }
}

struct Profile: Codable, Equatable {
    var tiles: [Tile]
    var battery = "keep"
    var settings: DeviceSettings? = nil // optional for v0.2 profile migration
    var device: DeviceSettings { get { settings ?? DeviceSettings() } set { settings = newValue } }
    static let maxPages = 6
    var pageCount: Int { tiles.count / 9 }
    var validSize: Bool { tiles.count >= 9 && tiles.count <= Self.maxPages * 9 && tiles.count % 9 == 0 }
    var validTileLayout: Bool {
        guard validSize else { return false }
        var occupied: Set<Int> = []
        for (index, tile) in tiles.enumerated() where tile.kind != "none" {
            let cells = tile.occupiedCells(at: index)
            guard !cells.isEmpty, occupied.isDisjoint(with: cells) else { return false }
            occupied.formUnion(cells)
        }
        return true
    }

    func tileAnchor(at index: Int) -> Int {
        let start = index / 9 * 9
        return (start..<(start + 9)).first {
            tiles[$0].kind != "none" && tiles[$0].occupiedCells(at: $0).contains(index)
        } ?? index
    }

    func resizingTile(at index: Int, columns: Int, rows: Int) -> Profile? {
        guard tiles.indices.contains(index), tiles[index].kind != "none" else { return nil }
        var resized = self
        resized.tiles[index].columns = columns == 1 ? nil : columns
        resized.tiles[index].rows = rows == 1 ? nil : rows
        return resized.validTileLayout ? resized : nil
    }

    static func blankPage() -> [Tile] { Array(repeating: Tile(label: "", kind: "none", target: "", color: 0x262A33), count: 9) }
    func removingFolderLinks(to id:String)->Profile {
        var result=self
        for index in result.tiles.indices where result.tiles[index].kind=="folder" && result.tiles[index].target==id {
            result.tiles[index]=Self.blankPage()[0]
        }
        return result
    }
    static var defaults: Profile {
        Profile(tiles: [
            Tile(label: "Finder", kind: "app", target: "/System/Library/CoreServices/Finder.app", color: 0x275CB3),
            Tile(label: "Safari", kind: "app", target: "/Applications/Safari.app", color: 0x236A9A),
            Tile(label: "Terminal", kind: "app", target: "/System/Applications/Utilities/Terminal.app", color: 0x373D49),
            Tile(label: "Music", kind: "app", target: "/System/Applications/Music.app", color: 0xA13F62),
            Tile(label: "Play / pause", kind: "media", target: "music_play", color: 0x6246A6),
            Tile(label: "Next", kind: "media", target: "music_next", color: 0x6246A6),
            Tile(label: "Volume -", kind: "media", target: "volume_down", color: 0x286D65),
            Tile(label: "Volume +", kind: "media", target: "volume_up", color: 0x286D65),
            Tile(label: "Mute", kind: "media", target: "mute", color: 0x414758)
        ])
    }
}

enum Icons {
    static let side = 32
    static func appPNG(at path: String) -> Data? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        if let bundle = Bundle(path: path) {
            for key in ["CFBundleIconFile", "CFBundleIconName"] {
                guard let name = bundle.object(forInfoDictionaryKey: key) as? String, !name.isEmpty else { continue }
                let filename = (name as NSString).pathExtension.isEmpty ? name + ".icns" : name
                if let url = bundle.resourceURL?.appendingPathComponent(filename),
                   let image = NSImage(contentsOf: url), let icon = png(image, trimAppPadding: true) {
                    return icon
                }
            }
        }
        return png(NSWorkspace.shared.icon(forFile: path), trimAppPadding: true)
    }

    static func restoreLegacyAppIcons(in profile: inout Profile) {
        for i in profile.tiles.indices {
            let tile = profile.tiles[i]
            guard tile.kind == "app", tile.importedIcon != true, let icon = tile.icon,
                  let bitmap = NSBitmapImageRep(data: icon), isMonochrome(bitmap),
                  let original = appPNG(at: tile.target) else { continue }
            profile.tiles[i].icon = original
        }
    }

    private static func isMonochrome(_ bitmap: NSBitmapImageRep) -> Bool {
        for y in stride(from: 0, to: bitmap.pixelsHigh, by: 2) {
            for x in stride(from: 0, to: bitmap.pixelsWide, by: 2) {
                guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                      c.alphaComponent > 0.5 else { continue }
                let spread = max(c.redComponent, c.greenComponent, c.blueComponent)
                           - min(c.redComponent, c.greenComponent, c.blueComponent)
                if spread > 0.10 { return false }
            }
        }
        return true
    }

    // A real bitmap icon, so the ESP32 shows a folder rather than the fallback DIR text.
    static func folder() -> Data? {
        let image=NSImage(size:NSSize(width:128,height:128),flipped:false){_ in
            NSColor(calibratedRed:0.94,green:0.64,blue:0.20,alpha:1).setFill()
            NSBezierPath(roundedRect:NSRect(x:10,y:67,width:52,height:34),xRadius:8,yRadius:8).fill()
            NSBezierPath(roundedRect:NSRect(x:10,y:26,width:108,height:62),xRadius:10,yRadius:10).fill()
            NSColor(calibratedRed:1,green:0.79,blue:0.34,alpha:1).setFill()
            NSBezierPath(roundedRect:NSRect(x:10,y:19,width:108,height:60),xRadius:10,yRadius:10).fill()
            return true
        }
        return png(image)
    }
    static func png(_ image: NSImage, trimAppPadding: Bool = false) -> Data? {
        // Bound stored images to 128x128, while preserving aspect ratio and transparency.
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil), cg.width > 0, cg.height > 0,
              let ctx = CGContext(data: nil, width: 128, height: 128, bitsPerComponent: 8, bytesPerRow: 512,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return nil }
        let scale = min(128.0 / Double(cg.width), 128.0 / Double(cg.height))
        let w = Double(cg.width)*scale, h = Double(cg.height)*scale
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x:(128-w)/2,y:(128-h)/2,width:w,height:h))
        if trimAppPadding, let pixels = ctx.data?.assumingMemoryBound(to: UInt8.self) {
            var left = 128, top = 128, right = -1, bottom = -1
            for y in 0..<128 {
                for x in 0..<128 where pixels[y * 512 + x * 4 + 3] >= 112 {
                    left = min(left, x); right = max(right, x)
                    top = min(top, y); bottom = max(bottom, y)
                }
            }
            guard right >= left, bottom >= top else { return nil }
            let artworkWidth = right - left + 1
            let artworkHeight = bottom - top + 1
            let zoom = min(1.15, 120.0 / Double(max(artworkWidth, artworkHeight)))
            if zoom > 1 {
                let centerX = Double(left + right + 1) / 2
                let centerY = 128 - Double(top + bottom + 1) / 2
                ctx.clear(CGRect(x: 0, y: 0, width: 128, height: 128))
                ctx.draw(cg, in: CGRect(x: 64 + ((128-w)/2-centerX)*zoom,
                                       y: 64 + ((128-h)/2-centerY)*zoom,
                                       width: w*zoom, height: h*zoom))
            }
        }
        guard let result = ctx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: result).representation(using: .png, properties: [:])
    }
    static let detailedSide = 40
    static let largeSide = 52

    static func rgb565(_ data: Data?, background: UInt32, detailed: Bool = false, large: Bool = false,
                       standalone: Bool = false, grayscale: Bool = false, edgeBackground: UInt32? = nil) -> String {
        let side = large ? largeSide : detailed ? detailedSide : self.side
        guard let data, let image = NSImage(data: data), let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side*4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return "" }
        let scale = min(Double(side)/Double(cg.width), Double(side)/Double(cg.height))
        let w = Double(cg.width)*scale, h = Double(cg.height)*scale
        let frame = CGRect(x:(Double(side)-w)/2,y:(Double(side)-h)/2,width:w,height:h)
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: frame)
        guard let pixels = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return "" }
        if large {
            var left = side, top = side, right = -1, bottom = -1
            for y in 0..<side {
                for x in 0..<side where pixels[(y * side + x) * 4 + 3] >= 112 {
                    left = min(left, x); top = min(top, y)
                    right = max(right, x); bottom = max(bottom, y)
                }
            }
            if right >= left, bottom >= top {
                let artworkSide = max(right - left + 1, bottom - top + 1)
                let targetSide = Double(side - 4)
                let zoom = targetSide / Double(artworkSide)
                let center = Double(side) / 2
                let artworkX = Double(left + right + 1) / 2
                let artworkY = Double(side) - Double(top + bottom + 1) / 2
                ctx.clear(CGRect(x: 0, y: 0, width: side, height: side))
                ctx.draw(cg, in: CGRect(x: center + (frame.minX - artworkX) * zoom,
                                       y: center + (frame.minY - artworkY) * zoom,
                                       width: w * zoom, height: h * zoom))
            }
        }
        var result = [UInt8]()
        result.reserveCapacity(side*side*2)
        let matte = edgeBackground ?? background
        let br=Int((matte>>16)&255), bg=Int((matte>>8)&255), bb=Int(matte&255)
        let preserveStandalone = standalone && edgeBackground == nil
        let alphaThreshold = edgeBackground != nil ? 1 : preserveStandalone ? 112 : 20
        for i in 0..<(side*side) {
            let j=i*4, a=Int(pixels[j+3])
            let value: Int
            if a < alphaThreshold {
                value = 1
            } else {
                // Without a solid backdrop, preserve standalone icon colors at the edges.
                var red = Int(pixels[j]), green = Int(pixels[j+1]), blue = Int(pixels[j+2])
                if grayscale {
                    let luminance = (299 * red + 587 * green + 114 * blue + 500) / 1000
                    (red, green, blue) = (luminance, luminance, luminance)
                }
                let r=min(255,preserveStandalone ? (red*255+a/2)/a : red+br*(255-a)/255)
                let g=min(255,preserveStandalone ? (green*255+a/2)/a : green+bg*(255-a)/255)
                let b=min(255,preserveStandalone ? (blue*255+a/2)/a : blue+bb*(255-a)/255)
                let packed=(r>>3)<<11 | (g>>2)<<5 | (b>>3)
                value=packed == 1 ? 0 : packed
            }
            result.append(UInt8(value >> 8))
            result.append(UInt8(value & 255))
        }
        if detailed || large { return Data(result).base64EncodedString() }
        let hex=Array("0123456789abcdef".utf8)
        return String(decoding:result.flatMap { [hex[Int($0 >> 4)],hex[Int($0 & 15)]] },as:UTF8.self)
    }
    static func label(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: Locale(identifier:"it_IT"))
        return String(folded.unicodeScalars.map { (32...126).contains($0.value) ? Character(String($0)) : "?" }.prefix(15))
    }
}

struct SavedLayout: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var name: String
    var bundleID: String = ""
    var profile: Profile
    var bundleIDs: [String]? = nil // nil migrates v0.5 single-app profiles
    var category: String? = nil // optional for v0.4 migration
    var isFolder: Bool { category.map { $0 == "folder" } ?? bundleID.isEmpty }
    var associatedApps: [String] {
        get { bundleIDs ?? (bundleID.isEmpty ? [] : [bundleID]) }
        set {
            var seen = Set<String>()
            bundleIDs = newValue.filter { !$0.isEmpty && seen.insert($0).inserted }
            // Keep the first association readable by older versions.
            bundleID = bundleIDs?.first ?? ""
            if category == nil { category = "profile" }
        }
    }
}
struct LayoutLibrary: Codable {
    var layouts: [SavedLayout] = []
    var autoProfiles = false

    func removingFolder(_ id:String)->LayoutLibrary? {
        guard layouts.contains(where:{$0.id==id && $0.isFolder}) else{return nil}
        var result=self
        result.layouts.removeAll{$0.id==id}
        for index in result.layouts.indices {
            result.layouts[index].profile=result.layouts[index].profile.removingFolderLinks(to:id)
        }
        return result
    }
    func profileID(for bundle: String) -> String {
        layouts.first { !$0.isFolder && $0.associatedApps.contains(bundle) }?.id ?? "root"
    }
    func owner(of bundle: String, excluding layoutID: String) -> SavedLayout? {
        layouts.first { !$0.isFolder && $0.id != layoutID && $0.associatedApps.contains(bundle) }
    }
}
