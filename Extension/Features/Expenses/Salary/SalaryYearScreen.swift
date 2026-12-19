import SwiftUI

/// One salary year: its totals (the eye shows or hides every amount of the screen), the growth chart, then the 12
/// months, written or not; a tap on a month writes or changes it.
struct SalaryYearScreen: View {
    let year: Int
    @Environment(SalaryStore.self) private var store
    @State private var hidden = true
    @State private var editing: Int?

    var body: some View {
        Group {
            if let data = store.year(year) {
                List {
                    Section {
                        SalaryTotalsCard(year: data, hidden: $hidden)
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
                                MonthRow(year: data, month: month, hidden: hidden, current: isCurrent(month))
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(
                                isCurrent(month)
                                    ? SalaryColors.salary.opacity(0.12)
                                    : Color(uiColor: .secondarySystemGroupedBackground))
                        }
                    }
                }
                .animation(.smooth, value: data)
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
        .hidesAmounts($hidden)
    }

    /// This month of this year: shown apart.
    private func isCurrent(_ month: Int) -> Bool {
        let now = Calendar.current.dateComponents([.year, .month], from: .now)
        return now.year == year && now.month == month
    }

    private struct EditedMonth: Identifiable {
        var month: Int
        var id: Int { month }
    }
}

/// The year's totals: the salaries received, large; the money sent home under them; the eye beside the title.
private struct SalaryTotalsCard: View {
    let year: SalaryYear
    @Binding var hidden: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.xs) {
                HStack(spacing: Space.s) {
                    Text("Tổng lương đã nhận")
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
                    .accessibilityLabel(Text(hidden ? LocalizedStringKey("Hiện số tiền") : LocalizedStringKey("Ẩn số tiền")))
                }
                Text(verbatim: Money.shown(year.totalSalary, hidden: hidden, locale))
                    .font(.largeTitle.bold().monospacedDigit())
                    .foregroundStyle(SalaryColors.salary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
            }
            HStack(spacing: Space.s) {
                Image(systemName: "house.fill")
                    .foregroundStyle(SalaryColors.home)
                    .accessibilityHidden(true)
                Text("Gửi về nhà")
                    .foregroundStyle(.secondary)
                Spacer(minLength: Space.s)
                Text(verbatim: Money.shown(year.totalHome, hidden: hidden, locale))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(SalaryColors.home)
                    .contentTransition(.numericText())
            }
            .font(.subheadline)
        }
    }
}

/// A month: its name on the left; on the right its salary (or "Chưa nhập"), and the money sent home under it when
/// more than 0 was written.
private struct MonthRow: View {
    let year: SalaryYear
    let month: Int
    let hidden: Bool
    /// This month of this year: its name in bold, on a tinted row.
    let current: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        let written = year.month(month)
        HStack(alignment: .firstTextBaseline, spacing: Space.m) {
            Text(verbatim: Money.monthName(month, locale))
                .font(current ? .body.bold() : .body)
            Spacer(minLength: Space.s)
            VStack(alignment: .trailing, spacing: Space.xxs) {
                if let written {
                    Text(verbatim: Money.shown(written.salary, hidden: hidden, locale))
                        .font(.headline.monospacedDigit())
                        .contentTransition(.numericText())
                    if let home = written.home, home > 0 {
                        Text("Gửi về nhà: \(Money.shown(home, hidden: hidden, locale))")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(SalaryColors.home)
                            .contentTransition(.numericText())
                    }
                } else {
                    Text("Chưa nhập")
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .padding(.vertical, Space.xs)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(written == nil ? LocalizedStringKey("Nhập lương tháng này") : LocalizedStringKey("Sửa lương tháng này")))
    }
}
