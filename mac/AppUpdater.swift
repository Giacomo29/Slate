import AppKit
#if canImport(Sparkle)
import Sparkle
#endif

// Default local builds do not download executable code. A release build can opt in
// to the established Sparkle updater by supplying a trusted HTTPS feed and EdDSA key.
final class AppUpdater {
    static let shared = AppUpdater()
#if canImport(Sparkle)
    private var controller:SPUStandardUpdaterController?
    var enabled:Bool {controller != nil}
    func start(){
        guard controller==nil,let url=Bundle.main.object(forInfoDictionaryKey:"SUFeedURL") as? String,url.hasPrefix("https://"),let key=Bundle.main.object(forInfoDictionaryKey:"SUPublicEDKey") as? String,Data(base64Encoded:key)?.count==32 else{return}
        controller=SPUStandardUpdaterController(startingUpdater:true,updaterDelegate:nil,userDriverDelegate:nil)
    }
    func check(){controller?.checkForUpdates(nil)}
#else
    var enabled:Bool {false}
    func start(){}
    func check(){}
#endif
}
