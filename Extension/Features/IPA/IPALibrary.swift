import Foundation
import SwiftUI

/// How an app opens: the app's own choice, else the default in Cài đặt IPA (full screen unless changed).
nonisolated enum IPAOpenMode: String, Codable, CaseIterable, Sendable {
    case fullScreen, window
}

/// What the library keeps of its own about each installed app (the runtime keeps the app itself), keyed by the app's
/// folder (`IPAInstalledApp.id`), in this app's UserDefaults. Nothing secret.
nonisolated struct IPAAppPrefs: Codable, Hashable, Sendable {
    var pinnedAt: Date?
    var customName: String?
    var openMode: IPAOpenMode?
    /// Face ID / the passcode before it opens.
    var locked = false
}

nonisolated enum IPASort: String, CaseIterable, Sendable {
    case recent, name, size
}

nonisolated enum IPALayout: String, Sendable {
    case list, grid
}

/// The library: the installed apps (from the runtime, never a list of its own), what it keeps about them, their
/// sizes and signatures, and the search, sort and filter on screen.
@Observable
final class IPALibrary {
    static let shared = IPALibrary()

    let runtime = IPARuntime.shared
    private(set) var apps: [IPAInstalledApp] = []
    private(set) var prefs: [String: IPAAppPrefs] = [:]
    /// Bytes of each app (its bundle) and of its data.
    private(set) var sizes: [String: (app: Int64, data: Int64)] = [:]
    private(set) var signStates: [String: IPASignState] = [:]
    private(set) var icons: [String: UIImage] = [:]
    private(set) var loadedOnce = false
    /// One install, open, re-sign or removal at a time.
    private(set) var busy: String?

    var query = ""
    var sort: IPASort { didSet { UserDefaults.standard.set(sort.rawValue, forKey: Self.sortKey) } }
    var layout: IPALayout { didSet { UserDefaults.standard.set(layout.rawValue, forKey: Self.layoutKey) } }
    var onlyNeedsAction: Bool { didSet { UserDefaults.standard.set(onlyNeedsAction, forKey: Self.filterKey) } }
    var defaultOpenMode: IPAOpenMode {
        didSet { UserDefaults.standard.set(defaultOpenMode.rawValue, forKey: Self.openModeKey) }
    }

    static let prefsKey = "ipa.prefs"
    static let sortKey = "ipa.sort"
    static let layoutKey = "ipa.layout"
    static let filterKey = "ipa.needsAction"
    static let openModeKey = "ipa.openMode"
    static let trustKey = "ipa.trustShown"

    init() {
        let defaults = UserDefaults.standard
        sort = IPASort(rawValue: defaults.string(forKey: Self.sortKey) ?? "") ?? .recent
        layout = IPALayout(rawValue: defaults.string(forKey: Self.layoutKey) ?? "") ?? .list
        onlyNeedsAction = defaults.bool(forKey: Self.filterKey)
        defaultOpenMode = IPAOpenMode(rawValue: defaults.string(forKey: Self.openModeKey) ?? "") ?? .fullScreen
        if let data = defaults.data(forKey: Self.prefsKey),
           let stored = try? JSONDecoder().decode([String: IPAAppPrefs].self, from: data) {
            prefs = stored
        }
    }

    // MARK: reading

    /// Reads the apps again from the runtime, then (in the background) their sizes, icons and signatures. Never
    /// signs or renews anything.
    func reload() async {
        load(apps: runtime.installedApps())
        // what the library kept about apps that are gone goes with them
        let ids = Set(apps.map(\.id))
        if prefs.keys.contains(where: { !ids.contains($0) }) {
            prefs = prefs.filter { ids.contains($0.key) }
            savePrefs()
        }
        sizes = sizes.filter { ids.contains($0.key) }
        icons = icons.filter { ids.contains($0.key) }
        for app in apps {
            if icons[app.id] == nil, let icon = await runtime.icon(for: app.id, dark: false) { icons[app.id] = icon }
            signStates[app.id] = await runtime.signatureState(of: app.id)
        }
        signStates = signStates.filter { ids.contains($0.key) }
        for app in apps {
            let paths = (app.bundlePath, app.dataPaths)
            let measured = await Task.detached(priority: .utility) {
                (IPALibrary.folderSize(paths.0), paths.1.reduce(Int64(0)) { $0 + IPALibrary.folderSize($1) })
            }.value
            sizes[app.id] = measured
        }
    }

    /// The list as the runtime gave it (tests give their own).
    func load(apps: [IPAInstalledApp], signStates: [String: IPASignState]? = nil) {
        self.apps = apps
        if let signStates { self.signStates = signStates }
        loadedOnce = true
    }

    func app(_ id: String) -> IPAInstalledApp? { apps.first { $0.id == id } }

    func name(of app: IPAInstalledApp) -> String {
        prefs[app.id]?.customName.flatMap { $0.isEmpty ? nil : $0 } ?? app.name
    }

    func openMode(of app: IPAInstalledApp) -> IPAOpenMode {
        let mode = prefs[app.id]?.openMode ?? defaultOpenMode
        return mode == .window && !runtime.supportsWindows ? .fullScreen : mode
    }

    func needsAction(_ app: IPAInstalledApp) -> Bool {
        app.executableProblem != nil || (signStates[app.id]?.needsAction ?? false)
    }

    /// The status a row shows, only when something needs doing.
    func status(of app: IPAInstalledApp) -> String? {
        if app.executableProblem != nil { return String(localized: "Không chạy được") }
        switch signStates[app.id] {
        case .needsSigning: return String(localized: "Cần ký lại")
        case .noCertificate: return String(localized: "Thiếu chứng chỉ")
        default: return nil
        }
    }

    /// What the list shows: the search (name or bundle ID, with or without Vietnamese marks), the filter, then pinned
    /// apps first (in the order pinned), then the rest by the sort chosen.
    var visibleApps: [IPAInstalledApp] {
        let words = Self.fold(query).split(separator: " ").map(String.init)
        let found = apps.filter { app in
            if onlyNeedsAction && !needsAction(app) { return false }
            guard !words.isEmpty else { return true }
            let text = Self.fold(name(of: app) + " " + app.name + " " + app.bundleID)
            return words.allSatisfy { text.contains($0) }
        }
        let pinned = found.filter { prefs[$0.id]?.pinnedAt != nil }
            .sorted { (prefs[$0.id]?.pinnedAt ?? .distantPast) < (prefs[$1.id]?.pinnedAt ?? .distantPast) }
        let rest = found.filter { prefs[$0.id]?.pinnedAt == nil }.sorted(by: order)
        return pinned + rest
    }

    var isFiltering: Bool { onlyNeedsAction || !query.trimmingCharacters(in: .whitespaces).isEmpty }

    private func order(_ a: IPAInstalledApp, _ b: IPAInstalledApp) -> Bool {
        switch sort {
        case .recent:
            let x = a.lastLaunched ?? a.installed ?? .distantPast, y = b.lastLaunched ?? b.installed ?? .distantPast
            return x != y ? x > y : name(of: a).localizedStandardCompare(name(of: b)) == .orderedAscending
        case .name:
            return name(of: a).localizedStandardCompare(name(of: b)) == .orderedAscending
        case .size:
            let x = (sizes[a.id]?.app ?? 0) + (sizes[a.id]?.data ?? 0), y = (sizes[b.id]?.app ?? 0) + (sizes[b.id]?.data ?? 0)
            return x > y
        }
    }

    /// Lowercase, without Vietnamese marks ("Đường" → "duong").
    nonisolated static func fold(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{0111}", with: "d").replacingOccurrences(of: "\u{0110}", with: "d")
            .folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "vi"))
            .lowercased()
    }

    // MARK: the library's own settings

    func update(_ id: String, _ change: (inout IPAAppPrefs) -> Void) {
        var p = prefs[id] ?? IPAAppPrefs()
        change(&p)
        prefs[id] = p
        savePrefs()
    }

    func togglePin(_ app: IPAInstalledApp) {
        update(app.id) { $0.pinnedAt = $0.pinnedAt == nil ? .now : nil }
    }

    private func savePrefs() {
        if let data = try? JSONEncoder().encode(prefs) { UserDefaults.standard.set(data, forKey: Self.prefsKey) }
    }

    // MARK: actions (one at a time)

    /// Marks the library busy with `what` for the duration of `body`; nil when something else runs.
    func exclusive<T>(_ what: String, _ body: () async -> T) async -> T? {
        guard busy == nil, !runtime.isBusy else { return nil }
        busy = what
        defer { busy = nil }
        return await body()
    }

    /// Said when an action is asked for while another runs.
    static var busyMessage: String { String(localized: "Đang có thao tác khác (cài, ký hoặc mở ứng dụng). Hãy thử lại sau.") }

    /// Opens the app (after Face ID when it is locked). Full screen ends this process: what the library showed is saved
    /// first, so it comes back as it was. The error to show, or nil (it opened, or Face ID was cancelled).
    func open(_ app: IPAInstalledApp, mode: IPAOpenMode? = nil, scrollTo: String? = nil) async -> String? {
        if prefs[app.id]?.locked == true {
            guard await DeviceLock.unlock(reason: String(localized: "Mở \(name(of: app))")) else { return nil }
        }
        let mode = mode ?? openMode(of: app)
        let result = await exclusive("open") { () async -> String? in
            if mode == .fullScreen {
                IPAReturnState.save(library: self, appID: app.id, scrollTo: scrollTo ?? app.id)
            }
            let error = await runtime.open(app.id, window: mode == .window)
            if error != nil { IPAReturnState.clear() }
            return error
        }
        guard let result else { return Self.busyMessage }
        await reload()
        return result
    }

    // MARK: sizes

    nonisolated static func folderSize(_ path: String) -> Int64 {
        guard !path.isEmpty else { return 0 }
        let url = URL(fileURLWithPath: path)
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey],
                                                          options: [], errorHandler: nil) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in walker {
            let values = try? file.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey])
            if values?.isRegularFile == true { total += Int64(values?.totalFileAllocatedSize ?? 0) }
        }
        return total
    }
}

/// What the library showed when an app opened full screen (which ends this process): the next launch opens Tiện ích
/// → Ứng dụng IPA again with the same search, filter and place in the list. Used once.
nonisolated struct IPAReturnState: Codable, Sendable {
    var appID: String
    var at: Date
    var query: String
    var scrollTo: String?

    static let key = "ipa.return"

    @MainActor static func save(library: IPALibrary, appID: String, scrollTo: String?) {
        let state = IPAReturnState(appID: appID, at: .now, query: library.query, scrollTo: scrollTo)
        if let data = try? JSONEncoder().encode(state) { UserDefaults.standard.set(data, forKey: key) }
    }

    /// The state saved in the last day, removed as it is read.
    static func take() -> IPAReturnState? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        clear()
        guard let state = try? JSONDecoder().decode(IPAReturnState.self, from: data),
              state.at > Date.now.addingTimeInterval(-86_400) else { return nil }
        return state
    }

    static var isPending: Bool { UserDefaults.standard.data(forKey: key) != nil }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }

    /// Why the last full-screen open failed, as the runtime left it (LCBootstrap's "error"), removed as it is read.
    static func takeLaunchError() -> String? {
        let defaults = UserDefaults.standard
        guard let error = defaults.string(forKey: "error") else { return nil }
        defaults.removeObject(forKey: "error")
        return error
    }
}
