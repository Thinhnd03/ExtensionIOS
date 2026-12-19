import SwiftUI

/// The tabs of Chi tiêu's own menu.
nonisolated enum ExpenseTab: Hashable, Sendable {
    case entry, history, report, cycles, extended
}

/// Chi tiêu cá nhân as an app of its own: its menu (Ghi chi, Khoản chi, Báo cáo, Chu kỳ, and Mở rộng: Quản lý lương,
/// its amounts shown after Face ID); "Trang chủ" at the top left of each tab goes back to Tiện ích. Needs an account (else
/// its sign-in); locked in Cài đặt → Khoá chức năng, it shows only after Face ID / the passcode.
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
                        NavigationStack { QuickEntryScreen().homeButton("Thoát Chi tiêu?") }
                    }
                    Tab("Khoản chi", systemImage: "list.bullet", value: ExpenseTab.history) {
                        NavigationStack { ExpenseHistoryScreen().homeButton("Thoát Chi tiêu?") }
                    }
                    Tab("Báo cáo", systemImage: "chart.pie.fill", value: ExpenseTab.report) {
                        NavigationStack { ExpenseReportScreen().homeButton("Thoát Chi tiêu?") }
                    }
                    Tab("Chu kỳ", systemImage: "calendar", value: ExpenseTab.cycles) {
                        NavigationStack { CyclesScreen().homeButton("Thoát Chi tiêu?") }
                    }
                    Tab("Mở rộng", systemImage: "lock.rectangle.stack", value: ExpenseTab.extended) {
                        ExtendedTab()
                    }
                }
                .tabBarMinimizeBehavior(.onScrollDown)
            }
        }
    }
}
