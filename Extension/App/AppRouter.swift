import Foundation
import Observation

/// What the app shows: its menu (Tiện ích, Cài đặt and the items picked), or one of the features that have a menu of
/// their own (Chat, Chi tiêu cá nhân), apart from the rest until "Trang chủ" takes the app back to Tiện ích.
nonisolated enum AppMode: Hashable, Sendable {
    case main, chat, expenses
}

/// The page the app opens on (Cài đặt → Trang mặc định). "Trang chủ" in Chat and Chi tiêu always goes to Tiện ích.
nonisolated enum StartPage: String, CaseIterable, Identifiable, Sendable {
    case tools, chat, expenses

    static let key = "app.startPage"
    var id: String { rawValue }
    static var current: StartPage { StartPage(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .tools }
}

/// Where the app is: its mode, the tab of each menu, what is open in Chat (an alert opens its conversation), the
/// sign-in sheet, Chi tiêu's lock.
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

    /// At launch, once: the page picked in Cài đặt (Chat and Chi tiêu only with an account; Chi tiêu asks Face ID).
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
        }
    }

    /// Chat's own menu.
    func openChat() {
        lockExpenses()
        mode = .chat
    }

    /// Chi tiêu's own menu, on "Ghi chi": after Face ID / the passcode (without an account: its sign-in at once).
    func openExpenses(signedIn: Bool) {
        guard signedIn else {
            expensesTab = .entry
            mode = .expenses
            return
        }
        Task {
            guard await unlockExpenses() else { return }
            expensesTab = .entry
            mode = .expenses
        }
    }

    /// "Trang chủ": the app's menu, on Tiện ích.
    func goHome() {
        lockExpenses()
        goTools()
        mode = .main
    }

    /// Tiện ích (or the first item of the menu, when it was taken off it).
    private func goTools() {
        let layout = MenuLayout.current
        tab = layout.shows(.tools) ? .tools : (layout.items.first { !$0.opensMenu } ?? .settings)
    }

    /// A tapped alert: Chat, on that conversation.
    func open(conversation id: String) {
        openChat()
        if case .conversation(id)? = chatPath.last { return }
        chatPath = [.conversation(id)]
    }

    /// Signed out: nothing of the account stays open.
    func signedOut() {
        chatPath = []
        goHome()
    }

    // ---- Chi tiêu's lock ----

    /// Chi tiêu shows its money only after Face ID / the passcode: since then, until it is left or the app goes to the
    /// background.
    private(set) var expensesUnlocked = false
    /// Face ID was already asked by itself since the last lock (a cancelled one is not asked again by itself).
    private(set) var expensesAsked = false
    private var unlocking = false

    /// Face ID / the passcode (once at a time); true when Chi tiêu may show.
    @discardableResult
    func unlockExpenses() async -> Bool {
        if expensesUnlocked { return true }
        guard !unlocking else { return false }
        unlocking = true
        defer { unlocking = false }
        expensesAsked = true
        let ok = await DeviceLock.unlock(reason: String(localized: "Mở Chi tiêu cá nhân", bundle: .app))
        if ok { expensesUnlocked = true }
        return ok
    }

    /// Locked again (the app went to the background, or Chi tiêu was left).
    func lockExpenses() {
        expensesUnlocked = false
        expensesAsked = false
    }
}
