import SwiftUI

/// "Mở rộng" of Chi tiêu's menu: what is more private than spending (Quản lý lương). Shows only after Face ID / the
/// passcode, asked each time the tab opens, and locked again as soon as the app goes to the background. Its whole
/// navigation sits inside the lock: locked again, none of its screens stays open.
struct ExtendedTab: View {
    @Environment(\.scenePhase) private var phase
    @State private var unlocked = false
    /// Face ID was asked by itself once since the tab opened (cancelled: the button asks again).
    @State private var asked = false

    var body: some View {
        Group {
            if unlocked {
                NavigationStack { ExtendedScreen().homeButton("Thoát Chi tiêu?") }
                    .transition(.opacity)
            } else {
                NavigationStack {
                    EmptyState(
                        title: "Quản lý mở rộng", symbol: "lock.fill",
                        text: String(localized: "Xác thực bằng Face ID hoặc mật mã để mở.", bundle: .app),
                        action: EmptyAction(title: "Mở khoá", symbol: "faceid") { Task { await unlock() } })
                        .homeButton("Thoát Chi tiêu?")
                }
                .transition(.opacity)
            }
        }
        .animation(.smooth, value: unlocked)
        // Face ID's own panel only makes the app inactive: the lock comes back in the background
        .onChange(of: phase) {
            if phase == .background {
                unlocked = false
                asked = false
            } else if phase == .active {
                askOnce()
            }
        }
        .onAppear { askOnce() }
        // another tab chosen: locked again too
        .onDisappear {
            unlocked = false
            asked = false
        }
    }

    /// Face ID by itself, once each time the tab opens or the app comes back (not again after a cancel).
    private func askOnce() {
        guard phase == .active, !unlocked, !asked else { return }
        asked = true
        Task { await unlock() }
    }

    private func unlock() async {
        if await DeviceLock.unlock(reason: String(localized: "Mở Quản lý mở rộng", bundle: .app)) { unlocked = true }
    }
}

/// Quản lý mở rộng, once unlocked: its tools (Quản lý lương for now).
private struct ExtendedScreen: View {
    var body: some View {
        List {
            Section {
                NavigationLink {
                    SalaryYearsScreen()
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text("Quản lý lương")
                            Text("Lương và tiền gửi về nhà theo từng tháng, từng năm.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "banknote.fill")
                            .foregroundStyle(.white)
                            .frame(width: Size.swatch, height: Size.swatch)
                            .background(Color.green.gradient, in: .rect(cornerRadius: Radius.tile(Size.swatch)))
                    }
                }
            } footer: {
                Text("Chỉ mở được bằng Face ID hoặc mật mã, và tự khoá lại khi rời ứng dụng.")
            }
        }
        .navigationTitle("Quản lý mở rộng")
        .navigationBarTitleDisplayMode(.inline)
    }
}
