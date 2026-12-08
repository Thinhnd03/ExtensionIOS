import SwiftUI

/// The balance (*** until the eye is tapped), the piggy bank with the part left, and how it adds up.
struct BalanceCard: View {
    let cycle: ExpenseCycle
    @Binding var hidden: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            // the amount and the piggy bank start on the same line, 20 pt under the card's edge
            HStack(alignment: .top, spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    HStack(spacing: Space.s) {
                        Text(cycle.active ? LocalizedStringKey("Số dư hiện tại") : LocalizedStringKey("Số dư cuối kỳ"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button {
                            withAnimation(.smooth) { hidden.toggle() }
                        } label: {
                            Image(systemName: hidden ? "eye.slash" : "eye")
                                .font(.subheadline)
                                .frame(width: Size.control, height: Size.control)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.borderless) // only the eye, not the whole row of the list
                        .foregroundStyle(.secondary)
                        .padding(.vertical, -Space.m)
                        .accessibilityLabel(Text(hidden ? LocalizedStringKey("Hiện số dư") : LocalizedStringKey("Ẩn số dư")))
                    }
                    Text(verbatim: amount(cycle.balance))
                        .font(.largeTitle.bold().monospacedDigit())
                        .foregroundStyle(cycle.balance < 0 && !hidden ? Color.red : Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .contentTransition(.numericText())
                }
                Spacer(minLength: 0)
                VStack(spacing: Space.xs) {
                    PiggyBank(fraction: cycle.remaining)
                        .frame(width: 2 * Size.control)
                    Text(verbatim: "\(Int((cycle.remaining * 100).rounded()))%")
                        .font(.headline.monospacedDigit())
                        .contentTransition(.numericText())
                    Text("còn lại")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Còn lại \(Int((cycle.remaining * 100).rounded())) phần trăm"))
            }
            Grid(alignment: .leading, horizontalSpacing: Space.m, verticalSpacing: Space.s) {
                line("Tiền đầu kỳ", cycle.startAmount)
                line("Tiền cộng thêm", cycle.added)
                line("Tổng tiền trong kỳ", cycle.total)
                line("Đã chi", cycle.spent)
            }
            .font(.subheadline)
        }
        .animation(.smooth, value: cycle)
    }

    private func amount(_ value: Int) -> String { hidden ? "***" : Money.text(value, locale) }

    private func line(_ title: LocalizedStringKey, _ value: Int) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary)
            Text(verbatim: amount(value))
                .monospacedDigit()
                .gridColumnAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

/// A line of the history: money added (+, where it came from) or spent (−, its category, its note), with its day.
struct EntryRow: View {
    let entry: ExpenseEntry
    let category: ExpenseCategory?
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: Space.m) {
            if entry.kind == .income {
                Circle()
                    .fill(Color.green.gradient)
                    .frame(width: Size.swatch, height: Size.swatch)
                    .overlay { Image(systemName: "plus").font(.headline).foregroundStyle(.white) }
                    .accessibilityHidden(true)
            } else {
                CategoryMark(category: category)
            }
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(verbatim: title)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: Space.xs) {
                    Text(entry.at, format: .dateTime.day().month().year())
                    if entry.kind == .spending, let note = entry.note, !note.isEmpty {
                        Text(verbatim: "· \(note)").lineLimit(1)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: Space.s)
            Text(verbatim: Money.signed(entry, locale))
                .font(.body.weight(.semibold).monospacedDigit())
                .foregroundStyle(entry.kind == .income ? Color.green : Color.primary)
                .lineLimit(1)
        }
        .padding(.vertical, Space.xxs)
        .contentShape(.rect)
    }

    private var title: String {
        if entry.kind == .income { return entry.note ?? String(localized: "Thêm tiền", bundle: .app) }
        return category?.name ?? String(localized: "Khác", bundle: .app)
    }
}

// ---- report ----

/// A cycle's money added and spent, newest first; while it runs, a tap changes one, a swipe deletes it.
struct HistorySection: View {
    let entries: [ExpenseEntry]
    let editable: Bool
    let store: ExpenseStore
    let edit: (ExpenseEntry) -> Void
    let delete: (ExpenseEntry) -> Void

    var body: some View {
        Section("Lịch sử") {
            if entries.isEmpty {
                Text("Chưa có giao dịch nào.")
                    .foregroundStyle(.secondary)
            }
            ForEach(entries) { e in
                let row = EntryRow(entry: e, category: store.category(e.categoryId))
                if editable {
                    Button { edit(e) } label: { row }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button("Xoá", systemImage: "trash", role: .destructive) { delete(e) }
                        }
                } else {
                    row
                }
            }
        }
    }
}

/// While no cycle runs: the button to start one (each tab of Chi tiêu shows it).
struct NoRunningCycle: View {
    @Environment(ExpenseStore.self) private var store
    @State private var creating = false

    var body: some View {
        Group {
            if !store.loaded && store.cycles.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                EmptyState(
                    title: "Chưa có chu kỳ đang chạy", symbol: "chart.pie",
                    text: String(localized: "Tạo chu kỳ với số tiền đang có để bắt đầu ghi chi tiêu.", bundle: .app),
                    action: EmptyAction(title: "Tạo chu kỳ", symbol: "plus") { creating = true })
            }
        }
        .sheet(isPresented: $creating) { NewCycleSheet() }
    }
}
