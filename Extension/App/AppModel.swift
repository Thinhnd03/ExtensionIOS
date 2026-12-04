import Foundation
import Observation

/// The app's tabs.
enum AppTab: Hashable { case chat, tools, settings, search }

/// Screens pushed in the Chat tab.
enum ChatRoute: Hashable {
    case conversation(String)
    case connections
    case tags
    case plan
}

/// Where the app is: the tab, and what is open in the Chat tab (an alert opens its conversation).
@Observable
final class AppRouter {
    var tab: AppTab = .chat
    var chatPath: [ChatRoute] = []

    func open(conversation id: String) {
        tab = .chat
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
    let router = AppRouter()
    let notifier = Notifier()

    private init() {
        api = APIClient()
        auth = AuthStore(api: api)
        chat = ChatStore(api: api)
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
        router.chatPath = []
        router.tab = .chat
        notifier.setBadge(0)
    }
}
