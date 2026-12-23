import Foundation

extension Money {
    /// Money added ("+1.000.000 ₫") or spent ("−50.000 ₫").
    static func signed(_ entry: ExpenseEntry, _ locale: Locale) -> String {
        (entry.kind == .income ? "+" : "\u{2212}") + text(entry.amount, locale)
    }

    /// The name of this month in the app's language ("Tháng 12", "December"): a new cycle's name.
    static func monthName(_ date: Date = .now, _ locale: Locale) -> String {
        let name = date.formatted(.dateTime.month(.wide).locale(locale))
        return name.prefix(1).uppercased() + name.dropFirst()
    }
}
