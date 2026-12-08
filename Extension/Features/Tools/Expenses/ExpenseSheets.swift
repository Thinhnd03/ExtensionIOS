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
    @State private var newCategory = false
    @State private var filled = false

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
                    AmountField(prompt: "0", amount: $amount, autofocus: entry == nil)
                }
                if kind == .spending {
                    Section("Danh mục") {
                        if store.categories.isEmpty {
                            Text("Chưa có danh mục nào. Tạo một danh mục để ghi khoản chi.")
                                .foregroundStyle(.secondary)
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: Space.s)], spacing: Space.s) {
                                ForEach(store.categories) { c in
                                    Button { categoryId = c.id } label: {
                                        CategoryChip(category: c, selected: c.id == categoryId)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .cardInsets()
                        }
                        Button("Danh mục mới", systemImage: "plus") { newCategory = true }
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
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: save)
                        .disabled(busy || !valid)
                }
            }
            .sheet(isPresented: $newCategory) {
                CategoryEditor(category: nil) { c in categoryId = c.id }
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

/// "Dừng và mở chu kỳ mới": the money really there now ends the running cycle and starts the new one.
struct CloseCycleSheet: View {
    let cycle: ExpenseCycle
    /// The new cycle, once made (the screen shows it).
    let onClosed: (ExpenseCycle) -> Void
    @Environment(ExpenseStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var amount: Int?
    @State private var name = ""
    @State private var confirming = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AmountField(prompt: "0", amount: $amount, autofocus: true)
                } header: {
                    Text("Số tiền thực tế đang có")
                } footer: {
                    Text("Theo sổ còn \(Money.text(cycle.balance, locale)). Số bạn nhập là tiền đầu kỳ của chu kỳ mới.")
                }
                Section("Tên chu kỳ mới") {
                    TextField("Ví dụ: Tháng 12", text: $name)
                        .submitLabel(.done)
                }
            }
            .navigationTitle("Dừng chu kỳ")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: { confirming = true })
                        .disabled(busy || amount == nil || cleanName.isEmpty)
                }
            }
            .alert(Text("Dừng chu kỳ “\(cycle.name)”?"), isPresented: $confirming) {
                Button("Huỷ", role: .cancel) {}
                Button("Dừng và mở chu kỳ mới", role: .destructive, action: close)
            } message: {
                Text("Chu kỳ này kết thúc hôm nay và không ghi thêm được nữa.")
            }
            .errorAlert($error)
            .onAppear {
                if name.isEmpty {
                    // late in the month: the new cycle is next month's
                    let cal = Calendar.current
                    let ahead = cal.component(.day, from: .now) >= 20 ? 1 : 0
                    name = Money.monthName(cal.date(byAdding: .month, value: ahead, to: .now) ?? .now, locale)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func close() {
        guard let amount, !cleanName.isEmpty, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let next = try await store.close(cycle.id, amount: amount, newName: cleanName)
                onClosed(next)
                dismiss()
            } catch {
                self.error = error.shownText
            }
        }
    }
}
