import SwiftUI

/// The app's menu: Tiện ích and Cài đặt, and the items picked in Cài đặt → Menu between them. Chat and Chi tiêu
/// there open their own menu instead of a tab.
struct MainTabs: View {
    @Environment(AppRouter.self) private var router
    @Environment(AuthStore.self) private var auth
    // @Environment(ChatStore.self) private var chat // CHAT-HIDDEN
    @AppStorage(MenuLayout.key) private var stored = MenuLayout.standard

    var body: some View {
        @Bindable var router = router
        let layout = MenuLayout(stored)
        TabView(selection: $router.tab) {
            ForEach(layout.items) { item in
                Tab(item.title, systemImage: item.symbol, value: item) {
                    screen(item)
                }
                // .badge(item == .chat ? chat.unreadTotal : 0) // CHAT-HIDDEN
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        // Chat and Chi tiêu open their own menu (the tab before stays selected here)
        .onChange(of: router.tab) { old, new in
            guard new.opensMenu else { return }
            router.tab = old.opensMenu ? (layout.items.first { !$0.opensMenu } ?? .settings) : old
            let signedIn = auth.phase == .signedIn
            // CHAT-HIDDEN
            // switch new {
            // case .chat: router.openChat(signedIn: signedIn)
            // default: router.openExpenses(signedIn: signedIn)
            // }
            router.openExpenses(signedIn: signedIn)
        }
        .onChange(of: stored, initial: true) {
            // the tab on screen was taken off the menu: the first one instead
            let now = MenuLayout(stored)
            if !now.shows(router.tab) || router.tab.opensMenu {
                router.tab = now.items.first { !$0.opensMenu } ?? .settings
            }
        }
    }

    @ViewBuilder private func screen(_ item: MenuItem) -> some View {
        switch item {
        case .tools: ToolsScreen()
        case /* CHAT-HIDDEN: .chat, */ .expenses: Color.clear // never shown: the item opens its own menu
        case .rubik: NavigationStack { RubikScreen() }
        case .bankQR: NavigationStack { BankQRScreen(asTab: true) }
        case .tiktok: NavigationStack { DownloadScreen(platform: .tiktok, asTab: true) }
        case .facebook: NavigationStack { DownloadScreen(platform: .facebook, asTab: true) }
        case .settings: SettingsScreen()
        }
    }
}
