import AppKit
import Foundation

@main struct ProfileTests {
    static func main() throws {
        // Create the legacy JSON shape without bundleIDs.
        let old=SavedLayout(id:"p1",name:"Work",bundleID:"com.example.first",profile:.defaults,category:"profile")
        let data=try JSONEncoder().encode(old)
        let json=try JSONSerialization.jsonObject(with:data) as! [String:Any]
        precondition(json["bundleIDs"] == nil)
        var migrated=try JSONDecoder().decode(SavedLayout.self,from:data)
        precondition(migrated.associatedApps == ["com.example.first"])
        migrated.associatedApps += ["com.example.second","com.example.first",""]
        precondition(migrated.associatedApps == ["com.example.first","com.example.second"])
        let folder=SavedLayout(id:"f",name:"Folder",bundleID:"com.example.folder",profile:.defaults,category:"folder")
        let other=SavedLayout(id:"p2",name:"Other",bundleID:"com.example.other",profile:.defaults,category:"profile")
        let library=LayoutLibrary(layouts:[migrated,folder,other],autoProfiles:true)
        let roundTrip=try JSONDecoder().decode(LayoutLibrary.self,from:JSONEncoder().encode(library))
        precondition(roundTrip.profileID(for:"com.example.first")=="p1")
        precondition(roundTrip.profileID(for:"com.example.second")=="p1")
        precondition(roundTrip.profileID(for:"com.example.other")=="p2")
        precondition(roundTrip.profileID(for:"com.example.folder")=="root")
        precondition(roundTrip.profileID(for:"unknown")=="root")
        precondition(roundTrip.owner(of:"com.example.other",excluding:"p1")?.id=="p2")
        precondition(roundTrip.owner(of:"com.example.first",excluding:"p1")==nil)
        migrated.associatedApps.removeAll()
        precondition(migrated.associatedApps.isEmpty && !migrated.isFolder && migrated.bundleID.isEmpty)
        var settings=DeviceSettings();settings.showConnection=false
        precondition(settings.packet["show_connection"] as? Bool == true)
        let legacyTile = try JSONDecoder().decode(Tile.self, from: Data(#"{"label":"A","kind":"app","target":"/Applications/A.app","color":0}"#.utf8))
        precondition(legacyTile.spanColumns == 1 && legacyTile.spanRows == 1)
        var grid = Profile(tiles: Profile.blankPage() + Profile.blankPage())
        grid.tiles[0] = legacyTile
        let wide = grid.resizingTile(at: 0, columns: 2, rows: 2)!
        precondition(wide.tileAnchor(at: 1) == 0 && wide.tileAnchor(at: 4) == 0)
        precondition(wide.tileAnchor(at: 9) == 9)
        let savedGrid = try JSONDecoder().decode(Profile.self, from: JSONEncoder().encode(wide))
        precondition(savedGrid == wide && savedGrid.validTileLayout)
        precondition(wide.resizingTile(at: 0, columns: 1, rows: 1) == grid)
        grid.tiles[4] = legacyTile
        precondition(grid.resizingTile(at: 0, columns: 2, rows: 2) == nil)
        grid.tiles[8] = legacyTile
        precondition(grid.resizingTile(at: 8, columns: 1, rows: 2) == nil)
        grid.tiles[1] = legacyTile
        grid.tiles[4] = Profile.blankPage()[0]
        grid.tiles[3] = legacyTile
        grid.tiles[1].rows = 2
        precondition(grid.resizingTile(at: 3, columns: 2, rows: 1) == nil)
        let oldDisplay = try JSONDecoder().decode(DeviceSettings.self, from: JSONEncoder().encode(settings))
        precondition(!oldDisplay.showsQuickBar && oldDisplay.selectedQuickBarPlayer == "music")
        settings.quickBar = true
        settings.quickBarPlayer = "spotify"
        precondition(settings.packet["quick_bar"] as? Bool == true)
        let savedDisplay = try JSONDecoder().decode(DeviceSettings.self, from: JSONEncoder().encode(settings))
        precondition(savedDisplay.showsQuickBar && savedDisplay.selectedQuickBarPlayer == "spotify")
        let folderImage = Icons.folder()!
        let detailed = Icons.rgb565(folderImage, background: 0x37536F, detailed: true)
        let raster = Data(base64Encoded: detailed)!
        precondition(raster.count == 40 * 40 * 2 && raster.prefix(2) == Data([0, 1]))
        precondition(Icons.rgb565(folderImage, background: 0x37536F).count == 32 * 32 * 4)
        let tilePacket: [String: Any] = [
            "type": "config_tile", "v": 1, "revision": String(repeating: "f", count: 32),
            "slot": 53, "kind": "mac_shortcut", "label": String(repeating: "\u{005C}", count: 15),
            "media": "", "widget": "", "color": 0xFFFFFF, "columns": 3, "rows": 3,
            "icon": Data(repeating: 0xff, count: raster.count).base64EncodedString(),
            "icon_encoding": "rgb565_b64"
        ]
        let frame = try JSONSerialization.data(withJSONObject: tilePacket, options: [.withoutEscapingSlashes])
        precondition(frame.count < 4607 && frame.count + 76 <= 4750)
        let largeIcon = Icons.rgb565(folderImage, background: 0x37536F, large: true)
        let largeRaster = Data(base64Encoded: largeIcon)!
        precondition(largeRaster.count == 52 * 52 * 2 && largeRaster.prefix(2) == Data([0, 1]))
        let paddedArtwork = CGContext(data: nil, width: 128, height: 128, bitsPerComponent: 8,
                                       bytesPerRow: 512, space: CGColorSpaceCreateDeviceRGB(),
                                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        paddedArtwork.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        paddedArtwork.fill(CGRect(x: 12, y: 62, width: 64, height: 32))
        let paddedIcon = NSBitmapImageRep(cgImage: paddedArtwork.makeImage()!)
            .representation(using: .png, properties: [:])!
        let normalized = [UInt8](Data(base64Encoded: Icons.rgb565(paddedIcon, background: 0, large: true))!)
        let opaque = (0..<(52 * 52)).filter { normalized[$0 * 2] == 0xF8 }
        let x = opaque.map { $0 % 52 }, y = opaque.map { $0 / 52 }
        precondition((46...50).contains(x.max()! - x.min()! + 1))
        precondition((22...26).contains(y.max()! - y.min()! + 1))
        precondition(abs(x.max()! + x.min()! - 51) <= 2 && abs(y.max()! + y.min()! - 51) <= 2)
        paddedArtwork.clear(CGRect(x: 0, y: 0, width: 128, height: 128))
        paddedArtwork.setFillColor(red: 1, green: 0, blue: 0, alpha: 0.25)
        paddedArtwork.fill(CGRect(x: 32, y: 32, width: 64, height: 64))
        let softIcon = NSBitmapImageRep(cgImage: paddedArtwork.makeImage()!)
            .representation(using: .png, properties: [:])!
        let hardEdges = [UInt8](Data(base64Encoded: Icons.rgb565(softIcon, background: 0, large: true, standalone: true))!)
        let softEdges = [UInt8](Data(base64Encoded: Icons.rgb565(softIcon, background: 0, large: true, standalone: true, edgeBackground: 0x0000FF))!)
        let center = (26 * 52 + 26) * 2
        precondition(Array(hardEdges[center...center+1]) == [0, 1])
        precondition(Array(softEdges[center...center+1]) == [0x40, 0x17] && Array(softEdges.prefix(2)) == [0, 1])
        var largeTile = tilePacket
        largeTile["kind"] = "app"
        largeTile["icon"] = largeIcon
        largeTile["icon_encoding"] = "rgb565_b64_52"
        let largeFrame = try JSONSerialization.data(withJSONObject: largeTile, options: [.withoutEscapingSlashes])
        precondition(largeFrame.count < 7800 && largeFrame.count + 76 <= 7900)
        let timeout = WiFiEvidence(ssid: "Mesh", scan: "found", auth: "timeout", state: "disconnected", reason: "AUTH_EXPIRE")
        precondition(timeout.network?.contains("Mesh") == true)
        precondition(timeout.authentication?.contains("Password non verificata") == true)
        let accepted = WiFiEvidence(ssid: "Mesh", scan: "missing", auth: "accepted", state: "joining", reason: "")
        precondition(accepted.authentication == "Credenziali accettate dal router")
        precondition(accepted.network?.hasPrefix("Rete trovata") == true)
        let missing = WiFiEvidence(ssid: "Mesh", scan: "missing", auth: "pending", state: "network_missing", reason: "")
        precondition(missing.authentication == nil && missing.network?.contains("non rilevata") == true)
        let rejected = WiFiEvidence(ssid: "", scan: "", auth: "", state: "join_failed", reason: "AUTH_FAIL")
        precondition(rejected.authentication?.hasPrefix("Accesso rifiutato") == true)
        print("Profile migration and matching passed")
    }
}
