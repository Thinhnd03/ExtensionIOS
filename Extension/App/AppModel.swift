import Foundation
import Observation

/// Everything shared by the app's screens, made once.
@Observable
final class AppModel {
    static let shared = AppModel()

    let api: APIClient
    let auth: AuthStore
    let chat: ChatStore
    let expenses: ExpenseStore
    /// Trình duyệt's tabs stay while the app runs, also when it is left for Tiện ích.
    let browser = BrowserStore()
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
            notifier.post(c, m, channel: chat.channel(c.channelId)) // not when Chat's alerts are off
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
        router.signedOut()
        notifier.setBadge(0)
    }
}
