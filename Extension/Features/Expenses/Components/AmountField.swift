import SwiftUI

/// Amounts of VND as the app's language writes them ("1.234.000 ₫", "₫1,234,000").
enum Money {
    static func text(_ amount: Int, _ locale: Locale) -> String {
        amount.formatted(.currency(code: "VND").locale(locale))
    }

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

/// A field for an amount of VND: digits only, grouped as they are typed ("1.250.000"), with the currency after it.
struct AmountField: View {
    let prompt: LocalizedStringKey
    @Binding var amount: Int?
    @Environment(\.locale) private var locale
    @State private var text = ""
    @FocusState private var focused: Bool
    /// The keyboard comes up by itself when the field is first shown.
    var autofocus = false
    /// Done once: a list shows its rows again when scrolled back (onAppear again), and the keyboard put away must stay
    /// away.
    @State private var autofocused = false

    var body: some View {
        HStack(spacing: Space.s) {
            TextField(prompt, text: $text)
                .keyboardType(.numberPad)
                .font(.title2.weight(.semibold).monospacedDigit())
                .focused($focused)
            Text(verbatim: "₫")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .onChange(of: text) { _, new in
            let digits = String(new.filter { $0.isASCII && $0.isNumber }.prefix(13))
            let value = Int(digits)
            let shown = value.map { $0.formatted(.number.locale(locale)) } ?? ""
            if shown != new { text = shown }
            if amount != value { amount = value }
        }
        // above the number pad: 00 / 000 / 0000 after what is typed (amounts end in zeros: written faster), and a
        // button to put it away (it has no return key)
        .toolbar {
            if focused {
                ToolbarItemGroup(placement: .keyboard) {
                    ForEach([2, 3, 4], id: \.self) { n in
                        Button { appendZeros(n) } label: {
                            Text(verbatim: String(repeating: "0", count: n))
                                .font(.body.weight(.semibold).monospacedDigit())
                        }
                        .disabled(digits.isEmpty)
                        .accessibilityLabel(Text("Thêm \(n) số 0"))
                    }
                    Spacer()
                    Button("Ẩn bàn phím", systemImage: "keyboard.chevron.compact.down") { focused = false }
                }
            }
        }
        // the amount changed from outside (emptied after a save): the field follows
        .onChange(of: amount) { _, new in
            let typed = Int(String(text.filter { $0.isASCII && $0.isNumber }.prefix(13)))
            if typed != new { text = new.map { $0.formatted(.number.locale(locale)) } ?? "" }
        }
        .onAppear {
            text = amount.map { $0.formatted(.number.locale(locale)) } ?? ""
            if autofocus, !autofocused {
                autofocused = true
                focused = true
            }
        }
    }

    /// The digits typed (no grouping marks); "" when none, or only zeros.
    private var digits: String {
        let d = text.filter { $0.isASCII && $0.isNumber }
        return d.allSatisfy { $0 == "0" } ? "" : d
    }

    /// *count* zeros after the amount typed (13 digits at most).
    private func appendZeros(_ count: Int) {
        guard !digits.isEmpty else { return }
        text = String((digits + String(repeating: "0", count: count)).prefix(13))
    }
}
