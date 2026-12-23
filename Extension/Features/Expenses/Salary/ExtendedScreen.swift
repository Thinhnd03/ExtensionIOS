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

/// Quản lý mở rộng: its tools (Quản lý lương for now); "Thêm" at the top right holds Chi tiêu's own settings (its
/// categories).
private struct ExtendedScreen: View {
    @Environment(SalaryStore.self) private var store
    @State private var showsCategories = false

    var body: some View {
        List {
            NavigationLink {
                SalaryYearsScreen()
            } label: {
                ToolRow(symbol: "banknote.fill", color: .green, title: "Quản lý lương",
                        text: "Lương, tiền gửi về nhà và tiền thuê nhà theo từng tháng, từng năm.")
            }
        }
        .navigationTitle("Quản lý mở rộng")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Danh mục chi tiêu", systemImage: "square.grid.2x2") { showsCategories = true }
                } label: {
                    Label("Thêm", systemImage: "ellipsis")
                }
            }
        }
        .navigationDestination(isPresented: $showsCategories) { ExpenseCategoriesScreen() }
        // back from the salary screens: their amounts hidden again
        .onAppear { store.hideAmounts() }
    }
}
