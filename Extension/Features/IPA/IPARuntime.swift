import Foundation
import ObjectiveC
import UIKit

/// zContainer's bridge as ExtensionIOS sees it: the same selectors as `EXIPABridge` (Vendor/zContainerBridge), called
/// through the Objective-C runtime, so this app builds and runs (tests, simulator) without the runtime inside it.
@objc protocol EXIPABridgeAPI: NSObjectProtocol {
    @objc(reload) func reload()
    @objc(installedApps) func installedApps() -> [[String: Any]]
    @objc(iconFor:dark:completion:) func icon(for id: String, dark: Bool, completion: @escaping (UIImage?) -> Void)
    @objc(isBusy) func isBusy() -> Bool
    @objc(installIPA:bundleIdentifier:replacing:progress:completion:)
    func installIPA(_ ipaPath: String, bundleIdentifier: String, replacing: String?,
                    progress: @escaping (Double) -> Void,
                    completion: @escaping ([String: Any]?, String?, String?) -> Void)
    @objc(supportsWindows) func supportsWindows() -> Bool
    @objc(openApp:window:completion:) func openApp(_ id: String, window: Bool, completion: @escaping (String?) -> Void)
    @objc(signatureStateOf:completion:) func signatureState(of id: String, completion: @escaping (Int) -> Void)
    @objc(resignApp:progress:completion:)
    func resignApp(_ id: String, progress: @escaping (Double) -> Void, completion: @escaping (String?) -> Void)
    @objc(uninstallApp:deleteData:completion:)
    func uninstallApp(_ id: String, deleteData: Bool, completion: @escaping (String?) -> Void)
    @objc(certificateSummary) func certificateSummary() -> [String: Any]
    @objc(checkCertificate:) func checkCertificate(_ completion: @escaping (Int, Date?, String?, String?) -> Void)
    @objc(checkSigning:) func checkSigning(_ completion: @escaping (String?) -> Void)
    @objc(importCertificate:password:completion:)
    func importCertificate(_ data: Data, password: String, completion: @escaping (String?) -> Void)
    @objc(useZeusCertificate) func useZeusCertificate() -> Bool
    @objc(leftDataFor:) func leftData(for bundleID: String) -> [[String: Any]]
    @objc(attachData:to:) func attachData(_ folder: String, to id: String) -> String?
}

/// An app installed in ExtensionIOS's container, as the runtime lists it. `id` is its folder there: stable across
/// updates (an update replaces the bundle in the same folder), so the library keys its own settings by it.
nonisolated struct IPAInstalledApp: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var bundleID: String
    var version: String
    var build: String
    var minimumOS: String
    var bundlePath: String
    var dataPaths: [String]
    var isShared: Bool
    var is32bit: Bool
    var needsJIT: Bool
    var dontSign: Bool
    var running: Bool
    var signing: Bool
    var lastLaunched: Date?
    var installed: Date?
    /// Why the runtime cannot run its executable (missing, encrypted…), in its words.
    var executableProblem: String?

    var versionText: String { build.isEmpty || build == version ? version : "\(version) (\(build))" }

    init?(bridge d: [String: Any]) {
        guard let id = d["id"] as? String else { return nil }
        self.id = id
        name = d["name"] as? String ?? id
        bundleID = d["bundleId"] as? String ?? ""
        version = d["version"] as? String ?? ""
        build = d["build"] as? String ?? ""
        minimumOS = d["minimumOS"] as? String ?? ""
        bundlePath = d["bundlePath"] as? String ?? ""
        dataPaths = d["dataPaths"] as? [String] ?? []
        isShared = d["isShared"] as? Bool ?? false
        is32bit = d["is32bit"] as? Bool ?? false
        needsJIT = d["needsJIT"] as? Bool ?? false
        dontSign = d["dontSign"] as? Bool ?? false
        running = d["running"] as? Bool ?? false
        signing = d["signing"] as? Bool ?? false
        lastLaunched = d["lastLaunched"] as? Date
        installed = d["installed"] as? Date
        executableProblem = d["executableProblem"] as? String
    }

    init(id: String, name: String, bundleID: String, version: String, build: String = "") {
        self.id = id
        self.name = name
        self.bundleID = bundleID
        self.version = version
        self.build = build
        minimumOS = ""
        bundlePath = ""
        dataPaths = []
        isShared = false
        is32bit = false
        needsJIT = false
        dontSign = false
        running = false
        signing = false
    }
}

/// Where an app's signature stands, as iOS sees it now (not a guess from dates).
nonisolated enum IPASignState: Int, Sendable {
    /// iOS accepts it: it opens without signing.
    case valid = 0
    /// iOS no longer accepts it: it is signed again (with the stored certificate) when it opens.
    case needsSigning = 1
    /// It needs signing and there is no certificate to sign with.
    case noCertificate = 2
    /// Set not to be signed, or 32-bit (needs JIT).
    case notSigned = 3
    case unknown = 4

    var needsAction: Bool { self == .needsSigning || self == .noCertificate }
}

/// Data of an app removed with "Gỡ và giữ dữ liệu", waiting for the app to come back.
nonisolated struct IPALeftData: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var path: String
}

/// The runtime inside this app (zContainer's LiveContainerSwiftUI, loaded by LiveContainerShared before the UI), or
/// none: a build without it (simulator, tests) shows the library as unavailable and changes nothing else.
@Observable
final class IPARuntime {
    static let shared = IPARuntime()

    private let bridge: (any EXIPABridgeAPI)?
    var isAvailable: Bool { bridge != nil }

    init() {
        bridge = Self.findBridge()
    }

    private static func findBridge() -> (any EXIPABridgeAPI)? {
        // +[EXIPABridge shared], called through the runtime (the class is only there when the runtime is)
        guard let cls = NSClassFromString("EXIPABridge") else { return nil }
        let selector = NSSelectorFromString("shared")
        guard let method = class_getClassMethod(cls, selector) else { return nil }
        typealias Getter = @convention(c) (AnyClass, Selector) -> Unmanaged<AnyObject>
        let getter = unsafeBitCast(method_getImplementation(method), to: Getter.self)
        guard let object = getter(cls, selector).takeUnretainedValue() as? NSObject,
              object.responds(to: NSSelectorFromString("installIPA:bundleIdentifier:replacing:progress:completion:"))
        else { return nil }
        return unsafeBitCast(object, to: (any EXIPABridgeAPI).self)
    }

    // MARK: apps

    /// The apps installed now, read from disk again.
    func installedApps() -> [IPAInstalledApp] {
        guard let bridge else { return [] }
        bridge.reload()
        return bridge.installedApps().compactMap(IPAInstalledApp.init(bridge:))
    }

    var isBusy: Bool { bridge?.isBusy() ?? false }
    var supportsWindows: Bool { bridge?.supportsWindows() ?? false }

    func icon(for id: String, dark: Bool) async -> UIImage? {
        guard let bridge else { return nil }
        return await withCheckedContinuation { c in
            bridge.icon(for: id, dark: dark) { c.resume(returning: $0) }
        }
    }

    func signatureState(of id: String) async -> IPASignState {
        guard let bridge else { return .unknown }
        return await withCheckedContinuation { c in
            bridge.signatureState(of: id) { c.resume(returning: IPASignState(rawValue: $0) ?? .unknown) }
        }
    }

    // MARK: install, open, sign, remove

    struct InstallResult: Sendable {
        var app: IPAInstalledApp?
        var error: String?
        var warning: String?
    }

    func install(ipa: URL, bundleID: String, replacing: String?, progress: @escaping @Sendable (Double) -> Void) async -> InstallResult {
        guard let bridge else { return InstallResult(error: IPARuntime.missing) }
        return await withCheckedContinuation { c in
            bridge.installIPA(ipa.path, bundleIdentifier: bundleID, replacing: replacing, progress: { progress($0) }) { app, error, warning in
                c.resume(returning: InstallResult(app: app.flatMap(IPAInstalledApp.init(bridge:)), error: error, warning: warning))
            }
        }
    }

    /// nil when it opened. Full screen: this process ends right after (the runtime relaunches the app as the guest).
    func open(_ id: String, window: Bool) async -> String? {
        guard let bridge else { return IPARuntime.missing }
        return await withCheckedContinuation { c in
            bridge.openApp(id, window: window) { c.resume(returning: $0) }
        }
    }

    func resign(_ id: String, progress: @escaping @Sendable (Double) -> Void) async -> String? {
        guard let bridge else { return IPARuntime.missing }
        return await withCheckedContinuation { c in
            bridge.resignApp(id, progress: { progress($0) }) { c.resume(returning: $0) }
        }
    }

    func uninstall(_ id: String, deleteData: Bool) async -> String? {
        guard let bridge else { return IPARuntime.missing }
        return await withCheckedContinuation { c in
            bridge.uninstallApp(id, deleteData: deleteData) { c.resume(returning: $0) }
        }
    }

    func leftData(for bundleID: String) -> [IPALeftData] {
        (bridge?.leftData(for: bundleID) ?? []).compactMap { d in
            guard let id = d["id"] as? String else { return nil }
            return IPALeftData(id: id, name: d["name"] as? String ?? id, path: d["path"] as? String ?? "")
        }
    }

    /// nil when the app now uses that data folder.
    func attachData(_ folder: String, to id: String) -> String? {
        guard let bridge else { return IPARuntime.missing }
        return bridge.attachData(folder, to: id)
    }

    // MARK: certificate

    struct CertificateSummary: Sendable {
        var has = false
        var fromZeus = false
        var zeusBundled = false
        var team: String?
        var expires: Date?
        var problem: String?
        var appGroup = ""
        var teamOfApp: String?
    }

    func certificateSummary() -> CertificateSummary {
        guard let d = bridge?.certificateSummary() else { return CertificateSummary() }
        return CertificateSummary(
            has: d["has"] as? Bool ?? false, fromZeus: d["fromZeus"] as? Bool ?? false,
            zeusBundled: d["zeusBundled"] as? Bool ?? false, team: d["team"] as? String,
            expires: d["expires"] as? Date, problem: d["problem"] as? String,
            appGroup: d["appGroup"] as? String ?? "", teamOfApp: d["teamOfApp"] as? String)
    }

    /// Apple's answer about the stored certificate (OCSP): status 0 good, 1 revoked, else `error`.
    func checkCertificate() async -> (status: Int, expires: Date?, team: String?, error: String?) {
        guard let bridge else { return (2, nil, nil, IPARuntime.missing) }
        return await withCheckedContinuation { c in
            bridge.checkCertificate { status, expires, team, error in
                c.resume(returning: (status, expires, team, error))
            }
        }
    }

    /// nil when a test library signed with the certificate loads (apps open without JIT).
    func checkSigning() async -> String? {
        guard let bridge else { return IPARuntime.missing }
        return await withCheckedContinuation { c in
            bridge.checkSigning { c.resume(returning: $0) }
        }
    }

    func importCertificate(_ data: Data, password: String) async -> String? {
        guard let bridge else { return IPARuntime.missing }
        return await withCheckedContinuation { c in
            bridge.importCertificate(data, password: password) { c.resume(returning: $0) }
        }
    }

    func useZeusCertificate() -> Bool { bridge?.useZeusCertificate() ?? false }

    nonisolated static let missing = String(localized: "Bản Extension này không có bộ chạy IPA. Hãy cài bản IPA đầy đủ (build từ GitHub Actions) qua Zeus.")
}
