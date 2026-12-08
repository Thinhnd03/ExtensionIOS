import SwiftUI

/// A feature that needs an account (Chat, Chi tiêu), opened without one: what it is and "Đăng nhập" (the sign-in
/// sheet); once signed in, the feature shows by itself. While the sign-in is renewed at launch: a spinner.
struct SignInPrompt: View {
    let title: LocalizedStringKey
    let symbol: String
    let text: String
    /// A way back to Tiện ích under it (Chi tiêu: its menu has no "Trang chủ" of its own while signed out).
    var showsHome = false
    @Environment(AppRouter.self) private var router
    @Environment(AuthStore.self) private var auth

    var body: some View {
        if auth.phase == .starting {
            ProgressView().controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: Space.xl) {
                EmptyState(
                    title: title, symbol: symbol, text: text,
                    action: EmptyAction(title: "Đăng nhập", symbol: "person.crop.circle") { router.signingIn = true })
                if showsHome {
                    Button("Về trang chủ", systemImage: "house") { router.goHome() }
                        .buttonStyle(.glass)
                        .controlSize(.large)
                        .padding(.bottom, Space.xl)
                }
            }
        }
    }
}
