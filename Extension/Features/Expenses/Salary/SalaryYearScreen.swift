import SwiftUI

/// One salary year: its totals (the eye shows every amount of the salary screens, after Face ID), the growth chart,
/// then the 12 months, written or not; a tap on a month writes or changes it.
struct SalaryYearScreen: View {
    let year: Int
    @Environment(SalaryStore.self) private var store
    @State private var editing: Int?

    var body: some View {
        let hidden = !store.amountsShown
        Group {
            if let data = store.year(year) {
                List {
                    Section {
                        SalaryTotalsCard(year: data, hidden: hidden)
                            .cardInsets()
                    }
                    Section("Tăng trưởng") {
                        SalaryChart(year: data, hidden: hidden)
                            .cardInsets()
                    }
                    Section("Các tháng") {
                        ForEach(1...12, id: \.self) { month in
                            Button {
                                editing = month
                            } label: {
                                MonthRow(year: data, month: month, hidden: hidden)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .animation(.smooth, value: data)
                .animation(.smooth, value: hidden)
            } else {
                EmptyState(title: "Năm này đã bị xoá", symbol: "calendar.badge.exclamationmark")
            }
        }
        .navigationTitle(String(year))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: Binding(get: { editing.map(EditedMonth.init) }, set: { editing = $0?.month })) { edited in
            SalaryMonthSheet(year: year, month: edited.month)
        }
        .refreshable { try? await store.load() }
    }

    private struct EditedMonth: Identifiable {
        var month: Int
        var id: Int { month }
    }
}

/// The year's totals: the salaries received, large, with the eye beside the title; the money sent home and the rent
/// under them.
private struct SalaryTotalsCard: View {
    let year: SalaryYear
    let hidden: Bool
    @Environment(SalaryStore.self) private var store
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.xs) {
                HStack(spacing: Space.s) {
                    Text("Tổng lương đã nhận")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button {
                        Task { await store.toggleAmounts() }
                    } label: {
                        Image(systemName: hidden ? "eye.slash" : "eye")
                            .font(.subheadline)
                            .frame(width: Size.control, height: Size.control)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless) // only the eye, not the whole row of the list
                    .foregroundStyle(.secondary)
                    .padding(.vertical, -Space.m)
                    .accessibilityLabel(Text(hidden ? LocalizedStringKey("Hiện số tiền") : LocalizedStringKey("Ẩn số tiền")))
                }
                Text(verbatim: Money.shown(year.totalSalary, hidden: hidden, locale))
                    .font(.largeTitle.bold().monospacedDigit())
                    .foregroundStyle(SalaryColors.salary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
            }
            VStack(spacing: Space.s) {
                line("Gửi về nhà", "house.fill", SalaryColors.home, year.totalHome)
                line("Tiền thuê nhà", "key.fill", SalaryColors.rent, year.totalRent)
            }
            .font(.subheadline)
        }
    }

    private func line(_ title: LocalizedStringKey, _ symbol: String, _ color: Color, _ amount: Int64) -> some View {
        HStack(spacing: Space.s) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .frame(width: Size.dot * 2)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(.secondary)
            Spacer(minLength: Space.s)
            Text(verbatim: Money.shown(amount, hidden: hidden, locale))
                .font(.headline.monospacedDigit())
                .foregroundStyle(color)
                .contentTransition(.numericText())
        }
    }
}

/// A month: its name on the left; on the right its salary (or "Chưa nhập"), then the money sent home and the rent
/// under it, each only when more than 0 was written.
private struct MonthRow: View {
    let year: SalaryYear
    let month: Int
    let hidden: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        let written = year.month(month)
        // the month's name in the middle of its amounts' height (one line or three)
        HStack(alignment: .center, spacing: Space.m) {
            Text(verbatim: Money.monthName(month, locale))
            Spacer(minLength: Space.s)
            VStack(alignment: .trailing, spacing: Space.xxs) {
                if let written {
                    Text(verbatim: Money.shown(written.salary, hidden: hidden, locale))
                        .font(.headline.monospacedDigit())
                    if let home = written.home, home > 0 {
                        Text("Gửi về nhà: \(Money.shown(home, hidden: hidden, locale))")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(SalaryColors.home)
                    }
                    if let rent = written.rent, rent > 0 {
                        Text("Tiền thuê nhà: \(Money.shown(rent, hidden: hidden, locale))")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(SalaryColors.rent)
                    }
                } else {
                    Text("Chưa nhập")
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .contentTransition(.numericText())
        }
        .padding(.vertical, Space.xs)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(written == nil ? LocalizedStringKey("Nhập lương tháng này") : LocalizedStringKey("Sửa lương tháng này")))
    }
}
