import SwiftUI

/// "Chu kỳ" of Chi tiêu cá nhân: the cycles (the running one first, then those stopped); a tap opens one. Saved on the server for
/// the signed-in account.
struct ExpensesScreen: View {
    @Environment(ExpenseStore.self) private var store
    @State private var creating = false
    @State private var error: String?
    @State private var failed = false

    var body: some View {
        content
            .navigationTitle("Chu kỳ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        ExpenseCategoriesScreen()
                    } label: {
                        Label("Danh mục", systemImage: "tag")
                    }
                }
                if store.loaded, store.running == nil, !store.cycles.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Chu kỳ mới", systemImage: "plus") { creating = true }
                    }
                }
            }
            .sheet(isPresented: $creating) { NewCycleSheet() }
            .refreshable { await load() }
            .task { await load() }
            .errorAlert($error)
    }

    @ViewBuilder private var content: some View {
        if store.cycles.isEmpty {
            if !store.loaded && !failed {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                EmptyState(
                    title: "Chưa có chu kỳ nào", symbol: "chart.pie",
                    text: String(localized: "Tạo chu kỳ đầu tiên với số tiền đang có, rồi ghi các khoản chi vào đó.", bundle: .app),
                    action: EmptyAction(title: "Tạo chu kỳ", symbol: "plus") { creating = true })
            }
        } else {
            List {
                if let running = store.running {
                    Section("Đang dùng") {
                        NavigationLink {
                            CycleScreen(cycleId: running.id)
                        } label: {
                            CycleRow(cycle: running)
                        }
                    }
                }
                let ended = store.cycles.filter { !$0.active }
                if !ended.isEmpty {
                    Section("Đã dừng") {
                        ForEach(ended) { c in
                            NavigationLink {
                                CycleScreen(cycleId: c.id)
                            } label: {
                                CycleRow(cycle: c)
                            }
                        }
                    }
                }
            }
        }
    }

    private func load() async {
        do {
            try await store.load()
            failed = false
        } catch {
            failed = true
            if !error.isCancellation, store.cycles.isEmpty { self.error = error.shownText }
        }
    }
}

/// A cycle in the list: its name and its days; the part of its money left as a small piggy bank.
private struct CycleRow: View {
    let cycle: ExpenseCycle

    var body: some View {
        HStack(spacing: Space.m) {
            PiggyBank(fraction: cycle.remaining)
                .frame(width: Size.rowAvatar)
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(cycle.name)
                    .font(.headline)
                    .lineLimit(1)
                CycleDays(cycle: cycle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, Space.xs)
    }
}

/// "1 thg 12, 2026 – nay" (running) or the start and end days.
struct CycleDays: View {
    let cycle: ExpenseCycle

    var body: some View {
        if let end = cycle.endedAt {
            Text(verbatim: "\(cycle.startedAt.formatted(date: .abbreviated, time: .omitted)) – \(end.formatted(date: .abbreviated, time: .omitted))")
        } else {
            Text("Từ \(cycle.startedAt.formatted(date: .abbreviated, time: .omitted))")
        }
    }
}

/// The first cycle: its name (this month's) and the money there at its start.
struct NewCycleSheet: View {
    @Environment(ExpenseStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var name = ""
    @State private var amount: Int?
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Tên chu kỳ") {
                    TextField("Ví dụ: Tháng 12", text: $name)
                        .submitLabel(.done)
                }
                Section {
                    AmountField(prompt: "0", amount: $amount, autofocus: true)
                } header: {
                    Text("Số tiền đầu kỳ")
                } footer: {
                    Text("Số tiền bạn đang có lúc bắt đầu chu kỳ.")
                }
            }
            .navigationTitle("Chu kỳ mới")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: save)
                        .disabled(busy || clean.isEmpty || amount == nil)
                }
            }
            .errorAlert($error)
            .onAppear { if name.isEmpty { name = Money.monthName(.now, locale) } }
        }
        .presentationDetents([.medium, .large])
    }

    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func save() {
        guard let amount, !clean.isEmpty, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await store.createCycle(name: clean, startAmount: amount)
                dismiss()
            } catch {
                self.error = error.shownText
            }
        }
    }
}
