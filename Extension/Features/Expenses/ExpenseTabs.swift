import SwiftUI

/// The tabs of Chi tiêu's own menu.
nonisolated enum ExpenseTab: Hashable, Sendable {
    case entry, history, report, cycles
}

/// "Trang chủ" at the top left of each tab's first screen (screens opened from it have their back button there),
/// back to Tiện ích, as Chat's: a tap asks first; held for half a second, the phone taps once and it leaves at once.
private struct ExpenseHomeButton: ViewModifier {
    @Environment(AppRouter.self) private var router
    @State private var confirm = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Trang chủ", systemImage: "house") { confirm = true }
                        .simultaneousGesture(
                            LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                                Haptics.leave()
                                router.goHome()
                            })
                }
            }
            .alert("Thoát Chi tiêu?", isPresented: $confirm) {
                Button("Về trang chủ") { router.goHome() }
                Button("Ở lại", role: .cancel) {}
            } message: {
                Text("Nhấn giữ Trang chủ để thoát ngay, không cần hỏi.")
            }
    }
}

extension View {
    /// The way out of Chi tiêu, on a tab's first screen.
    func expenseHomeButton() -> some View { modifier(ExpenseHomeButton()) }
}

/// Chi tiêu cá nhân as an app of its own: its menu (Ghi chi, Khoản chi, Báo cáo, Chu kỳ); "Trang chủ" at the top
/// left of each tab goes back to Tiện ích. Needs an account (else its sign-in), and shows only after Face ID / the
/// passcode (again after the app was in the background).
struct ExpenseTabs: View {
    @Environment(AppRouter.self) private var router
    @Environment(AuthStore.self) private var auth
    @Environment(ExpenseStore.self) private var store
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var router = router
        Group {
            if auth.phase != .signedIn {
                SignInPrompt(
                    title: "Chi tiêu cá nhân", symbol: "chart.pie",
                    text: String(localized: "Đăng nhập để ghi chi tiêu theo chu kỳ, lưu theo tài khoản.", bundle: .app),
                    showsHome: true)
            } else if router.expensesUnlocked {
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
                .transition(.opacity)
            } else {
                ExpenseLock()
                    .transition(.opacity)
            }
        }
        .animation(.smooth, value: router.expensesUnlocked)
        // the app came back (or opened on Chi tiêu), or just signed in: Face ID by itself, once
        .onChange(of: phase, initial: true) { askFaceID() }
        .onChange(of: auth.phase) { askFaceID() }
    }

    private func askFaceID() {
        if phase == .active, auth.phase == .signedIn, !router.expensesUnlocked, !router.expensesAsked {
            Task { await router.unlockExpenses() }
        }
    }
}

/// Chi tiêu locked: Face ID / the passcode to open it, or back to the app's menu.
private struct ExpenseLock: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(spacing: Space.xl) {
            EmptyState(
                title: "Chi tiêu cá nhân", symbol: "lock.fill",
                text: String(localized: "Xác thực bằng Face ID hoặc mật mã để mở.", bundle: .app),
                action: EmptyAction(title: "Mở khoá", symbol: "faceid") {
                    Task { await router.unlockExpenses() }
                })
            Button("Về trang chủ", systemImage: "house") { router.goHome() }
                .buttonStyle(.glass)
                .controlSize(.large)
                .padding(.bottom, Space.xl)
        }
    }
}
