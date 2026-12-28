import SwiftUI
import AppKit

private enum StudioSection: String, CaseIterable, Identifiable, Codable {
    case overview, buttons, folders, profiles, display, audio, battery, network, updates
    var id: String { rawValue }
    var title: String {
        switch self {
        case .overview: return "Panoramica"
        case .buttons: return "Pulsanti"
        case .folders: return "Cartelle"
        case .profiles: return "Profili"
        case .display: return "Display"
        case .audio: return "Audio"
        case .battery: return "Batteria"
        case .network: return "Connessione"
        case .updates: return "Aggiornamenti"
        }
    }
    var icon: String {
        switch self {
        case .overview: return "rectangle.connected.to.line.below"
        case .buttons: return "square.grid.3x3"
        case .folders: return "folder"
        case .profiles: return "square.stack"
        case .display: return "sun.max"
        case .audio: return "speaker.wave.2"
        case .battery: return "battery.75percent"
        case .network: return "wifi"
        case .updates: return "arrow.down.circle"
        }
    }
    var deviceSettings: Bool { [.display, .audio, .battery].contains(self) }
    var group: String {
        switch self {
        case .overview, .buttons, .folders, .profiles: return "WORKSPACE"
        case .display, .audio, .battery, .network, .updates: return "DISPOSITIVO"
        }
    }
}

private struct NavigationPreferences: Codable {
    var hiddenSections: Set<String>
    var sectionOrder: [String]

    static let defaultOrder: [String] = StudioSection.allCases.map { $0.rawValue }

    static let `default` = NavigationPreferences(
        hiddenSections: [],
        sectionOrder: defaultOrder
    )

    func isVisible(_ section: StudioSection) -> Bool {
        if section == .buttons { return true }
        return !hiddenSections.contains(section.rawValue)
    }

    func orderedSections() -> [StudioSection] {
        var seen = Set<String>()
        var ordered: [StudioSection] = []
        for rawValue in sectionOrder {
            if let sec = StudioSection(rawValue: rawValue), !seen.contains(sec.rawValue) {
                seen.insert(sec.rawValue)
                ordered.append(sec)
            }
        }
        let missing = StudioSection.allCases.filter { !seen.contains($0.rawValue) }
        return ordered + missing
    }

    func visibleSections() -> [StudioSection] {
        orderedSections().filter { isVisible($0) }
    }

    func groupedSections(includeHidden: Bool = false) -> [(group: String, sections: [StudioSection])] {
        let sections = includeHidden ? orderedSections() : visibleSections()
        let workspace = sections.filter { $0.group == "WORKSPACE" }
        let device = sections.filter { $0.group == "DISPOSITIVO" }
        var result: [(String, [StudioSection])] = []
        if !workspace.isEmpty { result.append(("WORKSPACE", workspace)) }
        if !device.isEmpty { result.append(("DISPOSITIVO", device)) }
        return result
    }
}

private class NavigationPreferencesStore: ObservableObject {
    static let shared = NavigationPreferencesStore()

    @Published var preferences: NavigationPreferences {
        didSet { save() }
    }

    private let userDefaultsKey = "SlateStudioNavigationPreferences"

    private init() {
        if let data = UserDefaults.standard.data(forKey: userDefaultsKey),
           let decoded = try? JSONDecoder().decode(NavigationPreferences.self, from: data) {
            preferences = decoded
        } else {
            preferences = .default
        }
    }

    private func save() {
        if let encoded = try? JSONEncoder().encode(preferences) {
            UserDefaults.standard.set(encoded, forKey: userDefaultsKey)
        }
    }

    func toggleVisibility(_ section: StudioSection) {
        guard section != .buttons else { return }
        if preferences.hiddenSections.contains(section.rawValue) {
            preferences.hiddenSections.remove(section.rawValue)
        } else {
            preferences.hiddenSections.insert(section.rawValue)
        }
    }

    func moveSection(_ section: StudioSection, offset: Int) {
        let normalized = preferences.orderedSections()
        guard let currentIndex = normalized.firstIndex(of: section) else { return }
        let newIndex = currentIndex + offset
        guard newIndex >= 0 && newIndex < normalized.count else { return }
        let targetSection = normalized[newIndex]
        guard targetSection.group == section.group else { return }
        var newOrder = normalized.map { $0.rawValue }
        newOrder.remove(at: currentIndex)
        newOrder.insert(section.rawValue, at: newIndex)
        preferences.sectionOrder = newOrder
    }

    func reset() {
        preferences = .default
    }
}

private struct NavigationCustomizerView: View {
    @ObservedObject var navPrefs: NavigationPreferencesStore
    @Binding var currentSection: StudioSection
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text("Personalizza navigazione")
                    .font(.title2.weight(.semibold))
                Spacer()
                Button("Chiudi") { dismiss() }
                    .accessibilityLabel("Chiudi personalizzazione navigazione")
            }
            .padding()

            Divider()

            // Content
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(navPrefs.preferences.groupedSections(includeHidden: true), id: \.group) { group in
                        VStack(alignment: .leading, spacing: 12) {
                            Text(group.group)
                                .font(.headline)
                                .foregroundStyle(.secondary)

                            ForEach(group.sections) { section in
                                NavigationSectionRow(
                                    section: section,
                                    navPrefs: navPrefs,
                                    currentSection: $currentSection
                                )
                            }
                        }
                    }
                }
                .padding()
            }

            Divider()

            // Footer
            HStack {
                Button("Ripristina ordine predefinito") {
                    navPrefs.reset()
                }
                .accessibilityLabel("Ripristina ordine di navigazione predefinito")

                Spacer()

                Button("Fatto") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("Concludi personalizzazione navigazione")
            }
            .padding()
        }
        .frame(minWidth: 400, idealHeight: 400)
    }
}

private struct NavigationSectionRow: View {
    let section: StudioSection
    @ObservedObject var navPrefs: NavigationPreferencesStore
    @Binding var currentSection: StudioSection

    var body: some View {
        HStack {
            // Visibility toggle
            Toggle(isOn: Binding(
                get: { navPrefs.preferences.isVisible(section) },
                set: { _ in navPrefs.toggleVisibility(section) }
            )) {
                HStack {
                    Image(systemName: section.icon)
                        .frame(width: 20)
                    Text(section.title)
                        .fontWeight(currentSection == section ? .semibold : .regular)
                }
            }
            .disabled(section == .buttons)
            .accessibilityLabel("Mostra o nascondi sezione \(section.title)")

            Spacer()

            // Move controls
            HStack(spacing: 4) {
                Button(action: { moveSection(up: true) }) {
                    Image(systemName: "chevron.up")
                }
                .disabled(!canMoveUp)
                .accessibilityLabel("Sposta \(section.title) verso l'alto")

                Button(action: { moveSection(up: false) }) {
                    Image(systemName: "chevron.down")
                }
                .disabled(!canMoveDown)
                .accessibilityLabel("Sposta \(section.title) verso il basso")
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 2)
    }

    private var canMoveUp: Bool {
        guard let currentIndex = preferences.sectionOrder.firstIndex(of: section.rawValue) else { return false }
        guard currentIndex > 0 else { return false }

        // Check if we can move within the same group
        let previousSection = StudioSection(rawValue: preferences.sectionOrder[currentIndex - 1])
        return previousSection?.group == section.group
    }

    private var canMoveDown: Bool {
        guard let currentIndex = preferences.sectionOrder.firstIndex(of: section.rawValue) else { return false }
        guard currentIndex < preferences.sectionOrder.count - 1 else { return false }

        // Check if we can move within the same group
        let nextSection = StudioSection(rawValue: preferences.sectionOrder[currentIndex + 1])
        return nextSection?.group == section.group
    }

    private func moveSection(up: Bool) {
        let offset = up ? -1 : 1
        navPrefs.moveSection(section, offset: offset)
    }

    private var preferences: NavigationPreferences {
        navPrefs.preferences
    }
}

private struct StudioCard<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title; self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title3.weight(.semibold))
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Color.primary.opacity(0.09)))
        .shadow(color: .black.opacity(0.045), radius: 5, x: 0, y: 2)
    }
}

struct Editor: View {
    @ObservedObject var studio: Studio
    @StateObject private var navPrefs = NavigationPreferencesStore.shared
    @State private var section: StudioSection = .buttons
    @State private var selected = 0
    @State private var resizeStart: Tile?
    @State private var page = 0
    @State private var confirmDelete = false
    @State private var confirmClear = false
    @State private var confirmDiscard = false
    @State private var pendingLayout: String?
    @State private var pendingCreation: Bool?
    @State private var creationFolder: Bool = true
    @State private var createDialog = false
    @State private var newName = ""
    @State private var folderTile: Int?
    @State private var folderName = ""
    @State private var createLinkedFolder = false
    @State private var folderToDelete: SavedLayout?
    @State private var confirmFolderDelete = false
    @State private var ssid = ""
    @State private var password = ""
    @State private var actionSearch = ""
    @State private var macShortcuts:[String]=[]
    @State private var loadingMacShortcuts=false
    @State private var macShortcutsMessage=""
    @State private var photoFill = true
    @State private var showNavigationCustomizer = false

    private var safePage: Int { min(max(page, 0), max(studio.draft.pageCount - 1, 0)) }
    private var safeSelected: Int {
        let first = safePage * 9
        let index = min(max(selected, first), min(first + 8, studio.draft.tiles.count - 1))
        return studio.draft.tileAnchor(at: index)
    }
    private var tile: Binding<Tile> { $studio.draft.tiles[safeSelected] }
    private var device: Binding<DeviceSettings> { $studio.deviceDraft }
    private var busy: Bool { studio.otaProgress != nil }
    private var currentVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.6.2" }
    private var availableFolders: [SavedLayout] {
        studio.library.layouts.filter { $0.isFolder && $0.id != studio.editingID }
    }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 880
            let contentWidth = max(320, geo.size.width - (wide ? 206 : 0) - 40)
            VStack(spacing: 0) {
                header(compact: geo.size.width < 630)
                Divider()
                if !wide { compactNavigation; Divider() }
                HStack(spacing: 0) {
                    if wide { sidebar; Divider() }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            sectionHeader
                            sectionContent(width: contentWidth)
                        }
                        .frame(maxWidth: 1300, alignment: .leading)
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .top)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                Divider()
                footer(compact: geo.size.width < 760)
            }
        }
        .frame(minWidth: 460, minHeight: 380)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: studio.editingID) { _ in go(0) }
        .onChange(of: studio.draft.pageCount) { count in
            if page >= count { go(max(0, count - 1)) }
        }
        .alert(creationFolder ? "Nuova cartella" : "Nuovo profilo", isPresented: $createDialog) {
            TextField("Nome", text: $newName)
            Button("Crea") { createLayout() }
            Button("Annulla", role: .cancel) { newName = "" }
        } message: { Text(creationFolder ? "Crea un gruppo di pulsanti da aprire dal display." : "Crea un layout da associare a una o più applicazioni del Mac.") }
        .alert("Nuova cartella in questo pulsante", isPresented: $createLinkedFolder) {
            TextField("Nome cartella", text: $folderName)
            Button("Crea e collega") {
                if let index=folderTile,studio.createFolder(at:index,name:folderName){selected=index}
                folderTile=nil;folderName=""
            }.disabled(folderName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            Button("Annulla",role:.cancel){folderTile=nil;folderName=""}
        } message: { Text("La cartella nasce con il pulsante Indietro. Non perderai le altre modifiche del layout.") }
        .alert("Eliminare la cartella?",isPresented:$confirmFolderDelete,presenting:folderToDelete) { folder in
            Button("Elimina cartella",role:.destructive){
                if studio.deleteFolder(folder.id){go(safePage)}
                folderToDelete=nil
            }
            Button("Annulla",role:.cancel){folderToDelete=nil}
        } message: { folder in
            Text(folderDeletionMessage(folder))
        }
        .alert("Modifiche non salvate", isPresented: $confirmDiscard) {
            Button("Salva e continua") {
                studio.save()
                if !studio.hasDraftChanges { performPendingNavigation() }
                else { pendingLayout = nil; pendingCreation = nil }
            }
            Button("Scarta e continua", role: .destructive) { studio.discardDraft(); performPendingNavigation() }
            Button("Annulla", role: .cancel) { pendingLayout = nil; pendingCreation = nil }
        } message: { Text("Salva i pulsanti del layout corrente prima di aprirne un altro.") }
        .confirmationDialog("Eliminare la pagina e tutti i suoi pulsanti?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Elimina pagina", role: .destructive) { removePage() }
            Button("Annulla", role: .cancel) {}
        }
        .confirmationDialog("Svuotare il pulsante selezionato?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Svuota pulsante", role: .destructive) { studio.draft.tiles[safeSelected] = Profile.blankPage()[0] }
            Button("Annulla", role: .cancel) {}
        }
        .sheet(isPresented: $showNavigationCustomizer) {
            NavigationCustomizerView(navPrefs: navPrefs, currentSection: $section)
        }
        .onChange(of: navPrefs.preferences.hiddenSections) { _ in
            if !navPrefs.preferences.isVisible(section) {
                section = .buttons
            }
        }
    }

    private func header(compact: Bool) -> some View {
        HStack(spacing: 11) {
            Image(nsImage: NSApp.applicationIconImage).resizable().scaledToFit().frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text("Slate Studio").font(.title2.weight(.semibold))
                if !compact { Text(studio.activeName).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 4)
            HStack(spacing: 5) {
                transportIndicator("USB", symbol: studio.connectedTransport == "usb" ? "bolt.fill" : "cable.connector", active: studio.connectedTransport == "usb")
                transportIndicator("Wi-Fi", symbol: "wifi", active: studio.connectedTransport == "wifi")
            }
            Picker("Modalità di connessione", selection: connectionModeBinding) {
                connectionModeOptions
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            .controlSize(.small)
            .disabled(busy)
            .help("Auto: USB prioritario, Wi-Fi di riserva")
            Menu {
                Button("Personalizza…") { showNavigationCustomizer = true }
            } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Personalizza navigazione")
            VStack(alignment: .trailing, spacing: 3) {
                Label(studio.synced ? "Sincronizzato" : "Non sincronizzato", systemImage: studio.synced ? "checkmark.circle.fill" : "circle.dashed")
                    .font(.subheadline.weight(.medium)).foregroundStyle(studio.synced ? Color.green : Color.secondary)
                if !compact { Text(studio.status).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
        }.padding(.horizontal, 18).padding(.vertical, 11)
    }

    private var connectionModeBinding: Binding<Studio.ConnectionMode> {
        Binding(get: { studio.connectionMode }, set: { studio.setConnectionMode($0) })
    }

    private var connectionModeOptions: some View {
        ForEach(Studio.ConnectionMode.allCases) { mode in
            Text(mode.label).tag(mode)
        }
    }

    private func transportIndicator(_ name: String, symbol: String, active: Bool) -> some View {
        let description = active ? "\(name) attivo" : "\(name) inattivo"
        return Image(systemName: symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(active ? Color.green : Color.secondary)
            .frame(width: 26, height: 24)
            .background(Color.primary.opacity(0.06), in: Capsule())
            .help(description)
            .accessibilityLabel(description)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(navPrefs.preferences.groupedSections(), id: \.group) { group in
                        Text(group.group).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, 10).padding(.bottom, 3)
                        ForEach(group.sections) { item in
                            sidebarRow(item)
                        }
                    }
                }.padding(12)
            }
            Divider()
            VStack(alignment: .leading, spacing: 5) {
                Label(studio.activeName, systemImage: "rectangle.on.rectangle").font(.caption.weight(.medium)).lineLimit(1)
                Text("Layout sul dispositivo").font(.caption2).foregroundStyle(.secondary)
                Text("v\(currentVersion)").font(.caption2).foregroundStyle(.secondary)
            }.padding(14)
        }
        .frame(width: 205)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
    }

    private func sidebarRow(_ item: StudioSection) -> some View {
        Button { section = item } label: {
            HStack(spacing: 10) {
                Image(systemName: item.icon).frame(width: 20)
                Text(item.title).fontWeight(section == item ? .semibold : .regular)
                Spacer(minLength: 0)
                if (item == .buttons && studio.hasDraftChanges) || (item.deviceSettings && studio.hasDeviceChanges) {
                    Circle().fill(Color.orange).frame(width: 6, height: 6)
                }
            }.padding(.horizontal, 10).padding(.vertical, 8)
            .contentShape(Rectangle())
            .background(section == item ? Color.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 7))
            .foregroundStyle(section == item ? Color.accentColor : Color.primary)
        }.buttonStyle(.plain)
        .contextMenu {
            Button("Sposta su") { navPrefs.moveSection(item, offset: -1) }
            Button("Sposta giù") { navPrefs.moveSection(item, offset: 1) }
            Divider()
            Button("Nascondi") { navPrefs.toggleVisibility(item) }
                .disabled(item == .buttons)
        }
    }

    private var compactNavigation: some View {
        HStack {
            Picker("Sezione", selection: $section) {
                ForEach(navPrefs.preferences.visibleSections()) { item in Label(item.title, systemImage: item.icon).tag(item) }
            }.labelsHidden().pickerStyle(.menu)
            Spacer()
            if studio.hasDraftChanges || studio.hasDeviceChanges {
                Label("Modifiche non salvate", systemImage: "circle.fill").font(.caption).foregroundStyle(.orange).lineLimit(1)
            }
        }.padding(.horizontal, 16).padding(.vertical, 8)
    }

    private var sectionHeader: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(section.title).font(.system(size: 28, weight: .semibold))
            Text(sectionSubtitle).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var sectionSubtitle: String {
        switch section {
        case .overview: return "Stato del dispositivo e collegamenti rapidi."
        case .buttons: return "Seleziona un pulsante, scegli l'azione e sincronizza il dispositivo."
        case .folders: return "Raggruppa i comandi e aprili con un tocco sullo Slate."
        case .profiles: return "Cambia automaticamente layout in base all'app in primo piano."
        case .display: return "Aspetto, orologio, luminosità e comportamento in standby."
        case .audio: return "Scegli il feedback sonoro per ogni pressione."
        case .battery: return "Indicatore di carica e configurazione dell'alimentazione."
        case .network: return "Collega Slate via USB oppure Wi-Fi sulla tua rete locale."
        case .updates: return "Aggiornamenti di Slate Studio e del firmware del dispositivo."
        }
    }

    @ViewBuilder private func sectionContent(width: CGFloat) -> some View {
        switch section {
        case .overview: overview(width: width)
        case .buttons: buttons(width: width)
        case .folders: layouts(folder: true)
        case .profiles: layouts(folder: false)
        case .display: displaySettings
        case .audio: audioSettings
        case .battery: batterySettings
        case .network: networkSettings
        case .updates: updateSettings
        }
    }

    private func footer(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if compact { footerStatus }
            HStack(spacing: 10) {
                if !compact { footerStatus }
                Spacer(minLength: 0)
                if section == .buttons {
                    if studio.hasDraftChanges {
                        Button("Annulla modifiche") { studio.discardDraft(); go(safePage) }.disabled(busy)
                    }
                    Button("Salva e sincronizza") { studio.save() }
                        .keyboardShortcut("s", modifiers: .command).buttonStyle(.borderedProminent).disabled(busy)
                } else if section.deviceSettings {
                    if studio.hasDeviceChanges { Button("Annulla modifiche") { studio.discardDevice() }.disabled(busy) }
                    Button("Applica impostazioni") { studio.saveDevice() }
                        .keyboardShortcut("s", modifiers: .command).buttonStyle(.borderedProminent).disabled(busy || (!studio.hasDeviceChanges && studio.settingsSynced))
                } else { Button("Editor pulsanti") { section = .buttons } }
            }
        }.padding(.horizontal, 16).padding(.vertical, 10)
        .background(.bar)
    }
    private var footerStatus: some View {
        VStack(alignment: .leading, spacing: 2) {
            if (section == .buttons && studio.hasDraftChanges) || (section.deviceSettings && studio.hasDeviceChanges) {
                Label("Modifiche non salvate", systemImage: "circle.fill").font(.caption.weight(.medium)).foregroundStyle(.orange)
            }
            Text(studio.message.isEmpty ? studio.status : studio.message).font(.caption).foregroundStyle(.secondary).lineLimit(3).textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func go(_ p: Int) { page = min(max(p,0), max(0, studio.draft.pageCount-1)); selected = page*9 }
    private func addPage() {
        guard studio.draft.pageCount < Profile.maxPages else { return }
        studio.draft.tiles += Profile.blankPage(); go(studio.draft.pageCount-1)
    }
    private func removePage() {
        guard studio.draft.pageCount > 1 else { return }
        let old = safePage
        studio.draft.tiles.removeSubrange(old*9 ..< (old+1)*9); go(old)
    }
    private func requestLayout(_ id: String) {
        if id == studio.editingID { section = .buttons; return }
        if studio.hasDraftChanges { pendingLayout = id; pendingCreation = nil; confirmDiscard = true }
        else { studio.editLayout(id); go(0); section = .buttons }
    }
    private func requestFolderDeletion(_ folder:SavedLayout) {
        guard !busy else{return}
        folderToDelete=folder;confirmFolderDelete=true
    }
    private func folderDeletionMessage(_ folder:SavedLayout)->String {
        let locations=studio.folderLocations(folder.id)
        let links=locations.isEmpty ? "" : "\n\nCollegamenti visibili:\n"+locations.joined(separator:"\n")
        let unsaved=studio.editingID==folder.id && studio.hasDraftChanges ? "\nLe modifiche non salvate dentro questa cartella andranno perse." : ""
        return "La cartella “"+folder.name+"” e i suoi pulsanti verranno eliminati. Tutti i pulsanti che la aprono verranno svuotati, anche nei layout salvati. Le altre cartelle rimarranno intatte."+links+unsaved
    }
    private func beginLinkedFolder(at index:Int) {
        guard studio.draft.tiles.indices.contains(index) else{return}
        folderTile=index;folderName="";createLinkedFolder=true
    }
    private func openLinkedFolder(_ id:String) {
        guard studio.profile(id) != nil,id != studio.editingID else{return}
        requestLayout(id)
    }
    private func requestCreation(folder: Bool) {
        if studio.hasDraftChanges { pendingLayout = nil; pendingCreation = folder; confirmDiscard = true }
        else { creationFolder = folder; newName = ""; createDialog = true }
    }
    private func performPendingNavigation() {
        let id = pendingLayout; let folder = pendingCreation
        pendingLayout = nil; pendingCreation = nil
        if let id { requestLayout(id) }
        else if let folder { requestCreation(folder: folder) }
    }
    private func createLayout() {
        let old = studio.editingID
        studio.newLayout(newName, folder: creationFolder)
        newName = ""
        if studio.editingID != old { go(0); section = .buttons }
    }

    private func overview(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 12)], spacing: 12) {
                overviewItem("Connessione", studio.connectionName, studio.connectionSymbol, .network)
                overviewItem("Batteria", studio.battery, "battery.75percent", .battery)
                overviewItem("Layout attivo", studio.activeName, "square.stack", .profiles)
                overviewItem("Versione app", currentVersion, "arrow.down.circle", .updates)
            }
            StudioCard("Configura Slate") {
                Text("Comincia dai pulsanti; crea altre pagine, cartelle o profili quando ti serve più spazio.").foregroundStyle(.secondary)
                Button { section = .buttons } label: { Label("Apri editor dei pulsanti", systemImage: "square.grid.3x3") }.buttonStyle(.borderedProminent)
                Button { section = .display } label: { Label("Personalizza display e standby", systemImage: "sun.max") }
                Button { section = .network } label: { Label("Configura Wi-Fi", systemImage: "wifi") }
            }
        }
    }
    private func overviewItem(_ title: String, _ value: String, _ icon: String, _ destination: StudioSection) -> some View {
        Button { section = destination } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon).foregroundStyle(Color.accentColor).font(.title2)
                Text(value).font(.title3.weight(.semibold)).lineLimit(2)
                Text(title).font(.caption).foregroundStyle(.secondary)
            }.padding(14).frame(maxWidth: .infinity, minHeight: 105, alignment: .leading)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain)
    }

    private func buttons(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            StudioCard("Layout corrente") {
                Picker("Layout", selection: Binding(get: { studio.editingID }, set: { requestLayout($0) })) {
                    Text("Principale").tag("root")
                    ForEach(studio.library.layouts) { l in Text("\(l.isFolder ? "Cartella" : "Profilo") · \(l.name)").tag(l.id) }
                }
                if let layout = studio.library.layouts.first(where: { $0.id == studio.editingID }), !layout.isFolder {
                    associatedApps(layout)
                }
                if studio.library.layouts.first(where:{$0.id==studio.editingID})?.isFolder == true {
                    Button { requestLayout("root") } label: { Label("Torna a Principale",systemImage:"arrow.uturn.backward") }
                    Text("Stai modificando il contenuto della cartella. Salva le modifiche prima di tornare al layout principale.").font(.caption).foregroundStyle(.secondary)
                }
                Text("Attivo sul dispositivo: \(studio.activeName)").font(.caption).foregroundStyle(.secondary)
            }
            if width >= 760 {
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 16) { previewCard(width: min(520, (width - 16) * 0.54 - 32)); actionLibrary }
                        .frame(width: min(560, (width - 16) * 0.54))
                    inspector.frame(maxWidth: .infinity, alignment: .topLeading)
                }
            } else {
                previewCard(width: min(520, width - 32))
                inspector
                actionLibrary
            }
        }.disabled(busy)
    }

    private func previewCard(width: CGFloat) -> some View {
        StudioCard("Anteprima del dispositivo") {
            HStack(spacing: 8) {
                Button { go(safePage-1) } label: { Image(systemName: "chevron.left") }.disabled(safePage == 0).help("Pagina precedente")
                Text("Pagina \(safePage+1) di \(studio.draft.pageCount)").font(.subheadline.weight(.medium)).monospacedDigit()
                Button { go(safePage+1) } label: { Image(systemName: "chevron.right") }.disabled(safePage+1 >= studio.draft.pageCount).help("Pagina successiva")
                Spacer(minLength: 4)
                Button { addPage() } label: { Image(systemName: "plus") }.disabled(studio.draft.pageCount >= Profile.maxPages).help("Aggiungi pagina")
                Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }.disabled(studio.draft.pageCount <= 1).help("Elimina pagina")
            }
            let w = max(240, width)
            devicePreview(width: w).frame(maxWidth: .infinity)
            HStack(spacing: 5) {
                ForEach(0..<studio.draft.pageCount, id: \.self) { p in
                    Button { go(p) } label: {
                        Text("\(p+1)").font(.caption.monospacedDigit().weight(.medium)).frame(width: 26, height: 25)
                            .background(p == safePage ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 5))
                    }.buttonStyle(.plain).help("Pagina \(p+1)")
                }
                Spacer()
                Text("\(studio.draft.tiles.count) / 54").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            if studio.connectedTransport != nil && !studio.deviceSupportsTileSpans &&
                studio.draft.tiles.contains(where: { $0.spanColumns > 1 || $0.spanRows > 1 }) {
                Label("Aggiorna il firmware per mostrare i tasti grandi sul dispositivo.", systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("Seleziona un pulsante e trascina il suo angolo in basso a destra sulle celle libere. Trascina il centro per spostarlo.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func devicePreview(width w: CGFloat) -> some View {
        let h = w * 0.75
        let pad = w * 0.028
        let gap = w * 0.018
        let headerHeight = h * 0.105
        let bottomHeight = h * 0.065
        let tileHeight = (h - 2*pad - headerHeight - bottomHeight - 4*gap) / 3
        let settings = studio.deviceDraft
        let unit = w / 320
        return Group {
            if settings.showsQuickBar {
                ZStack(alignment: .topLeading) {
                    quickBarPreview(width: 52 * unit, height: 213 * unit)
                        .offset(x: 3 * unit, y: 3 * unit)
                    tileGrid(width: 250 * unit, cellHeight: 65 * unit, gap: 5 * unit)
                        .offset(x: 61 * unit, y: 7 * unit)
                    previewNavigation(width: 250 * unit, height: 22 * unit)
                        .padding(.horizontal, 12 * unit)
                        .frame(width: 250 * unit)
                        .offset(x: 61 * unit, y: 218 * unit)
                }
                .frame(width: w, height: h, alignment: .topLeading)
            } else {
                VStack(spacing: gap) {
                    ZStack {
                        HStack(spacing: 5) {
                            if settings.showTime { previewTime }
                            Spacer(minLength: 0)
                            if showsPreviewBattery {
                                Image(systemName: previewBatterySymbol)
                                if let percent = previewBatteryPercent { Text("\(percent)%").monospacedDigit() }
                            }
                        }
                        previewConnection
                    }
                    .font(.system(size: max(10, w*0.036), weight: .medium))
                    .foregroundStyle(Color(rgb: settings.accent))
                    .frame(height: headerHeight)
                    tileGrid(width: w - 2*pad, cellHeight: tileHeight, gap: gap)
                    previewNavigation(width: w - 2*pad, height: bottomHeight)
                }
                .padding(pad).frame(width: w, height: h)
            }
        }
        .background {
            ZStack {
                Color(rgb: settings.background)
                if let data=settings.homePhoto,let image=NSImage(data:data){Image(nsImage:image).resizable().scaledToFill()}
            }.clipShape(RoundedRectangle(cornerRadius:12))
        }
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.gray.opacity(0.4)))
        .accessibilityLabel("Anteprima pagina \(safePage+1)")
    }

    private var previewTime: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            Text(context.date.formatted(.dateTime.hour().minute())).monospacedDigit()
        }
    }

    private var previewConnection: some View {
        Image(systemName: studio.connectionSymbol)
            .foregroundStyle(studio.connectedTransport != nil ? Color(rgb: 0x51D399) : Color(rgb: 0xA6ADBB))
            .accessibilityLabel(studio.connectionName)
    }

    private var showsPreviewBattery: Bool {
        studio.deviceDraft.showBattery && studio.batteryDraft != "absent" &&
            (previewBatteryPercent != nil || studio.batteryDraft == "installed")
    }

    private var previewBatteryPercent: Int? {
        guard let value = studio.battery.split(separator: "%").first, studio.battery.contains("%") else { return nil }
        return Int(value.trimmingCharacters(in: CharacterSet(charactersIn: "~ ")))
    }

    private var previewBatterySymbol: String {
        guard let percent = previewBatteryPercent else { return "battery.0percent" }
        switch percent {
        case 0...12: return "battery.0percent"
        case 13...37: return "battery.25percent"
        case 38...62: return "battery.50percent"
        case 63...87: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    private func previewNavigation(width: CGFloat, height: CGFloat) -> some View {
        let settings = studio.deviceDraft
        return ZStack {
            HStack {
                Image(systemName: "chevron.left").opacity(safePage > 0 ? 1 : 0.3)
                Spacer()
                Image(systemName: "chevron.right").opacity(safePage + 1 < studio.draft.pageCount ? 1 : 0.3)
            }
            .font(.system(size: max(9, width*0.026), weight: .semibold))
            HStack(spacing: 5) {
                if settings.dots {
                    ForEach(0..<studio.draft.pageCount, id: \.self) { p in
                        Capsule().opacity(p == safePage ? 1 : 0.32).frame(width: p == safePage ? 13 : 5, height: 5)
                    }
                } else {
                    Text("\(safePage+1) / \(studio.draft.pageCount)").font(.caption2)
                }
            }
        }
        .foregroundStyle(Color(rgb: settings.accent))
        .frame(height: height)
    }

    private func quickBarPreview(width: CGFloat, height: CGFloat) -> some View {
        let isLegacy = studio.connectedTransport != nil && !studio.deviceSupportsQuickBarActions
        let actions = isLegacy ? DeviceSettings.defaultQuickBarActions : studio.deviceDraft.normalizedQuickBarActions
        let buttons: [(symbol: String?, name: String, color: UInt32)] = actions.enumerated().map { index, action in
            switch action {
            case "play": return ("play.circle.fill", "Play / Pausa", 0xB72766)
            case "next": return ("forward.fill", "Successivo", 0x6246A6)
            case "previous": return ("backward.fill", "Precedente", 0x6246A6)
            case "volume_down": return ("speaker.minus.fill", "Volume -", 0x286D65)
            case "volume_up": return ("speaker.plus.fill", "Volume +", 0x286D65)
            case "mute": return ("speaker.slash.fill", "Disattiva audio del Mac", 0xB84C36)
            case "standby": return ("power", "Standby", 0x245CB8)
            case "home": return ("square.grid.2x2.fill", "Home", 0x3D4770)
            case "none": return (nil, "Vuoto", 0x1A1F2E)
            default: return (nil, "Vuoto", 0x1A1F2E)
            }
        }
        let unit = width / 52
        let size = 34 * unit
        return ZStack(alignment: .topLeading) {
            if studio.deviceDraft.showTime {
                previewTime
                    .font(.system(size: 12 * unit, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.65)
                    .frame(width: width - 8 * unit, height: 16 * unit)
                    .offset(x: 4 * unit, y: 4 * unit)
            }
            HStack(spacing: 4 * unit) {
                previewConnection
                if showsPreviewBattery {
                    VStack(spacing: 1 * unit) {
                        Image(systemName: previewBatterySymbol)
                            .foregroundStyle(Color(rgb: (previewBatteryPercent ?? 100) <= 20 ? 0xF06A6A : 0x8FF3DF))
                        Text(previewBatteryPercent.map { "\($0)%" } ?? "?")
                            .font(.system(size: 7 * unit, weight: .semibold).monospacedDigit())
                    }
                }
            }
            .font(.system(size: 11 * unit, weight: .semibold))
            .frame(width: width, height: 22 * unit)
            .offset(y: 21 * unit)
            ForEach(buttons.indices, id: \.self) { i in
                let button = buttons[i]
                Group {
                    if let symbol = button.symbol {
                        Image(systemName: symbol)
                            .font(.system(size: size * 0.42, weight: .semibold))
                    } else {
                        Color.clear
                    }
                }
                .frame(width: size, height: size)
                .background(iconWell(Color(rgb: button.color), size: size))
                .accessibilityLabel(button.name)
                .offset(x: 9 * unit, y: CGFloat(51 + i*40) * unit)
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .foregroundStyle(.white)
        .background(Color(rgb: 0x151D2D), in: RoundedRectangle(cornerRadius: width * 0.24))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Anteprima barra rapida")
    }

    private func iconWell(_ base: Color, size: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: size * 0.24).fill(base)
    }

    private func tileGrid(width: CGFloat, cellHeight: CGFloat, gap: CGFloat) -> some View {
        let cellWidth = (width - 2*gap) / 3
        let first = safePage * 9
        return ZStack(alignment: .topLeading) {
            ForEach(0..<9, id: \.self) { slot in
                let index = first + slot
                if studio.draft.tileAnchor(at: index) == index {
                    let tile = studio.draft.tiles[index]
                    tileButton(index, height: CGFloat(tile.spanRows) * (cellHeight + gap) - gap, width: width)
                        .frame(width: CGFloat(tile.spanColumns) * (cellWidth + gap) - gap)
                        .overlay(alignment: .bottomTrailing) {
                            if index == safeSelected && tile.kind != "none" {
                                resizeHandle(index, columnStep: cellWidth + gap, rowStep: cellHeight + gap)
                            }
                        }
                        .offset(x: CGFloat(slot % 3) * (cellWidth + gap), y: CGFloat(slot / 3) * (cellHeight + gap))
                }
            }
        }.frame(width: width, height: 3*cellHeight + 2*gap, alignment: .topLeading)
    }

    private func resizeHandle(_ index: Int, columnStep: CGFloat, rowStep: CGFloat) -> some View {
        Image(systemName: "arrow.down.right.and.arrow.up.left")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 5))
            .padding(3)
            .help("Trascina per ridimensionare")
            .accessibilityHidden(true)
            .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .global)
                .onChanged { drag in
                    let original = resizeStart ?? studio.draft.tiles[index]
                    resizeStart = original
                    let slot = index % 9
                    let columns = min(3 - slot % 3, max(1, original.spanColumns + Int((drag.translation.width / columnStep).rounded())))
                    let rows = min(3 - slot / 3, max(1, original.spanRows + Int((drag.translation.height / rowStep).rounded())))
                    if let resized = studio.draft.resizingTile(at: index, columns: columns, rows: rows),
                       resized != studio.draft {
                        studio.draft = resized
                    }
                }
                .onEnded { _ in resizeStart = nil })
    }

    private func tileButton(_ i: Int, height: CGFloat, width: CGFloat) -> some View {
        let t = studio.draft.tiles[i]
        let brightness = 299 * Int((t.color >> 16) & 255) + 587 * Int((t.color >> 8) & 255) + 114 * Int(t.color & 255)
        let ink = brightness >= 145000 ? Color(rgb: 0x101419) : Color.white
        let unit = width / (studio.deviceDraft.showsQuickBar ? 250 : 304)
        let showsLabel = studio.deviceDraft.showLabels && !t.label.isEmpty
        let image = t.icon.flatMap(NSImage.init(data:))
        let standalone = t.kind == "app" && image != nil
        let size = min(height * 0.72, unit * (t.spanRows > 1 ? 54 : 42))
        return Button { selected = i } label: {
            VStack(spacing: unit * 2) {
                if t.kind != "none" {
                    Group {
                        if let image {
                            Image(nsImage: image).renderingMode(.original).resizable().scaledToFit()
                                .saturation(studio.deviceDraft.showsGrayscaleIcons ? 0 : 1)
                                .frame(width: size * (standalone ? 1 : 0.94), height: size * (standalone ? 1 : 0.94))
                        } else {
                            Image(systemName: t.kind == "media" ? Actions.mediaSymbol(t.target) : symbol(t.kind))
                                .font(.system(size: size * 0.5, weight: .semibold))
                        }
                    }
                    .foregroundStyle(ink)
                    .frame(width: size, height: size)
                    .background {
                        if !standalone { iconWell(Color(rgb: t.color), size: size) }
                    }
                    if showsLabel {
                        Text(Icons.label(t.label))
                            .font(.system(size: max(8, unit * 9), weight: .semibold))
                            .lineLimit(1)
                            .foregroundStyle(.white)
                            .shadow(color: .black, radius: 1, y: 1)
                    }
                }
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity).frame(height: height)
            .background {
                if t.kind == "none" {
                    RoundedRectangle(cornerRadius: 9).fill(.white.opacity(0.06))
                }
            }
            .overlay(alignment: .topTrailing) {
                if i == safeSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .symbolRenderingMode(.palette).foregroundStyle(Color.white, Color.black)
                        .font(.caption).padding(5)
                }
            }
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
        .accessibilityLabel(t.kind == "none" ? "Pulsante vuoto \(i%9+1)" : t.label)
        .accessibilityAddTraits(i == safeSelected ? .isSelected : [])
        .contextMenu {
            if t.kind=="folder" && studio.profile(t.target) != nil {
                Button("Apri contenuto cartella"){openLinkedFolder(t.target)}
            }
            Button("Nuova cartella qui…"){selected=i;beginLinkedFolder(at:i)}
            if !availableFolders.isEmpty {
                Menu("Collega cartella esistente"){
                    ForEach(availableFolders){folder in
                        Button(folder.name){selected=i;studio.assignFolder(folder.id,at:i)}
                    }
                }
            }
        }
        .draggable("slate:\(studio.editingID):\(i)")
        .dropDestination(for: String.self) { items, _ in
            guard let item = items.first else { return false }
            if item.hasPrefix("slate-folder:") {
                let id=String(item.dropFirst("slate-folder:".count))
                guard studio.assignFolder(id,at:i) else{return false}
                selected=i;return true
            }
            if item.hasPrefix("slate-action:") {
                let kind = String(item.dropFirst("slate-action:".count))
                guard actionChoices.contains(where: { $0.id == kind }) else { return false }
                selected = i; setAction(kind, at: i); return true
            }
            let parts = item.split(separator: ":")
            guard parts.count == 3, parts[0] == "slate", parts[1] == studio.editingID, let from = Int(parts[2]), studio.draft.tiles.indices.contains(from) else { return false }
            guard studio.moveTile(from,i) else { return false }
            selected = i; return true
        }
    }

    private var inspector: some View {
        StudioCard("Pulsante \(safeSelected%9+1) · Pagina \(safePage+1)") {
            VStack(alignment: .leading, spacing: 5) {
                Text("Nome visualizzato").font(.subheadline.weight(.medium))
                TextField("Nome del pulsante", text: tile.label)
                Text("Sul display: \(Icons.label(tile.wrappedValue.label)) · max 15 caratteri").font(.caption).foregroundStyle(.secondary)
            }
            if tile.wrappedValue.kind != "none" {
                Menu("Dimensione: \(tile.wrappedValue.spanColumns) × \(tile.wrappedValue.spanRows)") {
                    ForEach(1...3, id: \.self) { rows in
                        ForEach(1...3, id: \.self) { columns in
                            if let resized = studio.draft.resizingTile(at: safeSelected, columns: columns, rows: rows) {
                                Button("\(columns) × \(rows)") { studio.draft = resized }
                            }
                        }
                    }
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 9) {
                Text("Azione").font(.subheadline.weight(.medium))
                Picker("Tipo di azione", selection: Binding(get: { tile.wrappedValue.kind }, set: { setAction($0, at: safeSelected) })) {
                    ForEach(actionChoices) { choice in Text(choice.name).tag(choice.id) }
                }.labelsHidden()
                actionDetails
                if tile.wrappedValue.kind != "folder" {
                    Divider()
                    Button { beginLinkedFolder(at:safeSelected) } label: { Label("Nuova cartella qui…",systemImage:"folder.badge.plus") }
                    if !availableFolders.isEmpty {
                        Menu {
                            ForEach(availableFolders){folder in
                                Button(folder.name){studio.assignFolder(folder.id,at:safeSelected)}
                            }
                        } label: { Label("Collega cartella esistente",systemImage:"folder") }
                    }
                }
                if tile.wrappedValue.kind != "none" && (!Actions.validate(tile.wrappedValue) || (tile.wrappedValue.kind=="folder" && studio.profile(tile.wrappedValue.target)==nil)) {
                    Label("Completa la configurazione dell'azione.", systemImage: "info.circle").font(.caption).foregroundStyle(.orange)
                }
            }
            Divider()
            Text("Aspetto").font(.subheadline.weight(.medium))
            ColorPicker("Colore pulsante", selection: Binding(get: { Color(rgb: tile.wrappedValue.color) }, set: { tile.wrappedValue.color = $0.rgb }), supportsOpacity: false)
            HStack(spacing: 8) {
                ForEach([UInt32(0x275CB3),0x286D65,0xA13F62,0x6246A6,0xB46B22,0x373D49], id: \.self) { c in
                    Button { tile.wrappedValue.color = c } label: {
                        Circle().fill(Color(rgb: c)).frame(width: 22, height: 22).overlay(Circle().strokeBorder(tile.wrappedValue.color == c ? Color.primary : Color.clear, lineWidth: 2))
                    }.buttonStyle(.plain).help("Imposta colore")
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack { iconImport; iconFromApp; iconRemove }
                VStack(alignment: .leading, spacing: 8) { iconImport; iconFromApp; iconRemove }
            }
            Text("Slate Studio adatta le immagini al display di Slate.").font(.caption).foregroundStyle(.secondary)
            Divider()
            ViewThatFits(in: .horizontal) {
                HStack { testButton; Spacer(minLength: 0); clearButton }
                VStack(alignment: .leading) { testButton; clearButton }
            }
        }
    }
    private var iconImport: some View { Button { studio.chooseIcon(safeSelected) } label: { Label("Importa icona…", systemImage: "photo") } }
    private var iconFromApp: some View { Button("Icona del Mac") { studio.appIcon(safeSelected) }.disabled(!["app","file"].contains(tile.wrappedValue.kind)) }
    private var iconRemove: some View { Button("Rimuovi icona") { tile.wrappedValue.icon = nil }.disabled(tile.wrappedValue.icon == nil) }
    private var testButton: some View {
        Button { studio.test(safeSelected) } label: { Label("Prova sul Mac", systemImage: "play.circle") }
            .disabled(!Actions.validate(tile.wrappedValue) || ["folder","back","widget","none"].contains(tile.wrappedValue.kind))
    }
    private var clearButton: some View { Button(role: .destructive) { confirmClear = true } label: { Label("Svuota", systemImage: "trash") }.disabled(tile.wrappedValue.kind == "none") }

    @ViewBuilder private var actionDetails: some View {
        switch tile.wrappedValue.kind {
        case "app":
            Button { studio.chooseApp(safeSelected) } label: { Label("Scegli applicazione…", systemImage: "app.badge") }
            targetDescription
        case "file":
            Button { studio.chooseFile(safeSelected) } label: { Label("Scegli file o cartella…", systemImage: "folder") }
            targetDescription
        case "url": TextField("https://…", text: tile.target)
        case "media":
            Picker("Comando", selection: Binding(get: { tile.wrappedValue.target }, set: { target in
                var t=tile.wrappedValue
                if t.label.isEmpty || ["Play / pause", "Play / pausa", "Next", "Previous", "Successiva", "Precedente", "Volume -", "Volume +", "Mute"].contains(t.label) {
                    t.label=Actions.mediaLabel(target)
                }
                t.target=target;tile.wrappedValue=t
            })) { ForEach(mediaChoices) { Label($0.name, systemImage: Actions.mediaSymbol($0.id)).tag($0.id) } }
        case "mac_shortcut":
            VStack(alignment:.leading,spacing:9) {
                Text("Esegui un’automazione creata nell’app Comandi Rapidi di macOS.").font(.caption).foregroundStyle(.secondary)
                Menu {
                    if macShortcuts.isEmpty {Text("Nessun comando disponibile")}
                    ForEach(macShortcuts,id:\.self){name in Button(name){assignMacShortcut(name)}}
                } label:{Label(tile.wrappedValue.target.isEmpty ? "Scegli comando rapido…" : tile.wrappedValue.target,systemImage:"bolt.square")}
                    .disabled(loadingMacShortcuts || macShortcuts.isEmpty)
                Button {reloadMacShortcuts()} label:{Label("Aggiorna elenco",systemImage:"arrow.clockwise")}.disabled(loadingMacShortcuts)
                if loadingMacShortcuts {ProgressView().controlSize(.small)}
                if !macShortcutsMessage.isEmpty {Text(macShortcutsMessage).font(.caption).foregroundStyle(.secondary)}
                TextField("Nome esatto del comando rapido",text:tile.target)
                Text("Puoi provarlo sul Mac prima di salvare. I comandi che chiedono input possono mostrare una finestra.").font(.caption).foregroundStyle(.secondary)
            }.onAppear {if macShortcuts.isEmpty {reloadMacShortcuts()}}
        case "shortcut":
            TextField("cmd+shift+4", text: tile.target)
            Menu("Scorciatoie predefinite") { ForEach(shortcutChoices) { c in Button(c.name) { tile.wrappedValue.target = c.id } } }
            Text("Usa cmd, shift, ctrl, alt e un tasto. Richiede Accessibilità.").font(.caption).foregroundStyle(.secondary)
        case "folder":
            VStack(alignment:.leading,spacing:9) {
                let linked=studio.library.layouts.first(where:{$0.id==tile.wrappedValue.target})
                Picker("Cartella collegata",selection:Binding(get:{tile.wrappedValue.target},set:{ id in
                    if id.isEmpty {tile.wrappedValue.target=""}
                    else {studio.assignFolder(id,at:safeSelected)}
                })) {
                    Text("Scegli una cartella…").tag("")
                    ForEach(availableFolders){folder in Text(folder.name).tag(folder.id)}
                    if let linked,!linked.isFolder {Text(linked.name+" (profilo precedente)").tag(linked.id)}
                    else if linked==nil && !tile.wrappedValue.target.isEmpty {Text("Cartella non disponibile").tag(tile.wrappedValue.target)}
                }
                if let linked,linked.id != studio.editingID {
                    Label("Apre "+linked.name,systemImage:"folder.fill").font(.subheadline)
                    Button {openLinkedFolder(linked.id)} label:{Label("Apri contenuto",systemImage:"arrow.right.circle")}
                        .buttonStyle(.borderedProminent)
                    Text("Salva il collegamento prima di aprire il contenuto.").font(.caption).foregroundStyle(.secondary)
                    Button(role:.destructive){confirmClear=true} label:{Label("Scollega da questo pulsante",systemImage:"link.badge.minus")}
                    if linked.isFolder {
                        Button(role:.destructive){requestFolderDeletion(linked)} label:{Label("Elimina cartella…",systemImage:"trash")}
                    }
                }
                Button {beginLinkedFolder(at:safeSelected)} label:{Label("Nuova cartella qui…",systemImage:"folder.badge.plus")}
            }
        case "widget": Picker("Metrica", selection: tile.target) { Text("CPU").tag("cpu"); Text("RAM").tag("ram"); Text("Stato termico").tag("thermal") }
        case "back": Text("Torna al layout precedente.").font(.caption).foregroundStyle(.secondary)
        default: Text("Scegli un'azione dalla libreria oppure lascia il pulsante vuoto.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private var targetDescription: some View {
        Text(tile.wrappedValue.target.isEmpty ? "Nessun elemento selezionato" : tile.wrappedValue.target)
            .font(.caption).foregroundStyle(.secondary).lineLimit(3).textSelection(.enabled)
    }
    private func reloadMacShortcuts(){
        guard !loadingMacShortcuts else{return}
        loadingMacShortcuts=true;macShortcutsMessage=""
        Actions.listMacShortcuts{names,error in
            macShortcuts=names;loadingMacShortcuts=false
            macShortcutsMessage=error ?? (names.isEmpty ? "Nessun comando rapido trovato." : "")
        }
    }
    private func assignMacShortcut(_ name:String){
        guard studio.draft.tiles.indices.contains(safeSelected),Actions.validShortcutName(name) else{return}
        var t=studio.draft.tiles[safeSelected]
        t.kind="mac_shortcut";t.target=name;t.label=name
        if t.icon==nil {t.icon=Icons.png(NSWorkspace.shared.icon(forFile:"/System/Applications/Shortcuts.app"))}
        studio.draft.tiles[safeSelected]=t
    }
    private func setAction(_ kind: String, at index: Int) {
        guard studio.draft.tiles.indices.contains(index), studio.draft.tiles[index].kind != kind else { return }
        if kind == "none" { studio.draft.tiles[index] = Profile.blankPage()[0]; return }
        var t = studio.draft.tiles[index]
        let wasEmpty = t.kind == "none"
        t.kind = kind; t.icon = nil; t.importedIcon = nil
        switch kind {
        case "media": t.target = "music_play"
        case "shortcut": t.target = "cmd+space"
        case "mac_shortcut": t.target = "";t.icon=Icons.png(NSWorkspace.shared.icon(forFile:"/System/Applications/Shortcuts.app"))
        case "widget": t.target = "cpu"
        case "folder": t.target = ""
        default: t.target = ""
        }
        if wasEmpty || t.label.isEmpty {
            t.label = ["app":"App", "url":"Sito web", "file":"File", "media":"Play / pausa", "shortcut":"Spotlight", "mac_shortcut":"Comando rapido", "folder":"Cartella", "back":"Indietro", "widget":"CPU"][kind] ?? ""
        }
        if wasEmpty { t.color = 0x275CB3 }
        studio.draft.tiles[index] = t
    }
    private var actionLibrary: some View {
        StudioCard("Libreria azioni") {
            Text("Trascina un'azione sulla griglia o selezionala per il pulsante corrente.").font(.caption).foregroundStyle(.secondary)
            TextField("Cerca azioni", text: $actionSearch)
            if actionSearch.isEmpty || "cartelle".localizedCaseInsensitiveContains(actionSearch) || availableFolders.contains(where:{$0.name.localizedCaseInsensitiveContains(actionSearch)}) {
                VStack(alignment:.leading,spacing:7) {
                    Text("CARTELLE").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text("Trascina una cartella su un pulsante, oppure cliccala per collegarla a quello selezionato.").font(.caption).foregroundStyle(.secondary)
                    Button {beginLinkedFolder(at:safeSelected)} label:{Label("Nuova cartella qui…",systemImage:"folder.badge.plus")}
                    ForEach(availableFolders.filter{actionSearch.isEmpty || "cartelle".localizedCaseInsensitiveContains(actionSearch) || $0.name.localizedCaseInsensitiveContains(actionSearch)}){folder in
                        Button {studio.assignFolder(folder.id,at:safeSelected)} label:{
                            HStack {
                                Image(systemName:"folder.fill").foregroundStyle(Color.orange)
                                Text(folder.name).lineLimit(1)
                                Spacer();Image(systemName:"plus.circle").foregroundStyle(.secondary)
                            }.padding(8).frame(maxWidth:.infinity,alignment:.leading)
                                .background(Color.primary.opacity(0.06),in:RoundedRectangle(cornerRadius:7))
                        }.buttonStyle(.plain).draggable("slate-folder:"+folder.id)
                    }
                }
                Divider()
            }
            ForEach(actionChoices.filter { $0.id != "none" && (actionSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(actionSearch)) }) { c in
                Button { setAction(c.id, at: safeSelected) } label: {
                    HStack(spacing: 9) {
                        Image(systemName: symbol(c.id)).frame(width: 22).foregroundStyle(Color.accentColor)
                        Text(c.name).font(.subheadline)
                        Spacer(); Image(systemName: "plus.circle").foregroundStyle(.secondary)
                    }.padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).draggable("slate-action:\(c.id)")
            }
        }
    }
    private func symbol(_ kind: String) -> String {
        switch kind {
        case "app": return "app"
        case "file": return "doc"
        case "url": return "globe"
        case "shortcut": return "command"
        case "mac_shortcut": return "bolt.square"
        case "media": return "playpause.fill"
        case "folder": return "folder.fill"
        case "back": return "arrow.uturn.backward"
        case "widget": return "chart.bar.xaxis"
        default: return "plus"
        }
    }

    private func associatedApps(_ layout: SavedLayout) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if layout.associatedApps.isEmpty {
                Text("Nessuna applicazione associata").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(layout.associatedApps, id: \.self) { bundle in
                let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)
                HStack(spacing: 8) {
                    if let url {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                            .resizable().scaledToFit().frame(width: 24, height: 24)
                    } else {
                        Image(systemName: "app").frame(width: 24, height: 24)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(url?.deletingPathExtension().lastPathComponent ?? bundle).font(.subheadline.weight(.medium)).lineLimit(1)
                        if url != nil { Text(bundle).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    Spacer(minLength: 4)
                    Button { studio.removeRuleApp(bundle, layoutID: layout.id) } label: {
                        Image(systemName: "minus.circle").foregroundStyle(.secondary)
                    }.buttonStyle(.plain).help("Rimuovi associazione").accessibilityLabel("Rimuovi \(bundle)")
                }
                .padding(7)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
            }
            Button { studio.chooseRuleApp(layout.id) } label: {
                Label("Aggiungi applicazioni…", systemImage: "plus")
            }
        }
    }

    private func layouts(folder: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            StudioCard(folder ? "Organizza i pulsanti" : "Cambio automatico") {
                if folder {
                    Text("Per mettere una cartella sullo Slate, seleziona un pulsante nell’editor e usa Nuova cartella qui oppure trascina una cartella dalla libreria sulla griglia.").foregroundStyle(.secondary)
                    Button {requestLayout("root")} label:{Label("Vai ai pulsanti principali",systemImage:"square.grid.3x3")}
                } else {
                    Toggle("Attiva profili automatici", isOn: Binding(get: { studio.library.autoProfiles }, set: { studio.setAutoProfiles($0) }))
                    Text("Associa una o più app allo stesso profilo. Le app senza profilo usano il layout Principale. Disattiva questa opzione per scegliere i layout manualmente.").font(.caption).foregroundStyle(.secondary)
                }
                Button { requestCreation(folder: folder) } label: { Label(folder ? "Nuova cartella" : "Nuovo profilo", systemImage: "plus") }.buttonStyle(.borderedProminent)
            }
            let entries = studio.library.layouts.filter { $0.isFolder == folder }
            if !folder {
                StudioCard("Principale") {
                    Text("Layout predefinito · \(studio.profile("root")?.pageCount ?? 1) pagine").font(.caption).foregroundStyle(.secondary)
                    Button("Modifica pulsanti") { requestLayout("root") }
                }
            }
            if entries.isEmpty {
                StudioCard(folder ? "Nessuna cartella" : "Nessun profilo aggiuntivo") {
                    Text(folder ? "Crea una cartella per organizzare i comandi." : "Crea un profilo per le app che usi più spesso.").foregroundStyle(.secondary)
                }
            }
            ForEach(entries) { layout in
                StudioCard(layout.name) {
                    Label("\(layout.profile.pageCount) pagine · \(layout.profile.tiles.count) slot", systemImage: folder ? "folder" : "square.stack").font(.caption).foregroundStyle(.secondary)
                    if folder {
                        let locations=studio.folderLocations(layout.id)
                        if locations.isEmpty {
                            Label("Non collegata a nessun pulsante",systemImage:"link.badge.plus").font(.caption).foregroundStyle(.orange)
                        }else{
                            ForEach(locations,id:\.self){location in Label(location,systemImage:"link").font(.caption).foregroundStyle(.secondary)}
                        }
                        Button {requestLayout("root")} label:{Label("Collega dalla griglia dei pulsanti",systemImage:"square.grid.3x3")}
                        Button(role:.destructive){requestFolderDeletion(layout)} label:{Label("Elimina cartella…",systemImage:"trash")}
                    }
                    if !folder {
                        associatedApps(layout)
                    }
                    Button { requestLayout(layout.id) } label: { Label("Modifica pulsanti", systemImage: "square.grid.3x3") }
                }
            }
        }.disabled(busy)
    }

    private func slider(_ label: String, _ value: Binding<Int>, _ range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text(label); Spacer(); Text("\(value.wrappedValue)%").monospacedDigit().foregroundStyle(.secondary) }
            Slider(value: Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) }), in: range, step: 1)
        }
    }
    private var displaySettings: some View {
        VStack(alignment: .leading, spacing: 16) {
            StudioCard("Standby") {
                Picker("Modalità standby", selection: device.standby) {
                    Text("Orologio a schermo intero").tag("clock"); Text("Spegni display").tag("off"); Text("Attenua display").tag("dim"); Text("Sempre acceso").tag("never")
                }
                standbyDelay
                slider("Luminosità", device.brightness, 10...100)
                slider("Luminosità standby", device.idleBrightness, 5...100).disabled(["never","off"].contains(studio.deviceDraft.standby))
                Toggle("Mostra data nell'orologio standby", isOn: device.showDate)
                Label(studio.settingsSynced ? "Impostazioni confermate da Slate" : "Impostazioni in attesa di conferma", systemImage: studio.settingsSynced ? "checkmark.circle" : "clock")
                    .font(.caption).foregroundStyle(studio.settingsSynced ? Color.green : Color.secondary)
                Text(studio.displayStatus).font(.caption.monospacedDigit()).foregroundStyle(.secondary).textSelection(.enabled)
                ViewThatFits(in: .horizontal) {
                    HStack { standbyTest; wakeTest }
                    VStack(alignment: .leading) { standbyTest; wakeTest }
                }
                Text("Il primo tocco riattiva lo schermo senza eseguire un'azione.").font(.caption).foregroundStyle(.secondary)
            }
            StudioCard("Interfaccia") {
                Toggle("Mostra barra rapida a sinistra", isOn: Binding(
                    get: { studio.deviceDraft.showsQuickBar },
                    set: { studio.deviceDraft.quickBar = $0 ? true : nil }
                ))
                if studio.deviceDraft.showsQuickBar {
                    Picker("Play / Pausa controlla", selection: Binding(
                        get: { studio.deviceDraft.selectedQuickBarPlayer },
                        set: { studio.deviceDraft.quickBarPlayer = $0 == "music" ? nil : $0 }
                    )) {
                        Text("Apple Music").tag("music")
                        Text("Spotify").tag("spotify")
                    }
                    if studio.connectedTransport != nil && !studio.deviceSupportsQuickBarActions {
                        Label("Aggiorna il firmware per usare le azioni personalizzate sulla barra rapida.", systemImage: "info.circle")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    let actionsBinding = Binding(
                        get: { studio.deviceDraft.normalizedQuickBarActions },
                        set: { studio.deviceDraft.quickBarActions = $0 }
                    )
                    let isDisabled = studio.connectedTransport != nil && !studio.deviceSupportsQuickBarActions
                    ForEach(0..<4, id: \.self) { index in
                        Picker("Slot \(index + 1)", selection: Binding(
                            get: {
                                let actions = actionsBinding.wrappedValue
                                return index < actions.count ? actions[index] : "none"
                            },
                            set: { newValue in
                                var actions = actionsBinding.wrappedValue
                                while actions.count <= index { actions.append("none") }
                                actions[index] = newValue
                                actionsBinding.wrappedValue = actions
                            }
                        )) {
                            Text("Nessuno").tag("none")
                            Text("Play / Pausa").tag("play")
                            Text("Successivo").tag("next")
                            Text("Precedente").tag("previous")
                            Text("Volume -").tag("volume_down")
                            Text("Volume +").tag("volume_up")
                            Text("Silenzioso").tag("mute")
                            Text("Standby").tag("standby")
                            Text("Home").tag("home")
                        }
                        .disabled(isDisabled)
                    }
                    Button("Ripristina azioni predefinite") {
                        studio.deviceDraft.quickBarActions = nil
                    }
                    .disabled(isDisabled)
                }
                Toggle("Orario nella barra superiore", isOn: device.showTime)
                Toggle("Formato 24 ore", isOn: device.hour24)
                Label("Indicatore connessione sempre visibile", systemImage: "wifi").font(.caption).foregroundStyle(.secondary)
                Toggle("Nomi dei pulsanti", isOn: device.showLabels)
                Picker("Icone", selection: Binding(
                    get: { studio.deviceDraft.showsGrayscaleIcons },
                    set: { studio.deviceDraft.grayscaleIcons = $0 ? true : nil }
                )) {
                    Text("A colori").tag(false)
                    Text("Scala di grigi").tag(true)
                }
                Toggle("Pallini di navigazione (altrimenti numeri)", isOn: device.dots)
                ColorPicker("Sfondo", selection: Binding(get: { Color(rgb: studio.deviceDraft.background) }, set: { studio.deviceDraft.background = $0.rgb }), supportsOpacity: false)
                ColorPicker("Colore testo / orologio", selection: Binding(get: { Color(rgb: studio.deviceDraft.accent) }, set: { studio.deviceDraft.accent = $0.rgb }), supportsOpacity: false)
            }
            StudioCard("Foto e schermata di blocco") {
                Picker("Ritaglio per le nuove foto", selection:$photoFill) {
                    Text("Riempi (ritaglio centrale)").tag(true)
                    Text("Adatta (foto intera)").tag(false)
                }
                photoPicker(lock:false)
                Divider()
                photoPicker(lock:true)
                Text("La foto di blocco appare con la modalità Orologio a schermo intero. Viene leggermente oscurata per migliorare la leggibilità. Le foto sono indipendenti e ridimensionate a 320 × 240.").font(.caption).foregroundStyle(.secondary)
                Text(studio.photoStatus).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Button("Ripristina display predefinito") {
                let sound = studio.deviceDraft.sound, volume = studio.deviceDraft.volume, showBattery = studio.deviceDraft.showBattery
                studio.deviceDraft = DeviceSettings(); studio.deviceDraft.sound = sound; studio.deviceDraft.volume = volume; studio.deviceDraft.showBattery = showBattery
            }
            Text("Le impostazioni del dispositivo sono condivise tra tutti i profili. Applica le modifiche in basso.").font(.caption).foregroundStyle(.secondary)
        }.disabled(busy)
    }
    private func photoPicker(lock:Bool) -> some View {
        let data=lock ? studio.deviceDraft.lockPhoto : studio.deviceDraft.homePhoto
        return VStack(alignment:.leading,spacing:8) {
            Text(lock ? "Sfondo standby" : "Sfondo pulsanti").font(.subheadline.weight(.semibold))
            ZStack {
                Color(rgb:studio.deviceDraft.background)
                if let data,let image=NSImage(data:data){Image(nsImage:image).resizable().scaledToFill()}
                if lock {
                    if data != nil {Color.black.opacity(0.35)}
                    VStack(spacing:4) {
                        TimelineView(.periodic(from:.now,by:30)){context in Text(context.date.formatted(.dateTime.hour().minute())).font(.system(size:36,weight:.medium)).monospacedDigit()}
                        if studio.deviceDraft.showDate{Text(Date().formatted(.dateTime.day().month().year())).font(.caption)}
                    }.foregroundStyle(Color(rgb:studio.deviceDraft.accent)).shadow(color:.black.opacity(0.7),radius:2)
                    VStack { Image(systemName: studio.connectionSymbol).font(.caption.weight(.semibold)).foregroundStyle(studio.connectedTransport != nil ? Color.green : Color.gray).padding(5).background(Color(rgb:studio.deviceDraft.background), in: Capsule()); Spacer() }.padding(.top, 4)
                }else {
                    VStack(spacing:4){ForEach(0..<3,id:\.self){_ in HStack(spacing:4){ForEach(0..<3,id:\.self){_ in RoundedRectangle(cornerRadius:5).fill(Color.black.opacity(0.45))}}}}
                        .padding(18)
                }
            }.frame(width:240,height:180).clipShape(RoundedRectangle(cornerRadius:10))
            HStack {
                Button("Scegli foto…"){studio.choosePhoto(lock:lock,fill:photoFill)}
                Button("Rimuovi",role:.destructive){if lock{studio.deviceDraft.lockPhoto=nil}else{studio.deviceDraft.homePhoto=nil}}.disabled(data==nil)
            }
            if lock && studio.deviceDraft.standby != "clock" {Button("Usa foto e orologio in standby"){studio.deviceDraft.standby="clock"}}
        }
    }
    private var standbyDelay: some View {
        let delay = studio.deviceDraft.timeout
        let range = 15...1800
        let presets = [15, 30, 45, 60, 90, 120, 180, 300, 600, 900, 1200, 1800]
        let options = presets.contains(delay) ? presets : (presets + [delay]).sorted()
        return VStack(alignment: .leading, spacing: 8) {
            Picker("Entra in standby dopo", selection: device.timeout) {
                ForEach(options, id: \.self) { seconds in
                    Text(standbyDuration(seconds)).tag(seconds)
                }
            }
            Stepper("Regola di 5 secondi", value: device.timeout, in: range, step: 5)
                .accessibilityValue(standbyDuration(delay))
        }.disabled(studio.deviceDraft.standby == "never")
    }

    private func standbyDuration(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) s" }
        let minutes = seconds / 60
        let remainder = seconds % 60
        return remainder == 0 ? "\(minutes) min" : "\(minutes) min \(remainder) s"
    }

    private var standbyTest: some View { Button("Prova standby ora") { studio.testStandby() }.disabled(!studio.settingsSynced || studio.hasDeviceChanges || studio.deviceDraft.standby == "never") }
    private var wakeTest: some View { Button("Riattiva display") { studio.wakeSlate() }.disabled(!studio.settingsSynced) }
    private var audioSettings: some View {
        StudioCard("Feedback sonoro") {
            Picker("Suono al tocco", selection: device.sound) {
                Text("Disattivato").tag("off"); Text("Click digitale").tag("click"); Text("Pop").tag("pop"); Text("Tono morbido").tag("soft")
            }
            slider("Volume", device.volume, 0...100).disabled(studio.deviceDraft.sound == "off")
            Label(studio.audioStatus, systemImage: "speaker.wave.2").font(.caption).foregroundStyle(.secondary)
            Text("Dopo aver applicato le impostazioni, premi un pulsante sullo Slate per provare il suono. Gli swipe non lo attivano.").font(.caption).foregroundStyle(.secondary)
        }.disabled(busy)
    }
    private var batterySettings: some View {
        VStack(alignment: .leading, spacing: 16) {
            StudioCard("Stato batteria") {
                Text(studio.battery).font(.title2.monospacedDigit())
                Text("La percentuale è stimata dalla tensione della cella, non da un sensore di capacità dedicato.").font(.caption).foregroundStyle(.secondary)
            }
            StudioCard("Alimentazione") {
                Picker("Batteria", selection: $studio.batteryDraft) {
                    Text("Mantieni impostazione del dispositivo").tag("keep"); Text("Installata").tag("installed"); Text("Assente").tag("absent"); Text("Non verificata").tag("unknown")
                }
                Toggle("Mostra indicatore batteria", isOn: device.showBattery)
            }
        }.disabled(busy)
    }
    private var networkSettings: some View {
        VStack(alignment: .leading, spacing: 16) {
            StudioCard("Collega Slate") {
                Label(studio.status, systemImage: studio.connectionSymbol)
                    .foregroundStyle(studio.synced ? Color.green : Color.secondary)
                if studio.wifiSetupInProgress {
                    ProgressView("Slate si sta collegando alla rete Wi-Fi…")
                        .controlSize(.small)
                    Text("Lascia il cavo collegato mentre Slate verifica la rete Wi-Fi.")
                        .font(.caption).foregroundStyle(.secondary)
                } else if studio.connectedTransport == "wifi" {
                    Text("Puoi scollegare il cavo USB.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Passa a USB") { studio.selectWiFi(false) }
                } else if studio.connectionMode == .wifi {
                    Button("Configura con il cavo USB") { studio.selectWiFi(false) }
                        .buttonStyle(.borderedProminent)
                } else if studio.connectedTransport == "usb" {
                    if studio.detectedIP.isEmpty {
                        wifiSetupForm
                    } else {
                        Button("Passa al Wi-Fi") { studio.selectWiFi(true) }
                            .buttonStyle(.borderedProminent)
                        DisclosureGroup("Cambia rete Wi-Fi") { wifiSetupForm }
                    }
                } else {
                    Text("Collega Slate al Mac con un cavo USB dati per configurare il Wi-Fi.")
                        .font(.caption).foregroundStyle(.secondary)
                    if studio.remembersWiFiDevice {
                        Button("Connetti a Slate via Wi-Fi") { studio.selectWiFi(true) }
                            .buttonStyle(.borderedProminent)
                    }
                }
                if let evidence=studio.wifiEvidence {
                    VStack(alignment: .leading, spacing: 4) {
                        if let network=evidence.network {
                            Label(network, systemImage: "wifi")
                        }
                        if let authentication=evidence.authentication {
                            Label(authentication, systemImage: "lock")
                        }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                    .textSelection(.enabled)
                }
                if !studio.wifiSetupError.isEmpty {
                    Label(studio.wifiSetupError, systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange).textSelection(.enabled)
                } else if studio.connectedTransport == "usb" && !studio.wifiSetupInProgress &&
                    studio.detectedIP.isEmpty && studio.wifiEvidence == nil && !studio.wifiRadioStatus.isEmpty {
                    Text(studio.wifiRadioStatus).font(.caption).foregroundStyle(.secondary)
                }
            }
            DisclosureGroup("Dettagli e opzioni avanzate") {
                VStack(alignment: .leading, spacing: 12) {
                    if !studio.wifiRadioStatus.isEmpty {
                        Text(studio.wifiRadioStatus).font(.caption).foregroundStyle(.secondary)
                    }
                    if !studio.detectedIP.isEmpty {
                        Text("IP rilevato: \(studio.detectedIP)").font(.caption).textSelection(.enabled)
                    }
                    if !studio.wifiName.isEmpty {
                        Text(studio.wifiName).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    if studio.deviceSupportsWiFiRetry && studio.connectedTransport == "usb" && studio.detectedIP.isEmpty {
                        Button("Riprova la rete salvata su Slate") { studio.retryDeviceWiFi() }
                    }
                    HStack {
                        TextField("IPv4 di Slate", text: $studio.wifiIP)
                        Button("Connetti con IP manuale") { studio.selectWiFi(true, manualIP: true) }
                            .disabled(!studio.validManualWiFiIP)
                    }
                    Picker("Porta USB", selection: Binding(get: { studio.preferredPort }, set: { studio.changePort($0) })) {
                        Text("Automatica").tag("")
                        ForEach(Array(Set(studio.ports + (studio.preferredPort.isEmpty ? [] : [studio.preferredPort]))).sorted(), id: \.self) {
                            Text($0.replacingOccurrences(of: "/dev/", with: "")).tag($0)
                        }
                    }
                    Toggle("Riconnessione automatica", isOn: Binding(get: { studio.autoConnect }, set: { studio.autoConnect = $0; if !$0 { studio.resetConnection() } }))
                }.padding(.top, 10)
            }
            .disabled(studio.wifiSetupInProgress)
            StudioCard("Slate Studio") {
                Toggle("Nascondi l’icona dal Dock", isOn: Binding(get: { studio.hideDockIcon }, set: { studio.setHideDockIcon($0) }))
                    .help("Puoi riaprire Slate Studio dall’icona nella barra dei menu.")
                Toggle("Avvia al login", isOn: Binding(get: { studio.loginEnabled }, set: { studio.setLogin($0) }))
            }
        }.disabled(busy)
    }

    private var wifiSetupForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Inserisci nome e password della rete Wi-Fi a 2,4 GHz.")
                .font(.caption).foregroundStyle(.secondary)
            TextField("Nome rete (SSID)", text: $ssid)
            SecureField("Password Wi-Fi", text: $password)
            Button("Connetti Slate al Wi-Fi") {
                if studio.provisionWiFi(ssid,password) {password=""}
            }
            .buttonStyle(.borderedProminent)
            .disabled(!studio.canSetUpWiFi || ssid.isEmpty || ssid.utf8.count>32 || !(8...63).contains(password.utf8.count))
        }
    }

    private var updateSettings: some View {
        VStack(alignment: .leading, spacing: 16) {
            StudioCard("Slate Studio") {
                Text("Versione installata: \(currentVersion)")
                if AppUpdater.shared.enabled { Button("Controlla aggiornamenti…") { AppUpdater.shared.check() } }
                else { Text("Aggiornamenti automatici non configurati. È necessario un feed Sparkle con release firmate.").font(.caption).foregroundStyle(.secondary) }
            }
            StudioCard("Firmware Slate") {
                Text("Versione dispositivo: \(studio.deviceFirmwareVersion)").font(.headline)
                Picker("Connessione", selection: connectionModeBinding) {
                    connectionModeOptions
                }.pickerStyle(.segmented).disabled(busy)
                Text("Seleziona un firmware applicativo .bin per Freenove FNK0104B. Mantieni un’alimentazione stabile e non scollegare Slate durante l’installazione.").font(.caption).foregroundStyle(.secondary)
                if studio.connectedTransport == "usb" && !studio.usbFirmwareUpdate {
                    Text("Per aggiornare tramite USB serve firmware Slate 0.5.1 o successivo. Se è installata una versione precedente, aggiorna una prima volta via USB con il build script oppure via Wi-Fi.").font(.caption).foregroundStyle(.secondary)
                }
                Button { studio.chooseFirmware() } label: { Label("Seleziona firmware .bin…", systemImage: "arrow.down.circle") }
                    .buttonStyle(.borderedProminent).disabled(!studio.canUpdateFirmware || busy)
                if let progress = studio.otaProgress {
                    HStack {
                        Label(studio.otaFinalizing ? "Verifica firmware" : "Trasferimento firmware",
                              systemImage: studio.otaFinalizing ? "checkmark.shield" : "arrow.down.circle")
                        Spacer()
                        Text(progress, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                    }.font(.headline)
                    ProgressView(value: progress)
                    Button("Annulla aggiornamento", role: .destructive) { studio.cancelFirmwareUpdate() }.disabled(studio.otaFinalizing)
                } else if !studio.canUpdateFirmware {
                    Button("Apri impostazioni connessione") { section = .network }
                }
                Text(studio.otaStatus).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
    }
}
