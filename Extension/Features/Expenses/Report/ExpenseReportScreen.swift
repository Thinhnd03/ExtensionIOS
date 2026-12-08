import SwiftUI

/// "Báo cáo": the running cycle's balance and piggy bank, its spending per day and by category.
struct ExpenseReportScreen: View {
    @Environment(ExpenseStore.self) private var store
    @State private var hidden = true

    var body: some View {
        Group {
            if let cycle = store.running {
                List {
                    Section {
                        BalanceCard(cycle: cycle, hidden: $hidden)
                            .cardInsets()
                    }
                    CycleCharts(spending: (store.entries(of: cycle.id) ?? []).filter { $0.kind == .spending }, store: store)
                }
            } else {
                NoRunningCycle()
            }
        }
        .navigationTitle("Báo cáo")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { try? await store.loadRunning() }
        .task { try? await store.loadRunning() }
    }
}
