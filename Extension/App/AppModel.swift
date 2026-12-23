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
    let salary: SalaryStore
    let router = AppRouter()
    let notifier = Notifier()

    private init() {
        AppAudio.ambient() // silent GIFs in chats never stop another app's music
        ChatWallpaper.removeOldPhoto()
        api = APIClient()
        auth = AuthStore(api: api)
        chat = ChatStore(api: api)
        expenses = ExpenseStore(api: api)
        salary = SalaryStore(api: api)
        // CHAT-HIDDEN: Chat neither connects nor alerts (here, enterForeground, enterBackground)
        // notifier.onOpen = { [router] id in router.open(conversation: id) }
        // chat.onIncoming = { [notifier, chat] c, m in
        //     notifier.post(c, m, channel: chat.channel(c.channelId)) // not when Chat's alerts are off
        // }
        notifier.setBadge(0) // CHAT-HIDDEN: the count left on the app's icon by an older version (take this line out)
    }

    /// The account, and its Chat (once signed in, and each time the app comes back to the foreground).
    func enterForeground() async {
        guard api.hasSignIn, !foregrounding else { return }
        foregrounding = true
        defer { foregrounding = false }
        await auth.start()
        // CHAT-HIDDEN
        // guard auth.phase == .signedIn else { return }
        // await chat.start()
        // notifier.setBadge(chat.unreadTotal)
    }

    private var foregrounding = false

    func enterBackground() {
        // CHAT-HIDDEN
        // chat.pause()
        // notifier.setBadge(chat.unreadTotal)
        // BackgroundRefresh.schedule()
    }

    func signedOut() {
        chat.reset()
        expenses.reset()
        salary.reset()
        router.signedOut()
        notifier.setBadge(0)
    }
}
