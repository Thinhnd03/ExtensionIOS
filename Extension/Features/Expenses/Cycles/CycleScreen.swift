import SwiftUI

/// One cycle: the balance (hidden as *** until shown) with a piggy bank of the part left; while it runs, "Ghi khoản
/// chi", "Thêm tiền" and "Dừng và mở chu kỳ mới"; its report (spending per day by category, each category's share)
/// and its history, newest first.
struct CycleScreen: View {
    @Environment(ExpenseStore.self) private var store
    @Environment(\.locale) private var locale
    /// The cycle shown (after "Dừng và mở chu kỳ mới": the new one).
    @State private var cycleId: String
    @State private var hidden = true
    @State private var editing: EntryEditor.Target?
    @State private var closing = false
    @State private var renaming = false
    @State private var newName = ""
    @State private var error: String?
    @State private var loadFailed = false

    init(cycleId: String) {
        _cycleId = State(initialValue: cycleId)
    }

    var body: some View {
        Group {
            if let cycle = store.cycle(cycleId) {
                content(cycle)
            } else if loadFailed {
                EmptyState(title: "Không tải được chu kỳ", symbol: "exclamationmark.triangle")
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(store.cycle(cycleId)?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let cycle = store.cycle(cycleId) {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Đổi tên", systemImage: "pencil") {
                            newName = cycle.name
                            renaming = true
                        }
                        if cycle.active {
                            Button("Dừng và mở chu kỳ mới", systemImage: "arrow.trianglehead.2.clockwise") { closing = true }
                        }
                    } label: {
                        Label("Thêm", systemImage: "ellipsis")
                    }
                }
            }
        }
        .sheet(item: $editing) { target in EntryEditor(target: target) }
        .sheet(isPresented: $closing) {
            if let cycle = store.cycle(cycleId) {
                CloseCycleSheet(cycle: cycle) { next in cycleId = next.id }
            }
        }
        .alert("Đổi tên chu kỳ", isPresented: $renaming) {
            TextField("Tên chu kỳ", text: $newName)
            Button("Huỷ", role: .cancel) {}
            Button("Lưu") { rename() }
        }
        .errorAlert($error)
        .refreshable { await load() }
        .task(id: cycleId) { await load() }
    }

    private func load() async {
        do {
            try await store.loadCycle(cycleId)
            loadFailed = false
            if !store.categoriesLoaded { try? await store.loadCategories() }
        } catch {
            if !error.isCancellation { loadFailed = true }
        }
    }

    private func rename() {
        let clean = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        Task {
            do { try await store.rename(cycleId, to: clean) } catch { self.error = error.shownText }
        }
    }

    private func delete(_ entry: ExpenseEntry) {
        Task {
            do { try await store.delete(entry) } catch { self.error = error.shownText }
        }
    }

    // ---- the screen ----

    private func content(_ cycle: ExpenseCycle) -> some View {
        let entries = store.entries(of: cycle.id) ?? []
        let spending = entries.filter { $0.kind == .spending }
        return List {
            Section {
                // one block with the same room on every side (20 pt), the buttons 24 pt under the amounts
                VStack(spacing: Space.xl) {
                    BalanceCard(cycle: cycle, hidden: $hidden)
                    if cycle.active {
                        HStack(spacing: Space.m) {
                            Button {
                                editing = .new(cycle.id, .spending)
                            } label: {
                                Label("Ghi khoản chi", systemImage: "minus")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glassProminent)
                            Button {
                                editing = .new(cycle.id, .income)
                            } label: {
                                Label("Thêm tiền", systemImage: "plus")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glass)
                        }
                        .labelStyle(.titleAndIcon) // the icon beside the text, never dropped
                        .controlSize(.large)
                        .font(.body.weight(.semibold))
                    }
                }
                .cardInsets()
            } footer: {
                if !cycle.active, let end = cycle.endAmount {
                    Text("Đã dừng với số tiền thực tế \(Money.text(end, locale)), là tiền đầu kỳ của chu kỳ sau.")
                }
            }

            CycleCharts(spending: spending, store: store)
            HistorySection(
                entries: entries, editable: cycle.active, store: store,
                edit: { editing = .edit($0) }, delete: delete)
        }
    }
}
