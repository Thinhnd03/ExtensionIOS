import SwiftUI
import UIKit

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
/// Above its number pad, always: 00 / 000 / 0000 after the amount (amounts end in zeros: written faster) and the button
/// that puts the keyboard away (the pad has no return key). That bar is the field's own (UIKit's input accessory): a
/// SwiftUI keyboard toolbar showed only now and then.
struct AmountField: View {
    @Binding var amount: Int?
    /// The keyboard comes up by itself when the field is first shown.
    var autofocus = false
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var phase
    @State private var text = ""
    @State private var focused = false
    /// Done once: a list shows its rows again when scrolled back (onAppear again), and the keyboard put away must stay
    /// away.
    @State private var autofocused = false

    var body: some View {
        HStack(spacing: Space.s) {
            AmountTextField(text: $text, focused: $focused, canAddZeros: !digits.isEmpty, addZeros: appendZeros)
            Text(verbatim: "₫")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .onChange(of: text) { _, new in
            let typed = String(new.filter { $0.isASCII && $0.isNumber }.prefix(Self.maxDigits))
            let value = Int(typed)
            let shown = value.map { $0.formatted(.number.locale(locale)) } ?? ""
            if shown != new { text = shown }
            if amount != value { amount = value }
        }
        // the amount changed from outside (emptied after a save): the field follows
        .onChange(of: amount) { _, new in
            let typed = Int(String(text.filter { $0.isASCII && $0.isNumber }.prefix(Self.maxDigits)))
            if typed != new { text = new.map { $0.formatted(.number.locale(locale)) } ?? "" }
        }
        .onAppear {
            text = amount.map { $0.formatted(.number.locale(locale)) } ?? ""
            focusFirstTime()
        }
        // opened while Face ID's panel was still up (the app not active yet): the keyboard waits for the app
        .onChange(of: phase) { focusFirstTime() }
    }

    /// The keyboard up by itself, once, and only in an active app: before, iOS showed the bar above the number pad
    /// alone at the bottom of the screen, with no keyboard under it.
    private func focusFirstTime() {
        guard autofocus, !autofocused, phase == .active else { return }
        autofocused = true
        focused = true
    }

    private static let maxDigits = 13

    /// The digits typed (no grouping marks); "" when none, or only zeros.
    private var digits: String {
        let d = text.filter { $0.isASCII && $0.isNumber }
        return d.allSatisfy { $0 == "0" } ? "" : d
    }

    /// *count* zeros after the amount typed (13 digits at most).
    private func appendZeros(_ count: Int) {
        guard !digits.isEmpty else { return }
        text = String((digits + String(repeating: "0", count: count)).prefix(Self.maxDigits))
    }
}

/// The text field itself (UIKit): the number pad, and the bar above it as its input accessory, so it comes up with
/// the keyboard every time.
private struct AmountTextField: UIViewRepresentable {
    @Binding var text: String
    @Binding var focused: Bool
    let canAddZeros: Bool
    let addZeros: (Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> FieldView {
        let field = FieldView()
        field.keyboardType = .numberPad
        field.placeholder = "0"
        let size = UIFont.preferredFont(forTextStyle: .title2).pointSize
        field.font = UIFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.inputAccessoryView = context.coordinator.bar.view
        return field
    }

    func updateUIView(_ field: FieldView, context: Context) {
        context.coordinator.parent = self
        if field.text != text { field.text = text }
        context.coordinator.bar.rootView = KeyboardBar(
            canAddZeros: canAddZeros, addZeros: addZeros, hide: { focused = false })
        field.wantsFocus = focused
        if focused, !field.isFirstResponder, field.window != nil {
            Task { _ = field.becomeFirstResponder() }
        } else if !focused, field.isFirstResponder {
            _ = field.resignFirstResponder()
        }
    }

    /// Takes the focus as soon as it is in a window, when asked before (the keyboard up as the screen opens).
    final class FieldView: UITextField {
        var wantsFocus = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if wantsFocus, window != nil, UIApplication.shared.applicationState == .active { _ = becomeFirstResponder() }
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: AmountTextField
        /// The bar above the number pad (its height: a field and a little room).
        let bar: UIHostingController<KeyboardBar>

        init(_ parent: AmountTextField) {
            let host = UIHostingController(rootView: KeyboardBar(canAddZeros: false, addZeros: { _ in }, hide: {}))
            host.view.backgroundColor = .clear
            host.safeAreaRegions = [] // laid out in its own height, with no room added for the screen's edges
            host.view.frame = CGRect(x: 0, y: 0, width: 0, height: Size.field + Space.s)
            host.view.autoresizingMask = .flexibleWidth
            self.parent = parent
            bar = host
            super.init()
        }

        @objc func changed(_ field: UITextField) {
            parent.text = field.text ?? ""
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            if !parent.focused { parent.focused = true }
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            if parent.focused { parent.focused = false }
        }
    }
}

/// Above the number pad: 00 / 000 / 0000 (faded while there is no amount) and the keyboard away, in glass.
private struct KeyboardBar: View {
    let canAddZeros: Bool
    let addZeros: (Int) -> Void
    let hide: () -> Void

    var body: some View {
        HStack(spacing: Space.s) {
            ForEach([2, 3, 4], id: \.self) { n in
                Button { addZeros(n) } label: {
                    Text(verbatim: String(repeating: "0", count: n))
                        .font(.body.weight(.semibold).monospacedDigit())
                }
                .buttonStyle(.glass)
                .disabled(!canAddZeros)
                .accessibilityLabel(Text("Thêm \(n) số 0"))
            }
            Spacer(minLength: Space.s)
            Button(action: hide) {
                Image(systemName: "keyboard.chevron.compact.down")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(.glass)
            .accessibilityLabel(Text("Ẩn bàn phím"))
        }
        .controlSize(.large)
        .padding(.horizontal, Space.s)
        .frame(maxHeight: .infinity)
    }
}
