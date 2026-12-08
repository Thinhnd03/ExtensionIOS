import Charts
import SwiftUI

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
                    .cardInsets()
            }
        }
        if !spending.isEmpty {
            Section("Tỷ trọng danh mục") {
                CategoryShare(entries: spending, store: store)
                    .cardInsets()
            }
        }
    }
}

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
        .frame(height: Size.chart)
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
            .frame(height: Size.chart)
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
