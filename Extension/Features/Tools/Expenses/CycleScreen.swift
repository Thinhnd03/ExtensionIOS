import Charts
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
                // one block with the same room on every side (16 pt), the buttons 24 pt under the amounts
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
                .listRowInsets(EdgeInsets(top: Space.l, leading: Space.l, bottom: Space.l, trailing: Space.l))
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

/// The report of a cycle's spending: per day (stacked by category), then each category's share (same colors).
struct CycleCharts: View {
    let spending: [ExpenseEntry]
    let store: ExpenseStore

    var body: some View {
        Section("Chi mỗi ngày") {
            if spending.isEmpty {
                Text("Chưa có khoản chi nào.")
                    .foregroundStyle(.secondary)
            } else {
                DailyChart(entries: spending, store: store)
                    .padding(.vertical, Space.s)
            }
        }
        if !spending.isEmpty {
            Section("Tỷ trọng danh mục") {
                CategoryShare(entries: spending, store: store)
                    .padding(.vertical, Space.s)
            }
        }
    }
}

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

/// The balance (*** until the eye is tapped), the piggy bank with the part left, and how it adds up.
struct BalanceCard: View {
    let cycle: ExpenseCycle
    @Binding var hidden: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack(alignment: .center, spacing: Space.l) {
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
                        .frame(width: 88)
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
                    .frame(width: 36, height: 36)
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

/// One category's spending: its name, color and amount (the charts and their legend).
private nonisolated struct Slice: Identifiable, Sendable {
    var id: String
    var name: String
    var color: Color
    var amount: Int
}

/// The spending of the cycle by category, the largest first (the same order and colors in both charts).
@MainActor
private func slices(_ entries: [ExpenseEntry], _ store: ExpenseStore) -> [Slice] {
    var sums: [String: Int] = [:]
    for e in entries { sums[e.categoryId ?? "", default: 0] += e.amount }
    return sums.map { id, amount in
        let c = store.category(id)
        return Slice(
            id: id, name: c?.name ?? String(localized: "Khác", bundle: .app),
            color: Color(hex: c?.color ?? "#8B8D98"), amount: amount)
    }
    .sorted { $0.amount != $1.amount ? $0.amount > $1.amount : $0.name < $1.name }
}

/// Spending per day as stacked bars, one part per category in its color.
private struct DailyChart: View {
    let entries: [ExpenseEntry]
    let store: ExpenseStore

    private nonisolated struct Bar: Identifiable, Sendable {
        var id: String
        var day: Date
        var slice: Slice
        var amount: Int
    }

    var body: some View {
        let order = slices(entries, store)
        let bars = makeBars(order)
        let days = Set(bars.map(\.day)).count
        Chart(bars) { b in
            BarMark(
                x: .value("Ngày", b.day, unit: .day),
                y: .value("Số tiền", b.amount))
                .foregroundStyle(b.slice.color)
                .accessibilityLabel(Text(b.slice.name))
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: days > 10 ? 5 : 1)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.day().month(.defaultDigits))
            }
        }
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel {
                    if let n = value.as(Int.self) {
                        Text(verbatim: n.formatted(.number.notation(.compactName)))
                    } else if let d = value.as(Double.self) {
                        Text(verbatim: Int(d).formatted(.number.notation(.compactName)))
                    }
                }
            }
        }
        .frame(height: 220)
    }

    /// One bar part per day and category, stacked in the categories' order.
    private func makeBars(_ order: [Slice]) -> [Bar] {
        let cal = Calendar.current
        var sums: [Date: [String: Int]] = [:]
        for e in entries { sums[cal.startOfDay(for: e.at), default: [:]][e.categoryId ?? "", default: 0] += e.amount }
        var out: [Bar] = []
        for day in sums.keys.sorted() {
            for s in order {
                if let amount = sums[day]?[s.id] {
                    out.append(Bar(id: "\(day.timeIntervalSince1970)-\(s.id)", day: day, slice: s, amount: amount))
                }
            }
        }
        return out
    }
}

/// Each category's share of the spending: a ring in the same colors, the total in its middle, then the legend.
private struct CategoryShare: View {
    let entries: [ExpenseEntry]
    let store: ExpenseStore
    @Environment(\.locale) private var locale

    var body: some View {
        let parts = slices(entries, store)
        let total = parts.reduce(0) { $0 + $1.amount }
        VStack(spacing: Space.l) {
            Chart(parts) { s in
                SectorMark(
                    angle: .value("Số tiền", s.amount),
                    innerRadius: .ratio(0.62),
                    angularInset: 1.5)
                    .cornerRadius(Space.xs)
                    .foregroundStyle(s.color)
                    .accessibilityLabel(Text(s.name))
            }
            .frame(height: 220)
            .overlay {
                VStack(spacing: Space.xxs) {
                    Text("Đã chi")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(verbatim: Money.text(total, locale))
                        .font(.headline.monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: 120)
            }
            VStack(spacing: Space.s) {
                ForEach(parts) { s in
                    HStack(spacing: Space.s) {
                        Circle().fill(s.color).frame(width: Size.dot, height: Size.dot)
                        Text(verbatim: s.name).lineLimit(1)
                        Spacer(minLength: Space.s)
                        Text(verbatim: Money.text(s.amount, locale))
                            .monospacedDigit()
                        Text(verbatim: percent(s.amount, of: total))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 44, alignment: .trailing)
                    }
                    .font(.subheadline)
                }
            }
        }
    }

    private func percent(_ part: Int, of total: Int) -> String {
        guard total > 0 else { return "0%" }
        return "\(Int((Double(part) / Double(total) * 100).rounded()))%"
    }
}
