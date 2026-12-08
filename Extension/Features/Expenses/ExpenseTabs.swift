import SwiftUI

/// The tabs of Chi tiêu's own menu.
nonisolated enum ExpenseTab: Hashable, Sendable {
    case entry, history, report, cycles
}

/// "Trang chủ" at the top left of each tab's first screen (screens opened from it have their back button there),
/// back to Tiện ích after a question (it is easy to touch by mistake).
private struct ExpenseHomeButton: ViewModifier {
    @Environment(AppRouter.self) private var router
    @State private var confirm = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Trang chủ", systemImage: "house") { confirm = true }
                }
            }
            .alert("Thoát Chi tiêu?", isPresented: $confirm) {
                Button("Về trang chủ") { router.goHome() }
                Button("Ở lại", role: .cancel) {}
            }
    }
}

extension View {
    /// The way out of Chi tiêu, on a tab's first screen.
    func expenseHomeButton() -> some View { modifier(ExpenseHomeButton()) }
}

/// Chi tiêu cá nhân as an app of its own: its menu (Ghi chi, Khoản chi, Báo cáo, Chu kỳ); "Trang chủ" at the top
/// left of each tab goes back to Tiện ích. Needs an account (else its sign-in); locked in Cài đặt → Khoá chức năng,
/// it shows only after Face ID / the passcode.
struct ExpenseTabs: View {
    @Environment(AppRouter.self) private var router
    @Environment(AuthStore.self) private var auth

    var body: some View {
        @Bindable var router = router
        if auth.phase != .signedIn {
            SignInPrompt(
                title: "Chi tiêu cá nhân", symbol: "chart.pie",
                text: String(localized: "Đăng nhập để ghi chi tiêu theo chu kỳ, lưu theo tài khoản.", bundle: .app),
                showsHome: true)
        } else {
            FeatureLockGate(feature: .expenses) {
                TabView(selection: $router.expensesTab) {
                    Tab("Ghi chi", systemImage: "square.and.pencil", value: ExpenseTab.entry) {
                        NavigationStack { QuickEntryScreen().expenseHomeButton() }
                    }
                    Tab("Khoản chi", systemImage: "list.bullet", value: ExpenseTab.history) {
                        NavigationStack { ExpenseHistoryScreen().expenseHomeButton() }
                    }
                    Tab("Báo cáo", systemImage: "chart.pie.fill", value: ExpenseTab.report) {
                        NavigationStack { ExpenseReportScreen().expenseHomeButton() }
                    }
                    Tab("Chu kỳ", systemImage: "calendar", value: ExpenseTab.cycles) {
                        NavigationStack { CyclesScreen().expenseHomeButton() }
                    }
                }
                .tabBarMinimizeBehavior(.onScrollDown)
            }
        }
    }
}
