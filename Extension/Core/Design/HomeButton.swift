import SwiftUI

/// "Trang chủ" at the top left of a feature's own menu (Chi tiêu): back to Tiện ích after a question (it is
/// easy to touch by mistake). On each tab's first screen; screens opened from it have their back button there.
private struct HomeButton: ViewModifier {
    let question: LocalizedStringKey
    @Environment(AppRouter.self) private var router
    @State private var confirm = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Trang chủ", systemImage: "house") { confirm = true }
                }
            }
            .alert(question, isPresented: $confirm) {
                Button("Về trang chủ") { router.goHome() }
                Button("Ở lại", role: .cancel) {}
            }
    }
}

/// "Về trang chủ" under a feature's message (locked, signed out): back to Tiện ích at once.
struct BackHomeButton: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button("Về trang chủ", systemImage: "house") { router.goHome() }
            .buttonStyle(.glass)
            .controlSize(.large)
            .padding(.bottom, Space.xl)
    }
}

extension View {
    /// The way out of a feature's own menu, asking *question* first.
    func homeButton(_ question: LocalizedStringKey) -> some View { modifier(HomeButton(question: question)) }
}
