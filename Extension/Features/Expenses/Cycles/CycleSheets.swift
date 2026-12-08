import SwiftUI

/// The first cycle: its name (this month's) and the money there at its start.
struct NewCycleSheet: View {
    @Environment(ExpenseStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var name = ""
    @State private var amount: Int?
    @FocusState private var amountFocused: Bool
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
                    AmountField(prompt: "0", amount: $amount, focus: $amountFocused, autofocus: true)
                } header: {
                    Text("Số tiền đầu kỳ")
                } footer: {
                    Text("Số tiền bạn đang có lúc bắt đầu chu kỳ.")
                }
            }
            .navigationTitle("Chu kỳ mới")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .amountKeyboard(focused: amountFocused, amount: $amount, hide: { amountFocused = false })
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

/// "Dừng và mở chu kỳ mới": the money really there now ends the running cycle and starts the new one.
struct CloseCycleSheet: View {
    let cycle: ExpenseCycle
    /// The new cycle, once made (the screen shows it).
    let onClosed: (ExpenseCycle) -> Void
    @Environment(ExpenseStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var amount: Int?
    @FocusState private var amountFocused: Bool
    @State private var name = ""
    @State private var confirming = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AmountField(prompt: "0", amount: $amount, focus: $amountFocused, autofocus: true)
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
            .amountKeyboard(focused: amountFocused, amount: $amount, hide: { amountFocused = false })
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
