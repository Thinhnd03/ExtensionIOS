import Foundation
import Security
import UIKit
import UserNotifications

/// How ExtensionIOS itself is signed, read from its own embedded.mobileprovision (what Zeus installed): the date the
/// profile ends (the app stops opening then), the certificate that signed it, the team. Nothing is guessed: what
/// cannot be read stays nil ("Chưa xác định").
nonisolated struct IPAHostSigning: Equatable, Sendable {
    var hasProfile = false
    var profileName: String?
    var created: Date?
    var expires: Date?
    var teamName: String?
    var teamID: String?
    var certificateName: String?
    var certificateExpires: Date?
    var appGroups: [String] = []
    var keychainGroupCount = 0
    var getTaskAllow = false

    /// Reads this app's profile (nil fields when it has none, like a simulator build).
    static func current() -> IPAHostSigning {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return IPAHostSigning() }
        return parse(profile: data)
    }

    /// The plist inside a .mobileprovision (a CMS envelope around an XML plist).
    static func parse(profile data: Data) -> IPAHostSigning {
        var result = IPAHostSigning()
        guard let start = data.range(of: Data("<?xml".utf8)), let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound ..< data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: data.subdata(in: start.lowerBound ..< end.upperBound), format: nil) as? [String: Any]
        else { return result }
        result.hasProfile = true
        result.profileName = plist["Name"] as? String
        result.created = plist["CreationDate"] as? Date
        result.expires = plist["ExpirationDate"] as? Date
        result.teamName = plist["TeamName"] as? String
        result.teamID = (plist["TeamIdentifier"] as? [String])?.first
        if let entitlements = plist["Entitlements"] as? [String: Any] {
            result.appGroups = entitlements["com.apple.security.application-groups"] as? [String] ?? []
            result.keychainGroupCount = (entitlements["keychain-access-groups"] as? [String])?.count ?? 0
            result.getTaskAllow = entitlements["get-task-allow"] as? Bool ?? false
        }
        // the developer certificates the profile allows: the one that ends first is what limits signing
        let certificates = (plist["DeveloperCertificates"] as? [Data] ?? []).compactMap { der -> (String?, Date)? in
            guard let notAfter = DER.notAfter(der) else { return nil }
            let name = SecCertificateCreateWithData(nil, der as CFData).flatMap { SecCertificateCopySubjectSummary($0) as String? }
            return (name, notAfter)
        }
        if let first = certificates.min(by: { $0.1 < $1.1 }) {
            result.certificateName = first.0
            result.certificateExpires = first.1
        }
        return result
    }
}

/// Just enough DER to read an X.509 certificate's "not after" date.
nonisolated enum DER {
    /// tbsCertificate → validity → notAfter (UTCTime or GeneralizedTime).
    static func notAfter(_ der: Data) -> Date? {
        let bytes = [UInt8](der)
        guard let certificate = element(bytes, 0), certificate.tag == 0x30,
              let tbs = element(bytes, certificate.content), tbs.tag == 0x30 else { return nil }
        var p = tbs.content
        // [0] version (optional), serial, signature algorithm, issuer, validity
        guard var item = element(bytes, p) else { return nil }
        if item.tag == 0xA0 { p = item.end; guard let next = element(bytes, p) else { return nil }; item = next }
        for _ in 0..<3 { // serial, signature, issuer
            p = item.end
            guard let next = element(bytes, p) else { return nil }
            item = next
        }
        guard item.tag == 0x30, let notBefore = element(bytes, item.content), let notAfter = element(bytes, notBefore.end) else { return nil }
        return time(bytes, notAfter)
    }

    private struct Element { var tag: UInt8; var content: Int; var end: Int }

    private static func element(_ b: [UInt8], _ i: Int) -> Element? {
        guard i + 2 <= b.count else { return nil }
        var length = Int(b[i + 1]), p = i + 2
        if length & 0x80 != 0 {
            let n = length & 0x7F
            guard n > 0, n <= 4, p + n <= b.count else { return nil }
            length = b[p ..< p + n].reduce(0) { $0 << 8 | Int($1) }
            p += n
        }
        guard p + length <= b.count else { return nil }
        return Element(tag: b[i], content: p, end: p + length)
    }

    private static func time(_ b: [UInt8], _ e: Element) -> Date? {
        guard let text = String(bytes: b[e.content ..< e.end], encoding: .ascii) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = e.tag == 0x17 ? "yyMMddHHmmss'Z'" : "yyyyMMddHHmmss'Z'"
        return formatter.date(from: text)
    }
}

/// "Gia hạn toàn bộ": Zeus renews ExtensionIOS (and every other app it manages) when the person runs their own
/// Shortcut with Zeus's "Refresh All Apps" action; nothing here talks to Zeus otherwise. Opening the Shortcut proves
/// nothing, so the profile is read again when the app comes back, and only a later profile counts as renewed.
@Observable
final class IPARenewal {
    static let shared = IPARenewal()

    private(set) var signing = IPAHostSigning.current()
    /// What happened to the last renewal asked for, shown until the person closes it.
    var outcome: Outcome?

    enum Outcome: Equatable {
        case renewed(Date?)
        case unconfirmed
        case cancelled
        case failed(String)
    }

    var shortcutName: String {
        didSet { UserDefaults.standard.set(shortcutName, forKey: Self.shortcutKey) }
    }
    /// A local notification 24 hours before the profile ends.
    private(set) var remind: Bool

    static let shortcutKey = "ipa.shortcut"
    static let remindKey = "ipa.remind"
    static let remindedForKey = "ipa.remindedFor"
    static let pendingKey = "ipa.renewPending"
    static let defaultShortcut = "Gia hạn Zeus"
    static let reminderID = "ipa.renew.reminder"

    init() {
        let defaults = UserDefaults.standard
        shortcutName = defaults.string(forKey: Self.shortcutKey) ?? Self.defaultShortcut
        remind = defaults.bool(forKey: Self.remindKey)
    }

    // MARK: expiry

    /// Less than 48 hours left (or already past).
    var isExpiringSoon: Bool {
        guard let expires = signing.expires else { return false }
        return expires.timeIntervalSinceNow < 48 * 3600
    }

    /// Reads the profile again (the app comes to the foreground or starts), settles a renewal waiting for an answer,
    /// and moves the reminder when the date changed.
    func refresh() async {
        let old = signing
        signing = IPAHostSigning.current()
        if let pending = Pending.load() {
            if Self.isLater(signing, than: pending) {
                outcome = .renewed(signing.expires)
                Pending.clear()
            } else if pending.answered || pending.startedAt < Date.now.addingTimeInterval(-600) {
                // the Shortcut said it ran (or it has been a while) and the profile is the same
                outcome = .unconfirmed
                Pending.clear()
            }
        }
        if old.expires != signing.expires || UserDefaults.standard.object(forKey: Self.remindedForKey) as? Date != signing.expires {
            await scheduleReminder()
        }
    }

    private static func isLater(_ now: IPAHostSigning, than pending: Pending) -> Bool {
        if let expires = now.expires, let before = pending.expires, expires > before { return true }
        if let created = now.created, let before = pending.created, created > before { return true }
        return false
    }

    // MARK: Shortcut

    /// shortcuts://x-callback-url/run-shortcut?name=…, answering to vtkext://ipa-renew?result=… (Apple's documented
    /// Shortcuts URL; nothing about Zeus is guessed). Nothing secret goes in it.
    func shortcutURL() -> URL? {
        let name = shortcutName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "x-callback-url"
        components.path = "/run-shortcut"
        components.queryItems = [
            URLQueryItem(name: "name", value: name),
            URLQueryItem(name: "x-success", value: "vtkext://ipa-renew?result=success"),
            URLQueryItem(name: "x-cancel", value: "vtkext://ipa-renew?result=cancel"),
            URLQueryItem(name: "x-error", value: "vtkext://ipa-renew?result=error"),
        ]
        return components.url
    }

    /// Runs the Shortcut, remembering what the profile was before leaving. false when Shortcuts cannot be opened.
    func runShortcut() async -> Bool {
        guard let url = shortcutURL() else { return false }
        Pending(startedAt: .now, expires: signing.expires, created: signing.created, answered: false).save()
        outcome = nil
        let opened = await UIApplication.shared.open(url)
        if !opened {
            Pending.clear()
            outcome = .failed(String(localized: "Không mở được Phím tắt."))
        }
        return opened
    }

    /// vtkext://ipa-renew?result=success|cancel|error&errorMessage=…, from Shortcuts.
    func handleCallback(_ url: URL) async {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let result = items.first { $0.name == "result" }?.value
        switch result {
        case "cancel":
            Pending.clear()
            outcome = .cancelled
        case "error":
            Pending.clear()
            let message = items.first { $0.name == "errorMessage" }?.value
            outcome = .failed(message.map { String(localized: "Phím tắt báo lỗi: \($0)") } ?? String(localized: "Phím tắt báo lỗi."))
        default:
            if var pending = Pending.load() {
                pending.answered = true
                pending.save()
            }
            await refresh()
            if case .unconfirmed? = outcome {} else if Pending.load() != nil { outcome = .unconfirmed; Pending.clear() }
        }
    }

    /// Zeus's own URL scheme ("zeus", which zContainer itself opens for JIT), when this iPhone has Zeus.
    var canOpenZeus: Bool {
        URL(string: "zeus://").map { UIApplication.shared.canOpenURL($0) } ?? false
    }

    func openZeus() async {
        guard let url = URL(string: "zeus://") else { return }
        _ = await UIApplication.shared.open(url)
    }

    // MARK: reminder

    /// Turns the reminder on (asking for notifications first; false when not allowed) or off.
    func setRemind(_ on: Bool) async -> Bool {
        if on {
            let center = UNUserNotificationCenter.current()
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            guard granted else { return false }
        }
        remind = on
        UserDefaults.standard.set(on, forKey: Self.remindKey)
        await scheduleReminder()
        return true
    }

    /// One reminder, 24 hours before the profile ends, replacing any earlier one.
    private func scheduleReminder() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.reminderID])
        UserDefaults.standard.set(signing.expires, forKey: Self.remindedForKey)
        guard remind, let expires = signing.expires else { return }
        let at = expires.addingTimeInterval(-24 * 3600)
        guard at > .now else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Extension sắp hết hạn")
        content.body = String(localized: "Còn 24 giờ. Mở Extension → Tiện ích → Ứng dụng IPA → Gia hạn toàn bộ.")
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at)
        let request = UNNotificationRequest(identifier: Self.reminderID, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        try? await center.add(request)
    }

    /// A renewal asked for and not settled yet, kept across the app being replaced by Zeus.
    struct Pending: Codable {
        var startedAt: Date
        var expires: Date?
        var created: Date?
        var answered: Bool

        static func load() -> Pending? {
            UserDefaults.standard.data(forKey: IPARenewal.pendingKey).flatMap { try? JSONDecoder().decode(Pending.self, from: $0) }
        }

        func save() {
            if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: IPARenewal.pendingKey) }
        }

        static func clear() { UserDefaults.standard.removeObject(forKey: IPARenewal.pendingKey) }
    }
}

/// "Kiểm tra và ký lại app cần thiết": every installed app in turn (filters ignored): skips those iOS accepts, holds
/// those busy, signs the others and checks the result. One failure does not stop the rest.
@Observable
final class IPAResignRun: Identifiable {
    enum Result: Equatable {
        case valid, signed, busy, failed(String), skipped(String)
    }

    private(set) var running = false
    private(set) var current: String?
    private(set) var done = 0
    private(set) var total = 0
    private(set) var results: [String: Result] = [:]
    private(set) var names: [String: String] = [:]

    var signed: [String] { results.filter { $0.value == .signed }.map(\.key) }
    var valid: [String] { results.filter { $0.value == .valid }.map(\.key) }
    var busy: [String] { results.filter { $0.value == .busy }.map(\.key) }
    var failed: [(String, String)] {
        results.compactMap { key, value -> (String, String)? in
            switch value {
            case .failed(let why), .skipped(let why): (key, why)
            default: nil
            }
        }
    }

    func run(_ library: IPALibrary, only ids: [String]? = nil) async {
        guard !running else { return }
        running = true
        defer {
            running = false
            current = nil
        }
        await library.reload()
        let apps = library.apps.filter { ids?.contains($0.id) ?? true }
        total = apps.count
        done = 0
        if ids == nil { results = [:] }
        for app in apps {
            names[app.id] = library.name(of: app)
            current = app.id
            results[app.id] = await check(app, library)
            done += 1
        }
        await library.reload()
    }

    private func check(_ app: IPAInstalledApp, _ library: IPALibrary) async -> Result {
        if app.running || app.signing { return .busy }
        if let problem = app.executableProblem { return .skipped(problem) }
        switch await library.runtime.signatureState(of: app.id) {
        case .valid: return .valid
        case .notSigned: return .skipped(String(localized: "Ứng dụng không dùng chữ ký (32-bit hoặc đặt không ký)."))
        case .noCertificate: return .failed(String(localized: "Chưa có chứng chỉ để ký."))
        case .unknown: return .failed(String(localized: "Không đọc được chữ ký."))
        case .needsSigning:
            let outcome = await library.exclusive("sign") { () async -> String? in
                await library.runtime.resign(app.id, progress: { _ in })
            }
            guard let outcome else { return .busy }
            if let error = outcome { return .failed(error) }
            // the signer may return early while the app runs: check what iOS thinks now
            return await library.runtime.signatureState(of: app.id) == .valid ? .signed : .failed(String(localized: "Đã ký nhưng iOS chưa chấp nhận chữ ký."))
        }
    }
}
