import Foundation

/// Amounts of VND as the app's language writes them ("1.234.000 ₫", "₫1,234,000").
enum Money {
    static func text(_ amount: Int, _ locale: Locale) -> String {
        amount.formatted(.currency(code: "VND").locale(locale))
    }
}
