import SwiftUI

@main
struct ExtensionApp: App {
    @State private var app = AppModel.shared
    @AppStorage(AppTheme.key) private var theme = AppTheme.system
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system

    var body: some Scene {
        WindowGroup {
            RootView()
                // Cài đặt → Giao diện: light / dark / the iPhone's, and the app's own language
                .preferredColorScheme(theme.scheme)
                .environment(\.locale, language.locale)
                .id(language) // texts made in code (Bundle.app) are made again in the new language
                .environment(app)
                .environment(app.auth)
                .environment(app.chat)
                .environment(app.router)
                .environment(app.messenger)
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.id)) {
            await BackgroundRefresh.run()
        }
    }
}

/// Sign-in, or the app; keeps Chat's stream running only in the foreground.
struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(AuthStore.self) private var auth
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            switch auth.phase {
            case .starting:
                ProgressView().controlSize(.large)
            case .signedOut:
                AuthView()
                    .transition(.opacity)
            case .signedIn:
                MainTabs()
                    .transition(.opacity)
            }
        }
        .animation(.smooth, value: auth.phase)
        // every screen, like Telegram: what scrolls under the top bar blurs and fades little by little, with no band
        .scrollEdgeEffectStyle(.soft, for: .top)
        .task { await app.enterForeground() }
        .onChange(of: auth.phase) { old, new in
            if new == .signedOut { app.signedOut() }
            if old != .signedIn, new == .signedIn {
                Task {
                    await app.enterForeground()
                    await app.notifier.askPermission()
                }
            }
        }
        .onChange(of: phase) { _, now in
            switch now {
            case .active:
                BackgroundRefresh.markSeen()
                Task { await app.enterForeground() }
            case .background:
                BackgroundRefresh.markSeen()
                app.enterBackground()
            default:
                break
            }
        }
        .onOpenURL { url in
            // vtkext://open?conversation=<id> (and Facebook's answer, read by the connection screen itself)
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            if url.host() == "open", let id = items.first(where: { $0.name == "conversation" })?.value {
                app.router.open(conversation: id)
            }
        }
    }
}

/// The tab bar: the items picked in Cài đặt → Menu, in their order, Settings always last.
struct MainTabs: View {
    @Environment(AppRouter.self) private var router
    @Environment(ChatStore.self) private var chat
    @Environment(MessengerWeb.self) private var messenger
    @AppStorage(MenuLayout.key) private var stored = MenuLayout.standard

    var body: some View {
        @Bindable var router = router
        let layout = MenuLayout(stored)
        TabView(selection: $router.tab) {
            ForEach(layout.items) { item in
                Tab(item.title, systemImage: item.symbol, value: item) {
                    screen(item)
                }
                .badge(badge(item))
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .task {
            MenuLayout.addMessengerOnce()
            // Messenger used before: its page loads now, for the number of unread chats on the menu
            if MenuLayout.current.shows(.messenger) { messenger.warmUp() }
        }
        .sheet(isPresented: $router.chatSheet) { InboxScreen().scrollEdgeEffectStyle(.soft, for: .top) }
        .onChange(of: stored, initial: true) {
            // the tab on screen was taken off the menu: the first one instead
            let now = MenuLayout(stored)
            if !now.shows(router.tab) { router.tab = now.items.first ?? .settings }
        }
    }

    private func badge(_ item: MenuItem) -> Int {
        switch item {
        case .chat: chat.unreadTotal
        case .messenger: messenger.unread
        default: 0
        }
    }

    @ViewBuilder private func screen(_ item: MenuItem) -> some View {
        switch item {
        case .chat: InboxScreen()
        case .messenger: MessengerScreen()
        case .tools: ToolsScreen()
        case .tiktok: NavigationStack { DownloadScreen(platform: .tiktok, asTab: true) }
        case .facebook: NavigationStack { DownloadScreen(platform: .facebook, asTab: true) }
        case .settings: SettingsScreen()
        }
    }
}
