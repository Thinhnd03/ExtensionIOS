import SwiftUI

/// The features that can ask Face ID / the passcode before they show (Cài đặt → Khoá chức năng), each on its own,
/// off until turned on. A new feature to lock is one more case here.
nonisolated enum LockedFeature: String, CaseIterable, Identifiable, Sendable {
    case chat, expenses, browser

    var id: String { rawValue }
    /// Its switch in UserDefaults (true: locked).
    var key: String { "lock." + rawValue }
    var isOn: Bool { UserDefaults.standard.bool(forKey: key) }

    var title: LocalizedStringKey {
        switch self {
        case .chat: "Chat"
        case .expenses: "Chi tiêu cá nhân"
        case .browser: "Trình duyệt"
        }
    }

    var symbol: String {
        switch self {
        case .chat: "bubble.left.and.bubble.right.fill"
        case .expenses: "chart.pie.fill"
        case .browser: "globe"
        }
    }

    var color: Color {
        switch self {
        case .chat: .green
        case .expenses: .orange
        case .browser: .cyan
        }
    }

    /// What Face ID's panel says.
    var reason: String {
        switch self {
        case .chat: String(localized: "Mở Chat", bundle: .app)
        case .expenses: String(localized: "Mở Chi tiêu cá nhân", bundle: .app)
        case .browser: String(localized: "Mở Trình duyệt", bundle: .app)
        }
    }
}

/// A locked feature's screens show only once Face ID / the passcode said yes (asked by itself once each time the
/// feature opens or the app comes back); until then its lock, with a way back to Tiện ích.
struct FeatureLockGate<Content: View>: View {
    let feature: LockedFeature
    @ViewBuilder let content: () -> Content
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if router.isLocked(feature) {
                FeatureLockScreen(feature: feature)
                    .transition(.opacity)
            } else {
                content()
                    .transition(.opacity)
            }
        }
        .animation(.smooth, value: router.isLocked(feature))
        .onChange(of: phase, initial: true) {
            if phase == .active, router.isLocked(feature), !router.asked(feature) {
                Task { await router.unlock(feature) }
            }
        }
    }
}

/// A feature locked: Face ID / the passcode to open it, or back to the app's menu.
private struct FeatureLockScreen: View {
    let feature: LockedFeature
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(spacing: Space.xl) {
            EmptyState(
                title: feature.title, symbol: "lock.fill",
                text: String(localized: "Xác thực bằng Face ID hoặc mật mã để mở.", bundle: .app),
                action: EmptyAction(title: "Mở khoá", symbol: "faceid") {
                    Task { await router.unlock(feature) }
                })
            Button("Về trang chủ", systemImage: "house") { router.goHome() }
                .buttonStyle(.glass)
                .controlSize(.large)
                .padding(.bottom, Space.xl)
        }
    }
}
