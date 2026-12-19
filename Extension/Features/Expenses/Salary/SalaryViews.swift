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

/// The colors of the two amounts, the same everywhere (totals, chart, months).
enum SalaryColors {
    static let salary = Color.green
    static let home = Color.orange
}

/// The eye that shows or hides every amount of a screen (hidden as *** until tapped).
struct AmountsEye: View {
    @Binding var hidden: Bool

    var body: some View {
        Button {
            withAnimation(.smooth) { hidden.toggle() }
        } label: {
            Label(
                hidden ? LocalizedStringKey("Hiện số tiền") : LocalizedStringKey("Ẩn số tiền"),
                systemImage: hidden ? "eye.slash" : "eye")
        }
        .contentTransition(.symbolEffect(.replace))
    }
}

extension View {
    /// Hidden again when the screen closes or the app leaves the foreground (also out of the app switcher's picture).
    func hidesAmounts(_ hidden: Binding<Bool>) -> some View {
        modifier(HidesAmounts(hidden: hidden))
    }
}

private struct HidesAmounts: ViewModifier {
    @Binding var hidden: Bool
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .onChange(of: phase) { if phase != .active { hidden = true } }
            .onDisappear { hidden = true }
    }
}
