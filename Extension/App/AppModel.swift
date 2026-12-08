import Foundation
import Observation

/// Screens pushed in the Chat tab.
enum ChatRoute: Hashable {
    case conversation(String)
    /// The hidden conversations (after Face ID / the passcode).
    case hidden
    case connections
    case tags
    case plan
}

/// Where the app is: the tab, and what is open in the Chat tab (an alert opens its conversation).
@Observable
final class AppRouter {
    var tab: MenuItem = MenuLayout.current.items.first ?? .settings
    var chatPath: [ChatRoute] = []
    /// Chat is not on the menu: an alert opens it over the app instead.
    var chatSheet = false
    /// Chi tiêu cá nhân is open: the app shows its own menu (ExpenseTabs) until "Trang chủ" is tapped. Kept, so the app
    /// opens again where it was left.
    private(set) var expensesOpen = UserDefaults.standard.bool(forKey: AppRouter.expensesKey)
    /// The tab of Chi tiêu's own menu.
    var expensesTab: ExpenseTab = .entry

    private static let expensesKey = "expenses.open"

    /// Chi tiêu shows its money only after Face ID / the passcode: since then, until it is left or the app goes to the
    /// background.
    private(set) var expensesUnlocked = false
    /// Face ID was already asked by itself since the last lock (a cancelled one is not asked again by itself).
    private(set) var expensesAsked = false
    private var unlocking = false

    /// Chi tiêu's own menu, on "Ghi chi", after Face ID / the passcode.
    func openExpenses() {
        Task {
            guard await unlockExpenses() else { return }
            expensesTab = .entry
            setExpensesOpen(true)
        }
    }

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

    /// Back to the app's menu, on Chat (or its first item when Chat is not on it).
    func closeExpenses() {
        let layout = MenuLayout.current
        tab = layout.shows(.chat) ? .chat : (layout.items.first { $0 != .expenses } ?? .settings)
        setExpensesOpen(false)
        lockExpenses()
    }

    /// Signed out: the next sign-in starts on the app's menu.
    func leaveExpenses() {
        setExpensesOpen(false)
        lockExpenses()
    }

    private func setExpensesOpen(_ open: Bool) {
        expensesOpen = open
        UserDefaults.standard.set(open, forKey: Self.expensesKey)
    }

    func open(conversation id: String) {
        setExpensesOpen(false) // an alert tapped while in Chi tiêu: back to the app's menu (locked again)
        lockExpenses()
        if MenuLayout.current.shows(.chat) { tab = .chat } else { chatSheet = true }
        if case .conversation(id)? = chatPath.last { return }
        chatPath = [.conversation(id)]
    }
}

/// Everything shared by the app's screens, made once.
@Observable
final class AppModel {
    static let shared = AppModel()

    let api: APIClient
    let auth: AuthStore
    let chat: ChatStore
    let expenses: ExpenseStore
    let router = AppRouter()
    let notifier = Notifier()

    private init() {
        AppAudio.ambient() // silent GIFs in chats never stop another app's music
        ChatWallpaper.removeOldPhoto()
        api = APIClient()
        auth = AuthStore(api: api)
        chat = ChatStore(api: api)
        expenses = ExpenseStore(api: api)
        notifier.onOpen = { [router] id in router.open(conversation: id) }
        chat.onIncoming = { [notifier, chat] c, m in
            notifier.post(c, m, channel: chat.channel(c.channelId))
        }
    }

    /// The account's Chat (once signed in, and each time the app comes back to the foreground).
    func enterForeground() async {
        guard api.hasSignIn, !foregrounding else { return }
        foregrounding = true
        defer { foregrounding = false }
        await auth.start()
        guard auth.phase == .signedIn else { return }
        await chat.start()
        notifier.setBadge(chat.unreadTotal)
    }

    private var foregrounding = false

    func enterBackground() {
        chat.pause()
        notifier.setBadge(chat.unreadTotal)
        BackgroundRefresh.schedule()
    }

    func signedOut() {
        chat.reset()
        expenses.reset()
        router.chatPath = []
        router.leaveExpenses()
        router.tab = MenuLayout.current.items.first ?? .settings
        notifier.setBadge(0)
    }
}
