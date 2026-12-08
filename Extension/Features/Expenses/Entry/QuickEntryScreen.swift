import SwiftUI

/// "Ghi chi", the tab Chi tiêu opens on: the amount (keyboard up at once), the category, the day, a note, and
/// "Lưu khoản chi" always on screen, just above the menu (above the keyboard while it is up); the form is emptied for
/// the next one. The balance (*** until shown) at the top.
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
                AmountField(prompt: "0", amount: $amount, autofocus: true)
            }
            Section("Danh mục") {
                if store.categories.isEmpty {
                    Text("Chưa có danh mục nào. Tạo danh mục trong Cài đặt → Danh mục chi tiêu.")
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
            }
            Section {
                DatePicker("Ngày", selection: $day, in: ...Date.now, displayedComponents: .date)
            }
            Section("Ghi chú") {
                TextField("Không bắt buộc", text: $note)
                    .submitLabel(.done)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        // always within reach: over the form, just above the menu (and above the keyboard while it is up)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(action: save) {
                Text("Lưu khoản chi")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(busy || !valid)
            .padding(.horizontal, Space.l)
            .padding(.bottom, Space.s)
        }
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
