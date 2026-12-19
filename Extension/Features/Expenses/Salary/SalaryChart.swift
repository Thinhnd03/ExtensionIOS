import Charts
import SwiftUI

/// The year's growth: per month (1 to 12), the salary, the money sent home and the rent side by side in their colors,
/// with a legend. A tap or a drag shows a month's amounts and how its salary compares with the last month written before it
/// (months not written are left out of the comparison). While the amounts are hidden, no axis, label or tip shows
/// them.
struct SalaryChart: View {
    let year: SalaryYear
    let hidden: Bool
    @Environment(\.locale) private var locale
    @State private var selected: String?

    private nonisolated struct Bar: Identifiable, Sendable {
        enum Kind: Sendable { case salary, home, rent }
        var month: Int
        var kind: Kind
        var amount: Int64
        var id: String { "\(month)-\(kind)" }
    }

    var body: some View {
        if year.months.isEmpty {
            Text("Chưa có tháng nào được nhập.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: Space.m) {
                chart
                    .frame(height: Size.chart)
                if let latest = latestChange {
                    ChangeLine(change: latest.change, month: latest.month, hidden: hidden)
                        .font(.footnote)
                }
            }
        }
    }

    private var chart: some View {
        Chart {
            ForEach(bars) { b in
                BarMark(
                    x: .value("Tháng", String(b.month)),
                    y: .value("Số tiền", Double(b.amount)))
                    .foregroundStyle(by: .value("Loại", label(b.kind)))
                    .position(by: .value("Loại", label(b.kind)))
                    .cornerRadius(Space.xxs)
                    .opacity(selected == nil || selected == String(b.month) ? 1 : 0.35)
            }
            if let selected, let month = Int(selected) {
                RuleMark(x: .value("Tháng", selected))
                    .foregroundStyle(.secondary.opacity(0.25))
                    .zIndex(-1)
                    .annotation(position: .top, spacing: Space.xs, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        tip(month)
                    }
            }
        }
        .chartForegroundStyleScale([
            label(.salary): SalaryColors.salary,
            label(.home): SalaryColors.home,
            label(.rent): SalaryColors.rent,
        ])
        .chartXScale(domain: (1...12).map(String.init))
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel()
            }
        }
        .chartYAxis {
            AxisMarks { value in
                // no line at the top of the scale: the chart's room above and below the bars looks even
                let top = value.index == value.count - 1
                AxisGridLine()
                    .foregroundStyle(top ? Color.clear : Color(uiColor: .separator))
                AxisValueLabel {
                    // the scale's numbers would tell the amounts: none while hidden
                    if !hidden, !top, let d = value.as(Double.self) {
                        Text(verbatim: Int64(d).formatted(.number.notation(.compactName).locale(locale)))
                    }
                }
            }
        }
        .chartLegend(position: .bottom, alignment: .leading, spacing: Space.m)
        .chartXSelection(value: $selected)
        .animation(.smooth, value: year)
    }

    /// A month's amounts (*** while hidden) and its change.
    private func tip(_ month: Int) -> some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            Text(verbatim: Money.monthName(month, locale))
                .font(.caption.bold())
            if let written = year.month(month) {
                Text(verbatim: Money.shown(written.salary, hidden: hidden, locale))
                    .foregroundStyle(SalaryColors.salary)
                if let home = written.home {
                    Text(verbatim: Money.shown(home, hidden: hidden, locale))
                        .foregroundStyle(SalaryColors.home)
                }
                if let rent = written.rent {
                    Text(verbatim: Money.shown(rent, hidden: hidden, locale))
                        .foregroundStyle(SalaryColors.rent)
                }
                if let change = year.change(at: month) {
                    ChangeLine(change: change, month: month, hidden: hidden)
                }
            } else {
                Text("Chưa nhập")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption.monospacedDigit())
        .padding(Space.s)
        .background(.regularMaterial, in: .rect(cornerRadius: Radius.inner(Radius.card, padding: Space.l)))
    }

    /// The salary and, when written, the money sent home and the rent of every month written (a month left out has
    /// no bar).
    private var bars: [Bar] {
        year.months.flatMap { m -> [Bar] in
            var out = [Bar(month: m.month, kind: .salary, amount: m.salary)]
            if let home = m.home { out.append(Bar(month: m.month, kind: .home, amount: home)) }
            if let rent = m.rent { out.append(Bar(month: m.month, kind: .rent, amount: rent)) }
            return out
        }
    }

    /// The last month written that has a month written before it.
    private var latestChange: (month: Int, change: SalaryChange)? {
        for m in year.months.map(\.month).sorted(by: >) {
            if let c = year.change(at: m) { return (m, c) }
        }
        return nil
    }

    private func label(_ kind: Bar.Kind) -> String {
        switch kind {
        case .salary: String(localized: "Lương đã nhận", bundle: .app)
        case .home: String(localized: "Gửi về nhà", bundle: .app)
        case .rent: String(localized: "Tiền thuê nhà", bundle: .app)
        }
    }
}

/// "Tháng 3 so với tháng 1: ▲ 1.500.000 ₫ (10%)"; while hidden, only the way it went.
private struct ChangeLine: View {
    let change: SalaryChange
    let month: Int
    let hidden: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        let up = change.difference > 0
        let same = change.difference == 0
        HStack(spacing: Space.xs) {
            Image(systemName: same ? "equal" : (up ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill"))
                .foregroundStyle(same ? Color.secondary : (up ? Color.green : Color.red))
                .accessibilityHidden(true)
            Text("\(Money.monthName(month, locale)) so với \(Money.monthName(change.from, locale)): \(amount)")
                .foregroundStyle(.secondary)
        }
    }

    private var amount: String {
        if change.difference == 0 { return String(localized: "không đổi", bundle: .app) }
        if hidden { return change.difference > 0 ? String(localized: "tăng", bundle: .app) : String(localized: "giảm", bundle: .app) }
        let sign = change.difference > 0 ? "+" : "\u{2212}"
        let value = sign + Money.shown(abs(change.difference), hidden: false, locale)
        guard let ratio = change.ratio else { return value }
        return value + " (" + abs(ratio).formatted(.percent.precision(.fractionLength(0)).locale(locale)) + ")"
    }
}
