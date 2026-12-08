import SwiftUI

/// Money spent (amount, category, day, an optional note) or added (amount, where it came from: required), new or
/// changed, in the running cycle.
struct EntryEditor: View {
    nonisolated enum Target: Identifiable, Sendable {
        case new(String, ExpenseEntry.Kind)
        case edit(ExpenseEntry)

        var id: String {
            switch self {
            case .new(let cycle, let kind): "new-\(cycle)-\(kind.rawValue)"
            case .edit(let entry): entry.id
            }
        }
    }

    let target: Target
    @Environment(ExpenseStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var amount: Int?
    @State private var note = ""
    @State private var categoryId: String?
    @State private var day = Date.now
    @State private var busy = false
    @State private var error: String?
    @State private var filled = false
    @FocusState private var amountFocused: Bool

    private var entry: ExpenseEntry? {
        if case .edit(let e) = target { return e }
        return nil
    }

    private var kind: ExpenseEntry.Kind {
        switch target {
        case .new(_, let kind): kind
        case .edit(let e): e.kind
        }
    }

    private var cycleId: String {
        switch target {
        case .new(let cycle, _): cycle
        case .edit(let e): e.cycleId
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Số tiền") {
                    AmountField(prompt: "0", amount: $amount, focus: $amountFocused, autofocus: entry == nil)
                }
                if kind == .spending {
                    Section("Danh mục") {
                        if store.categories.isEmpty {
                            Text("Chưa có danh mục nào. Tạo danh mục trong Cài đặt → Danh mục chi tiêu.")
                                .foregroundStyle(.secondary)
                        } else {
                            BalancedRows(items: store.categories) { c in
                                Button { categoryId = c.id } label: {
                                    CategoryChip(category: c, selected: c.id == categoryId)
                                }
                                .buttonStyle(.plain)
                            }
                            .cardInsets()
                        }
                    }
                    Section {
                        DatePicker("Ngày", selection: $day, in: ...Date.now, displayedComponents: .date)
                    }
                    Section("Ghi chú") {
                        TextField("Không bắt buộc", text: $note)
                            .submitLabel(.done)
                    }
                } else {
                    Section {
                        TextField("Ví dụ: Lương tháng 12", text: $note)
                            .submitLabel(.done)
                    } header: {
                        Text("Nguồn tiền")
                    } footer: {
                        Text("Bắt buộc: tiền này từ đâu (lương, hoàn tiền đơn hàng…).")
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .amountKeyboard(focused: amountFocused, amount: $amount, hide: { amountFocused = false })
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: save)
                        .disabled(busy || !valid)
                }
            }
            .errorAlert($error)
            .onAppear(perform: fill)
            .task { if !store.categoriesLoaded { try? await store.loadCategories() } }
        }
        .presentationDetents([.large])
    }

    private var title: LocalizedStringKey {
        switch (kind, entry == nil) {
        case (.spending, true): "Khoản chi mới"
        case (.spending, false): "Sửa khoản chi"
        case (.income, true): "Thêm tiền"
        case (.income, false): "Sửa tiền cộng thêm"
        }
    }

    private var cleanNote: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var valid: Bool {
        guard let amount, amount > 0 else { return false }
        return kind == .spending ? categoryId != nil : !cleanNote.isEmpty
    }

    private func fill() {
        guard !filled else { return }
        filled = true
        if let entry {
            amount = entry.amount
            note = entry.note ?? ""
            categoryId = entry.categoryId
            day = entry.at
        }
    }

    private func save() {
        guard let amount, valid, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                if let entry {
                    try await store.update(entry, amount: amount, note: cleanNote, categoryId: categoryId, at: day)
                } else {
                    try await store.add(
                        kind, to: cycleId, amount: amount, note: cleanNote,
                        categoryId: kind == .spending ? categoryId : nil, at: kind == .spending ? day : .now)
                }
                dismiss()
            } catch {
                self.error = error.shownText
            }
        }
    }
}
