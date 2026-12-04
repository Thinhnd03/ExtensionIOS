import SwiftUI

@main
struct ExtensionApp: App {
    @State private var app = AppModel.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .environment(app.auth)
                .environment(app.chat)
                .environment(app.router)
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

/// The tab bar: Chat, Tools, Settings, and the search tab (the system's own, on its right).
struct MainTabs: View {
    @Environment(AppRouter.self) private var router
    @Environment(ChatStore.self) private var chat

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab("Chat", systemImage: "bubble.left.and.bubble.right.fill", value: AppTab.chat) {
                InboxScreen()
            }
            .badge(chat.unreadTotal)

            Tab("Tiện ích", systemImage: "square.grid.2x2.fill", value: AppTab.tools) {
                ToolsScreen()
            }

            Tab("Cài đặt", systemImage: "gearshape.fill", value: AppTab.settings) {
                SettingsScreen()
            }

            Tab(value: AppTab.search, role: .search) {
                SearchScreen()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
    }
}
