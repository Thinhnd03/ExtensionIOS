import SwiftUI

/// "Ghi chi", the tab Chi tiêu opens on: the amount (keyboard up at once), the category, the day, a note, then
/// "Lưu khoản chi" (also the ✓ at the top right); the form is emptied for the next one. The balance (*** until
/// shown) at the top.
struct QuickEntryScreen: View {
    @Environment(ExpenseStore.self) private var store
    @Environment(\.locale) private var locale
    @State private var amount: Int?
    @State private var categoryId: String?
    @State private var day = Date.now
    @State private var note = ""
    @State private var hidden = true
    @State private var busy = false
    @State private var saved = 0
    @State private var error: String?
    @FocusState private var amountFocused: Bool

    var body: some View {
        Group {
            if let cycle = store.running {
                form(cycle)
            } else {
                NoRunningCycle()
            }
        }
        .navigationTitle("Ghi chi")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if store.running != nil {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: save)
                        .disabled(busy || !valid)
                }
            }
        }
        .sensoryFeedback(.success, trigger: saved)
        .errorAlert($error)
        .task { try? await store.loadRunning() }
    }

    private func form(_ cycle: ExpenseCycle) -> some View {
        Form {
            Section {
                HStack(spacing: Space.s) {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(verbatim: cycle.name)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(verbatim: hidden ? "***" : Money.text(cycle.balance, locale))
                            .font(.title3.bold().monospacedDigit())
                            .foregroundStyle(cycle.balance < 0 && !hidden ? Color.red : Color.primary)
                            .contentTransition(.numericText())
                    }
                    Spacer(minLength: Space.s)
                    Button {
                        withAnimation(.smooth) { hidden.toggle() }
                    } label: {
                        Image(systemName: hidden ? "eye.slash" : "eye")
                            .frame(width: Size.control, height: Size.control)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, -Space.m) // a 44 pt target that does not make the card taller
                    .accessibilityLabel(Text(hidden ? LocalizedStringKey("Hiện số dư") : LocalizedStringKey("Ẩn số dư")))
                    PiggyBank(fraction: cycle.remaining)
                        .frame(width: Size.control)
                }
                .cardInsets()
            } header: {
                Text("Số dư hiện tại")
            }
            Section("Số tiền") {
                AmountField(prompt: "0", amount: $amount, focus: $amountFocused, autofocus: true)
            }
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
            Section {
                Button(action: save) {
                    Text("Lưu khoản chi")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .disabled(busy || !valid)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        // typing the amount: 00 / 000 / 0000 and the keyboard away, over the number pad
        .amountKeyboard(focused: amountFocused, amount: $amount, hide: { amountFocused = false })
    }

    private var cleanNote: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var valid: Bool {
        guard let amount, amount > 0 else { return false }
        return categoryId != nil
    }

    private func save() {
        guard let cycle = store.running, let amount, valid, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await store.add(
                    .spending, to: cycle.id, amount: amount, note: cleanNote, categoryId: categoryId, at: day)
                // ready for the next one (same category: often several in a row)
                self.amount = nil
                note = ""
                day = .now
                saved += 1
            } catch {
                self.error = error.shownText
            }
        }
    }
}
