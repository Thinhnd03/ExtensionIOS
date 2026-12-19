import SwiftUI

extension Money {
    /// A salary amount ("15.000.000 ₫"), or *** while the amounts are hidden.
    static func shown(_ amount: Int64, hidden: Bool, _ locale: Locale) -> String {
        hidden ? "***" : amount.formatted(.currency(code: "VND").locale(locale))
    }

    /// The month's name in the app's language ("Tháng 3", "March").
    static func monthName(_ month: Int, _ locale: Locale) -> String {
        var parts = DateComponents()
        parts.year = 2000
        parts.month = month
        parts.day = 1
        return monthName(Calendar.current.date(from: parts) ?? .now, locale)
    }
}

/// The colors of the amounts, the same everywhere (totals, chart, months).
enum SalaryColors {
    static let salary = Color.green
    static let home = Color.orange
    static let rent = Color.blue
}

/// The eye that shows every amount of the salary screens (after Face ID / the passcode), or hides them again.
struct AmountsEye: View {
    @Environment(SalaryStore.self) private var store

    var body: some View {
        Button {
            Task { await store.toggleAmounts() }
        } label: {
            Label(
                store.amountsShown ? LocalizedStringKey("Ẩn số tiền") : LocalizedStringKey("Hiện số tiền"),
                systemImage: store.amountsShown ? "eye" : "eye.slash")
        }
        .contentTransition(.symbolEffect(.replace))
        .animation(.smooth, value: store.amountsShown)
    }
}
