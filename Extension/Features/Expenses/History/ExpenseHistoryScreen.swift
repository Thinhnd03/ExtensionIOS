import SwiftUI

/// "Khoản chi": the running cycle's money added and spent, newest first (a tap changes one, a swipe deletes it), and
/// "Thêm tiền".
struct ExpenseHistoryScreen: View {
    @Environment(ExpenseStore.self) private var store
    @State private var editing: EntryEditor.Target?
    @State private var error: String?

    var body: some View {
        Group {
            if let cycle = store.running {
                List {
                    HistorySection(
                        entries: store.entries(of: cycle.id) ?? [], editable: true, store: store,
                        edit: { editing = .edit($0) }, delete: delete)
                }
            } else {
                NoRunningCycle()
            }
        }
        .navigationTitle("Khoản chi")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let cycle = store.running {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Thêm tiền", systemImage: "plus") { editing = .new(cycle.id, .income) }
                }
            }
        }
        .sheet(item: $editing) { target in EntryEditor(target: target) }
        .errorAlert($error)
        .refreshable { try? await store.loadRunning() }
        .task { try? await store.loadRunning() }
    }

    private func delete(_ entry: ExpenseEntry) {
        Task {
            do { try await store.delete(entry) } catch { self.error = error.shownText }
        }
    }
}
