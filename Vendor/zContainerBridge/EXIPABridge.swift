//
//  EXIPABridge.swift
//  LiveContainerSwiftUI (added by ExtensionIOS)
//
//  The one door ExtensionIOS's own screens (Tiện ích → Ứng dụng IPA) use into zContainer's runtime: the apps
//  installed in the host's container, installing an IPA, opening, re-signing and removing an app, and the signing
//  certificate. ExtensionIOS reaches it with NSClassFromString("EXIPABridge") once LiveContainerSwiftUI is loaded
//  (LCBootstrap loads it before the host's UI starts), and calls it through an @objc protocol of its own
//  (IPARuntime.swift) with the same selectors, so neither module imports the other.
//
//  Copied into LiveContainerSwiftUI/ExtensionBridge by tools/runtime/prepare.sh before zContainer is built.
//  Everything runs on the main thread; heavy work is done by zContainer's code off it.
//

import UIKit
import SwiftUI

@objc(EXIPABridge)
public final class EXIPABridge: NSObject {
    @objc public static let shared = EXIPABridge()

    private var coordinator: AppLaunchCoordinator!
    private var model: SharedModel { DataManager.shared.model }
    private var loaded = false

    private override init() {
        super.init()
    }

    // MARK: Apps

    /// Reads the installed apps from disk again (as LiveContainerSwiftUIApp.init does), only those in this app's
    /// own container (Documents/Applications, and the app group's when there is one).
    @objc(reload)
    public func reload() {
        MainActor.assumeIsolated {
            let fm = FileManager()
            var apps: [LCAppModel] = []
            var hidden: [LCAppModel] = []
            var emulators: [LCAppModel] = []
            var dataFolders: [String] = []
            func load(_ folder: URL, shared: Bool) {
                try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
                AppBundleSwap.recover(in: folder)
                let names = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
                for name in names where name.hasSuffix(".app") {
                    // reuse the model already made for this folder, so a launch in progress keeps its state
                    if let old = (model.apps + model.hiddenApps).first(where: { $0.appInfo.relativeBundlePath == name && $0.appInfo.isShared == shared }),
                       old.appInfo.bundlePath() == folder.appendingPathComponent(name).path {
                        if old.appInfo.isHidden { hidden.append(old) } else { apps.append(old) }
                        if old.appInfo.is32bitEmulator { emulators.append(old) }
                        continue
                    }
                    guard let info = LCAppInfo(bundlePath: folder.appendingPathComponent(name).path) else { continue }
                    info.relativeBundlePath = name
                    info.isShared = shared
                    let app = LCAppModel(appInfo: info)
                    if info.isHidden { hidden.append(app) } else { apps.append(app) }
                    if info.is32bitEmulator { emulators.append(app) }
                }
            }
            load(LCPath.bundlePath, shared: false)
            if LCPath.lcGroupDocPath != LCPath.docPath {
                load(LCPath.lcGroupBundlePath, shared: true)
            }
            try? fm.createDirectory(at: LCPath.dataPath, withIntermediateDirectories: true)
            for name in (try? fm.contentsOfDirectory(atPath: LCPath.dataPath.path)) ?? [] {
                if LCPath.dataPath.appendingPathComponent(name).hasDirectoryPath { dataFolders.append(name) }
            }
            try? fm.createDirectory(at: LCPath.tweakPath, withIntermediateDirectories: true)
            model.apps = apps
            model.hiddenApps = hidden
            model.arm32EmuApps = emulators
            model.appDataFolderNames = dataFolders
            if coordinator == nil {
                coordinator = AppLaunchCoordinator(sharedModel: model)
            } else {
                for app in apps + hidden { app.delegate = coordinator }
            }
            loaded = true
        }
    }

    private func ensureLoaded() {
        if !loaded { reload() }
    }

    private func app(_ id: String) -> LCAppModel? {
        ensureLoaded()
        return MainActor.assumeIsolated {
            (model.apps + model.hiddenApps).first { $0.appInfo.relativeBundlePath == id }
        }
    }

    /// One dictionary per installed app (keys: see IPARuntime.swift, `IPAInstalledApp.init(bridge:)`).
    @objc(installedApps)
    public func installedApps() -> [[String: Any]] {
        ensureLoaded()
        return MainActor.assumeIsolated {
            (model.apps + model.hiddenApps).compactMap { describe($0) }
        }
    }

    private func describe(_ app: LCAppModel) -> [String: Any]? {
        let info = app.appInfo
        guard let id = info.relativeBundlePath, let bundlePath = info.bundlePath() else { return nil }
        let plist = NSDictionary(contentsOfFile: (bundlePath as NSString).appendingPathComponent("Info.plist"))
        var d: [String: Any] = [
            "id": id,
            "name": info.displayName() ?? id,
            "bundleId": info.bundleIdentifier() ?? "",
            "version": info.version() ?? "",
            "build": plist?["CFBundleVersion"] as? String ?? "",
            "minimumOS": plist?["MinimumOSVersion"] as? String ?? "",
            "bundlePath": bundlePath,
            "dataPaths": info.containers.map { $0.containerURL.path },
            "isShared": info.isShared,
            "is32bit": info.is32bit,
            "needsJIT": info.isJITNeeded,
            "dontSign": info.dontSign,
            "running": app.isAppRunning,
            "signing": app.isSigningInProgress,
        ]
        if let date = info.lastLaunched { d["lastLaunched"] = date }
        if let date = info.installationDate { d["installed"] = date }
        if let problem = info.executableProblem() { d["executableProblem"] = problem.loc }
        return d
    }

    /// The app's icon as zContainer draws it for its Home Screen (IconServices), or nil when it is not drawn yet:
    /// `completion` then gets it once drawn.
    @objc(iconFor:dark:completion:)
    public func icon(for id: String, dark: Bool, completion: @escaping (UIImage?) -> Void) {
        guard let app = app(id) else { completion(nil); return }
        MainActor.assumeIsolated {
            if let image = app.appInfo.cachedHomeScreenIconIsDarkIcon(dark) {
                completion(image)
                return
            }
            app.appInfo.drawHomeScreenIconIsDarkIcon(dark) {
                completion(app.appInfo.cachedHomeScreenIconIsDarkIcon(dark))
            }
        }
    }

    // MARK: Installing

    /// Whether an install, a launch or a re-sign is running in the runtime.
    @objc(isBusy)
    public func isBusy() -> Bool {
        ensureLoaded()
        return MainActor.assumeIsolated {
            coordinator.isInstalling || (model.apps + model.hiddenApps).contains { $0.isAppRunning || $0.isSigningInProgress }
        }
    }

    /// Installs the IPA at `ipaPath` (a copy the host made, deleted by the host afterwards): a new app when
    /// `replacing` is nil, else in place of that installed copy, keeping its data and settings. The bundle ID must be
    /// `bundleIdentifier`, the one the host's preview showed. `progress` gets 0…1 (unpacking to 0.8, then signing);
    /// `completion` gets the app (or nil), an error to show, and a warning (installed, but signing said something).
    @objc(installIPA:bundleIdentifier:replacing:progress:completion:)
    public func installIPA(_ ipaPath: String, bundleIdentifier: String, replacing: String?,
                           progress: @escaping (Double) -> Void,
                           completion: @escaping ([String: Any]?, String?, String?) -> Void) {
        ensureLoaded()
        MainActor.assumeIsolated {
            guard !coordinator.isInstalling else {
                completion(nil, "zc.install.busy".loc, nil)
                return
            }
            coordinator.isInstalling = true
            coordinator.errorMessage = nil
            let coordinator = self.coordinator!
            let watcher = Task { @MainActor in
                while !Task.isCancelled {
                    progress(Double(coordinator.installProgress))
                    try? await Task.sleep(nanoseconds: 150_000_000)
                }
            }
            Task { @MainActor in
                defer {
                    watcher.cancel()
                    coordinator.isInstalling = false
                }
                do {
                    let outcome = try await coordinator.installIpaFile(URL(fileURLWithPath: ipaPath),
                                                                      policy: .preset(bundleIdentifier: bundleIdentifier, replacesFolder: replacing))
                    let warning = coordinator.errorMessage
                    coordinator.errorMessage = nil
                    progress(1)
                    completion(outcome.app.flatMap { self.describe($0) }, outcome.app == nil ? "Đã huỷ." : nil, warning)
                } catch {
                    coordinator.errorMessage = nil
                    completion(nil, error.localizedDescription, nil)
                }
            }
        }
    }

    // MARK: Opening

    /// Whether multitasking windows can open here: the LiveProcess extension is inside this app and iOS allows it.
    @objc(supportsWindows)
    public func supportsWindows() -> Bool {
        if #available(iOS 16.0, *) {
            return LCUtils.liveProcessBundleIdentifier() != nil
        }
        return false
    }

    /// Opens the app: signs it first if iOS no longer accepts its signature, then either relaunches this app as the
    /// guest app (full screen; this process ends) or opens it in a multitasking window. `completion` gets nil when it
    /// opened (only reached in window mode, or when it was already open), else the error.
    @objc(openApp:window:completion:)
    public func openApp(_ id: String, window: Bool, completion: @escaping (String?) -> Void) {
        guard let app = app(id) else { completion("Không tìm thấy ứng dụng."); return }
        MainActor.assumeIsolated {
            if window, !supportsWindows() {
                completion("Bản Extension này không có phần mở rộng LiveProcess nên không mở được trong cửa sổ.")
                return
            }
            // the host keeps its own lock (Face ID per app); zContainer's would ask again
            if app.appInfo.isLocked { app.appInfo.isLocked = false }
            coordinator.errorMessage = nil
            Task { @MainActor in
                let opened = await self.coordinator.open(app, forceJIT: false, multitask: window)
                let error = self.coordinator.errorMessage
                self.coordinator.errorMessage = nil
                completion(opened ? nil : (error ?? "Không mở được ứng dụng."))
            }
        }
    }

    // MARK: Signing

    /// 0: iOS accepts the app's signature now; 1: it does not (needs signing); 2: no certificate to sign with;
    /// 3: the app is set not to be signed or is 32-bit (JIT only); 4: unreadable.
    @objc(signatureStateOf:completion:)
    public func signatureState(of id: String, completion: @escaping (Int) -> Void) {
        guard let app = app(id), let bundlePath = app.appInfo.bundlePath() else { completion(4); return }
        let plist = NSDictionary(contentsOfFile: (bundlePath as NSString).appendingPathComponent("Info.plist"))
        guard let exec = plist?["CFBundleExecutable"] as? String else { completion(4); return }
        if app.appInfo.dontSign || app.appInfo.is32bit { completion(3); return }
        let path = (bundlePath as NSString).appendingPathComponent(exec)
        let hasCertificate = LCSharedUtils.certificatePassword() != nil && LCUtils.certificateData() != nil
        DispatchQueue.global(qos: .utility).async {
            let valid = checkCodeSignature(path)
            DispatchQueue.main.async {
                completion(valid ? 0 : (hasCertificate ? 1 : 2))
            }
        }
    }

    /// Signs the app again with the stored certificate (`forceResign`), then checks iOS accepts it. nil = done.
    @objc(resignApp:progress:completion:)
    public func resignApp(_ id: String, progress: @escaping (Double) -> Void, completion: @escaping (String?) -> Void) {
        guard let app = app(id) else { completion("Không tìm thấy ứng dụng."); return }
        MainActor.assumeIsolated {
            if app.isAppRunning || app.isSigningInProgress {
                completion("Ứng dụng đang bận (đang mở hoặc đang ký).")
                return
            }
            let watcher = Task { @MainActor in
                while !Task.isCancelled {
                    progress(app.signProgress)
                    try? await Task.sleep(nanoseconds: 150_000_000)
                }
            }
            Task { @MainActor in
                defer { watcher.cancel() }
                do {
                    try await app.forceResign()
                    self.signatureState(of: id) { state in
                        completion(state == 0 ? nil : "Đã ký nhưng iOS chưa chấp nhận chữ ký của ứng dụng.")
                    }
                } catch {
                    completion(error.localizedDescription)
                }
            }
        }
    }

    // MARK: Removing

    /// Removes the app. With `deleteData`, its data folders and keychain items go too; else they stay for a later
    /// install of the same app. nil = done.
    @objc(uninstallApp:deleteData:completion:)
    public func uninstallApp(_ id: String, deleteData: Bool, completion: @escaping (String?) -> Void) {
        guard let app = app(id) else { completion("Không tìm thấy ứng dụng."); return }
        MainActor.assumeIsolated {
            if app.isAppRunning || app.isSigningInProgress {
                completion("Ứng dụng đang bận (đang mở hoặc đang ký).")
                return
            }
            coordinator.errorMessage = nil
            Task { @MainActor in
                await self.coordinator.uninstall(app, deletingData: deleteData)
                let error = self.coordinator.errorMessage
                self.coordinator.errorMessage = nil
                completion(error)
            }
        }
    }

    // MARK: Data left behind

    /// Data folders of apps removed with their data kept: those made for `bundleID` that no installed app uses.
    /// Each: ["id": folder name, "name": its name, "path"].
    @objc(leftDataFor:)
    public func leftData(for bundleID: String) -> [[String: Any]] {
        ensureLoaded()
        return MainActor.assumeIsolated {
            let used = Set((model.apps + model.hiddenApps).flatMap { $0.appInfo.containers.map(\.folderName) })
            let fm = FileManager()
            var found: [[String: Any]] = []
            for folder in (try? fm.contentsOfDirectory(atPath: LCPath.dataPath.path)) ?? [] where !used.contains(folder) {
                let url = LCPath.dataPath.appendingPathComponent(folder)
                guard let info = NSDictionary(contentsOf: url.appendingPathComponent("LCContainerInfo.plist")),
                      info["appIdentifier"] as? String == bundleID else { continue }
                found.append(["id": folder, "name": info["name"] as? String ?? folder, "path": url.path])
            }
            return found
        }
    }

    /// Makes the app use a data folder left by an earlier copy (`leftData(for:)`), as its only one. nil = done.
    @objc(attachData:to:)
    public func attachData(_ folder: String, to id: String) -> String? {
        guard let app = app(id) else { return "Không tìm thấy ứng dụng." }
        return MainActor.assumeIsolated {
            guard !folder.isEmpty, !folder.contains("/"), folder != ".", folder != "..",
                  FileManager.default.fileExists(atPath: LCPath.dataPath.appendingPathComponent(folder).path)
            else { return "Không tìm thấy dữ liệu cũ." }
            if app.isAppRunning || app.isSigningInProgress { return "Ứng dụng đang bận (đang mở hoặc đang ký)." }
            let container = LCContainer(folderName: folder, name: folder, isShared: app.appInfo.isShared)
            app.appInfo.containers = [container]
            app.appInfo.dataUUID = folder
            // a fresh model, so what it shows (containers, the one selected) matches the files
            let fresh = LCAppModel(appInfo: app.appInfo, delegate: coordinator)
            if let i = model.apps.firstIndex(where: { $0 === app }) { model.apps[i] = fresh }
            if let i = model.hiddenApps.firstIndex(where: { $0 === app }) { model.hiddenApps[i] = fresh }
            return nil
        }
    }

    // MARK: Certificate

    /// What is stored: ["has": Bool, "fromZeus": Bool, "team": String?, "expires": Date?, "zeusBundled": Bool,
    /// "problem": String?, "appGroup": String, "teamOfApp": String?].
    @objc(certificateSummary)
    public func certificateSummary() -> [String: Any] {
        let defaults = LCUtils.appGroupUserDefault
        var d: [String: Any] = [
            "has": LCUtils.certificateData() != nil && LCSharedUtils.certificatePassword() != nil,
            "fromZeus": defaults.bool(forKey: LCCertificateFromZeusKey),
            "zeusBundled": LCZeusCertificate.isBundled(),
            "appGroup": LCSharedUtils.appGroupID() ?? "",
        ]
        if let team = defaults.string(forKey: LCZeusCertificateTeamIDKey) { d["team"] = team }
        if let date = defaults.object(forKey: LCZeusCertificateExpiresAtKey) as? Date { d["expires"] = date }
        if let problem = defaults.string(forKey: LCZeusCertificateProblemKey) {
            d["problem"] = problem + (defaults.string(forKey: LCZeusCertificateProblemDetailKey).map { " (\($0))" } ?? "")
        }
        if let team = LCSharedUtils.teamIdentifier() { d["teamOfApp"] = team }
        return d
    }

    /// Asks Apple (OCSP, through ZSign) about the stored certificate: status 0 good, 1 revoked, else `error`.
    @objc(checkCertificate:)
    public func checkCertificate(_ completion: @escaping (Int, Date?, String?, String?) -> Void) {
        _ = LCUtils.validateCertificate { status, expires, team, error in
            DispatchQueue.main.async { completion(Int(status), expires, team, error?.loc) }
        }
    }

    /// Signs a test library with the stored certificate and checks iOS loads it, as apps need to open without JIT.
    /// nil = passed.
    @objc(checkSigning:)
    public func checkSigning(_ completion: @escaping (String?) -> Void) {
        guard LCUtils.certificateData() != nil, LCSharedUtils.certificatePassword() != nil else {
            completion("Chưa có chứng chỉ để ký ứng dụng.")
            return
        }
        LCUtils.validateJITLessSetup { success, error in
            DispatchQueue.main.async {
                completion(success ? nil : (error?.localizedDescription.loc ?? "Ký thử không thành công."))
            }
        }
    }

    /// Stores a .p12 (and its password) as the signing certificate, once ZSign opens it and it belongs to the team
    /// that signed this app. nil = stored.
    @objc(importCertificate:password:completion:)
    public func importCertificate(_ data: Data, password: String, completion: @escaping (String?) -> Void) {
        Task { @MainActor in
            guard let team = await ZeusCertificateImport.teamID(of: data, password: password) else {
                completion("Không mở được chứng chỉ: sai mật khẩu hoặc tệp không phải .p12.")
                return
            }
            if let own = LCSharedUtils.teamIdentifier(), own != team {
                completion("Chứng chỉ thuộc team \(team), khác team \(own) đã ký Extension, nên ứng dụng ký bằng nó sẽ không mở được.")
                return
            }
            ZeusCertificateImport.store(data, password: password)
            completion(nil)
        }
    }

    /// Takes in again the certificate Zeus put inside this app, if any. Returns whether it stored one.
    @objc(useZeusCertificate)
    public func useZeusCertificate() -> Bool {
        LCZeusCertificate.importReplacingStoredCertificate()
    }
}
