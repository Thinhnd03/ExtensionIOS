import SwiftUI

/// "Mở rộng" of Chi tiêu's menu: what is more private than spending (Quản lý lương). Open like the other tabs; its
/// amounts show only after Face ID / the passcode (the eye), and hide again when the app goes to the background or
/// another tab is chosen.
struct ExtendedTab: View {
    @Environment(SalaryStore.self) private var store
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack { ExtendedScreen().homeButton("Thoát Chi tiêu?") }
            // Face ID's own panel only makes the app inactive: hidden again in the background
            .onChange(of: phase) { if phase == .background { store.hideAmounts() } }
            .onDisappear { store.hideAmounts() }
    }
}

/// Quản lý mở rộng: its tools (Quản lý lương for now).
private struct ExtendedScreen: View {
    @Environment(SalaryStore.self) private var store

    var body: some View {
        List {
            NavigationLink {
                SalaryYearsScreen()
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text("Quản lý lương")
                        Text("Lương, tiền gửi về nhà và tiền thuê nhà theo từng tháng, từng năm.")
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
        }
        .navigationTitle("Quản lý mở rộng")
        .navigationBarTitleDisplayMode(.inline)
        // back from the salary screens: their amounts hidden again
        .onAppear { store.hideAmounts() }
    }
}
