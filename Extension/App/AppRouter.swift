import Foundation
import Observation

/// What the app shows: its menu (Tiện ích, Cài đặt and the items picked), or one of the features that have a menu of
/// their own (Chat, Chi tiêu cá nhân, Trình duyệt), apart from the rest until "Trang chủ" takes the app back to
/// Tiện ích.
nonisolated enum AppMode: Hashable, Sendable {
    case main, chat, expenses, browser

    /// Chat and Chi tiêu keep their data on the account (without one: their sign-in); Trình duyệt does not.
    var needsAccount: Bool { self == .chat || self == .expenses }
}

/// The page the app opens on (Cài đặt → Trang mặc định). "Trang chủ" in Chat and Chi tiêu always goes to Tiện ích.
nonisolated enum StartPage: String, CaseIterable, Identifiable, Sendable {
    case tools, chat, expenses, browser

    static let key = "app.startPage"
    var id: String { rawValue }
    static var current: StartPage { StartPage(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .tools }
}

/// Where the app is: its mode, the tab of each menu, what is open in Chat (an alert opens its conversation), the
/// sign-in sheet, the features' locks (Cài đặt → Khoá chức năng).
@Observable
final class AppRouter {
    private(set) var mode: AppMode = .main
    var tab: MenuItem = MenuLayout.current.items.first { !$0.opensMenu } ?? .settings
    var chatPath: [ChatRoute] = []
    /// The tab of Chi tiêu's own menu.
    var expensesTab: ExpenseTab = .entry
    /// The sign-in sheet (Chat and Chi tiêu need an account; Tiện ích's other tools do not).
    var signingIn = false
    private var started = false

    /// At launch, once: the page picked in Cài đặt (Chat and Chi tiêu only with an account; a locked one asks Face ID
    /// on its own screen).
    func start(signedIn: Bool) {
        guard !started else { return }
        started = true
        switch StartPage.current {
        case .tools: goTools()
        case .chat: if signedIn { mode = .chat } else { goTools() }
        case .expenses:
            if signedIn {
                expensesTab = .entry
                mode = .expenses
            } else {
                goTools()
            }
        case .browser: mode = .browser
        }
    }

    /// Chat's own menu (locked: after Face ID / the passcode).
    func openChat(signedIn: Bool) {
        enter(.chat, signedIn: signedIn)
    }

    /// Chi tiêu's own menu, on "Ghi chi" (locked: after Face ID / the passcode).
    func openExpenses(signedIn: Bool) {
        enter(.expenses, signedIn: signedIn)
    }

    /// Trình duyệt's own menu (locked: after Face ID / the passcode).
    func openBrowser() {
        enter(.browser, signedIn: false)
    }

    /// A feature's own menu. Locked (and with an account when it needs one; without, its sign-in shows at once):
    /// Face ID first, and nothing changes when it is cancelled.
    private func enter(_ next: AppMode, signedIn: Bool) {
        guard signedIn || !next.needsAccount, let feature = next.lock, isLocked(feature) else {
            show(next)
            return
        }
        Task {
            guard await unlock(feature) else { return }
            show(next)
        }
    }

    /// A feature's own menu on screen; every other feature locked again.
    private func show(_ next: AppMode) {
        if next == .expenses { expensesTab = .entry }
        let keep: Set<LockedFeature> = next.lock.map { [$0] } ?? []
        unlocked.formIntersection(keep)
        askedFor.formIntersection(keep)
        mode = next
    }

    /// "Trang chủ": the app's menu, on Tiện ích.
    func goHome() {
        lockAll()
        goTools()
        mode = .main
    }

    /// Tiện ích (or the first item of the menu, when it was taken off it).
    private func goTools() {
        let layout = MenuLayout.current
        tab = layout.shows(.tools) ? .tools : (layout.items.first { !$0.opensMenu } ?? .settings)
    }

    /// A tapped alert: Chat, on that conversation (locked: its lock asks Face ID first).
    func open(conversation id: String) {
        if mode != .chat { show(.chat) }
        if case .conversation(id)? = chatPath.last { return }
        chatPath = [.conversation(id)]
    }

    /// Signed out: nothing of the account stays open.
    func signedOut() {
        chatPath = []
        goHome()
    }

    // ---- the features' locks ----

    /// The features opened with Face ID / the passcode: since then, until they are left or the app goes to the
    /// background.
    private var unlocked: Set<LockedFeature> = []
    /// Face ID was already asked by itself since the last lock (a cancelled one is not asked again by itself).
    private var askedFor: Set<LockedFeature> = []
    private var unlocking = false

    /// The feature's switch is on and Face ID has not said yes yet.
    func isLocked(_ feature: LockedFeature) -> Bool { feature.isOn && !unlocked.contains(feature) }

    func asked(_ feature: LockedFeature) -> Bool { askedFor.contains(feature) }

    /// Face ID / the passcode (once at a time); true when the feature may show.
    @discardableResult
    func unlock(_ feature: LockedFeature) async -> Bool {
        guard isLocked(feature) else { return true }
        guard !unlocking else { return false }
        unlocking = true
        defer { unlocking = false }
        askedFor.insert(feature)
        let ok = await DeviceLock.unlock(reason: feature.reason)
        if ok { unlocked.insert(feature) }
        return ok
    }

    /// Every feature locked again (the app went to the background, or back to the app's menu).
    func lockAll() {
        unlocked = []
        askedFor = []
    }
}

extension AppMode {
    /// The lock of the feature shown (none for the app's menu).
    nonisolated var lock: LockedFeature? {
        switch self {
        case .main: nil
        case .chat: .chat
        case .expenses: .expenses
        case .browser: .browser
        }
    }
}
