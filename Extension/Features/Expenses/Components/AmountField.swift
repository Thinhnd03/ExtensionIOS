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
/// Its focus belongs to the screen, which puts the bar above the number pad (`amountKeyboard`): declared in a row
/// of a list, that bar showed only now and then (rows are made lazily).
struct AmountField: View {
    let prompt: LocalizedStringKey
    @Binding var amount: Int?
    /// The screen's focus for this field.
    let focus: FocusState<Bool>.Binding
    /// The keyboard comes up by itself when the field is first shown.
    var autofocus = false
    @Environment(\.locale) private var locale
    @State private var text = ""
    /// Done once: a list shows its rows again when scrolled back (onAppear again), and the keyboard put away must stay
    /// away.
    @State private var autofocused = false

    var body: some View {
        HStack(spacing: Space.s) {
            TextField(prompt, text: $text)
                .keyboardType(.numberPad)
                .font(.title2.weight(.semibold).monospacedDigit())
                .focused(focus)
            Text(verbatim: "₫")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .onChange(of: text) { _, new in
            let digits = String(new.filter { $0.isASCII && $0.isNumber }.prefix(Self.maxDigits))
            let value = Int(digits)
            let shown = value.map { $0.formatted(.number.locale(locale)) } ?? ""
            if shown != new { text = shown }
            if amount != value { amount = value }
        }
        // the amount changed from outside (zeros added, emptied after a save): the field follows
        .onChange(of: amount) { _, new in
            let typed = Int(String(text.filter { $0.isASCII && $0.isNumber }.prefix(Self.maxDigits)))
            if typed != new { text = new.map { $0.formatted(.number.locale(locale)) } ?? "" }
        }
        .onAppear {
            text = amount.map { $0.formatted(.number.locale(locale)) } ?? ""
            if autofocus, !autofocused {
                autofocused = true
                focus.wrappedValue = true
            }
        }
    }

    static let maxDigits = 13

    /// *count* zeros after *amount* (nothing when there is no amount yet, or it is 0; 13 digits at most).
    static func appendingZeros(_ count: Int, to amount: Int?) -> Int? {
        guard let amount, amount > 0 else { return amount }
        return Int(String((String(amount) + String(repeating: "0", count: count)).prefix(maxDigits)))
    }
}

extension View {
    /// The bar above the number pad while the amount is being typed: 00 / 000 / 0000 after it (amounts end in zeros:
    /// written faster) and the button that puts the keyboard away (the pad has no return key). On the screen, never
    /// in a row of its list.
    func amountKeyboard(focused: Bool, amount: Binding<Int?>, hide: @escaping () -> Void) -> some View {
        toolbar {
            if focused {
                ToolbarItemGroup(placement: .keyboard) {
                    ForEach([2, 3, 4], id: \.self) { n in
                        Button {
                            amount.wrappedValue = AmountField.appendingZeros(n, to: amount.wrappedValue)
                        } label: {
                            Text(verbatim: String(repeating: "0", count: n))
                                .font(.body.weight(.semibold).monospacedDigit())
                        }
                        .disabled((amount.wrappedValue ?? 0) == 0)
                        .accessibilityLabel(Text("Thêm \(n) số 0"))
                    }
                    Spacer()
                    Button("Ẩn bàn phím", systemImage: "keyboard.chevron.compact.down", action: hide)
                }
            }
        }
    }
}
