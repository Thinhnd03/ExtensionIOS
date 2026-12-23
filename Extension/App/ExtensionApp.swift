import SwiftUI

@main
struct ExtensionApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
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
                .environment(app.expenses)
                .environment(app.salary)
                .environment(app.router)
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.id)) {
            // CHAT-HIDDEN: a refresh asked for by an older version still ends here, and does nothing
            // await BackgroundRefresh.run()
        }
    }
}

/// The app, signed in or not (Chat and Chi tiêu ask for an account themselves): its menu, or Chat's or Chi tiêu's
/// own. Keeps Chat's stream running only in the foreground.
struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(AuthStore.self) private var auth
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var router = app.router
        Group {
            switch router.mode {
            case .main: MainTabs()
            case .chat: ChatScreen()
            case .expenses: ExpenseTabs()
            }
        }
        .transition(.opacity)
        .animation(.smooth, value: router.mode)
        // every screen, like Telegram: what scrolls under the top bar blurs and fades little by little, with no band
        .scrollEdgeEffectStyle(.soft, for: .top)
        .sheet(isPresented: $router.signingIn) { AuthView() }
        .task {
            router.start(signedIn: auth.phase == .signedIn || app.api.hasSignIn)
            // back from an app opened full screen from Ứng dụng IPA (it ended this process): the library again
            if IPAReturnState.isPending {
                router.goHome()
                IPANavigation.shared.path = [.library]
            }
            await app.enterForeground()
        }
        .onChange(of: auth.phase) { old, new in
            if new == .signedOut, old == .signedIn { app.signedOut() }
            if old != .signedIn, new == .signedIn {
                router.signingIn = false
                Task {
                    await app.enterForeground()
                    // await app.notifier.askPermission() // CHAT-HIDDEN: the alerts are Chat's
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
                router.lockAll() // a locked feature asks Face ID again when the app comes back
            default:
                break
            }
        }
        .onOpenURL { url in
            // CHAT-HIDDEN: vtkext://open?conversation=<id> (and Facebook's answer, read by the connection screen itself)
            // let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            // if url.host() == "open", let id = items.first(where: { $0.name == "conversation" })?.value {
            //     router.open(conversation: id)
            // }
            // vtkext://ipa-renew?result=…: Shortcuts answering "Gia hạn toàn bộ"
            if url.host() == "ipa-renew" {
                Task { await IPARenewal.shared.handleCallback(url) }
            }
        }
    }
}
