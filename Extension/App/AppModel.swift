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

    func open(conversation id: String) {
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
    let router = AppRouter()
    let notifier = Notifier()
    /// Messenger (personal accounts), Facebook's web app kept for the whole app.
    let messenger = MessengerWeb()

    private init() {
        AppAudio.ambient() // silent GIFs in chats never stop another app's music
        ChatWallpaper.removeOldPhoto()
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
        // whoever signs in next does not find this person's Messenger signed in
        Task { await messenger.signOut() }
        router.chatPath = []
        router.tab = MenuLayout.current.items.first ?? .settings
        notifier.setBadge(0)
    }
}
