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
    var autofocus = false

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
        // the number pad has no return key: a button above it puts it away
        .toolbar {
            if focused {
                ToolbarItemGroup(placement: .keyboard) {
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
            if autofocus { focused = true }
        }
    }
}

extension View {
    /// A drawn block in a list's card (the balance, a chart, a grid): the same room on every side, lined up with the
    /// system's rows (`Space.row`).
    func cardInsets() -> some View {
        listRowInsets(EdgeInsets(top: Space.row, leading: Space.row, bottom: Space.row, trailing: Space.row))
    }
}

/// A piggy bank filled from the bottom with the part of the money left (0...1): green, then orange, then red.
struct PiggyBank: View {
    let fraction: Double

    var body: some View {
        ZStack {
            PiggyShape()
                .fill(Color(.tertiarySystemFill))
            PiggyShape()
                .fill(color.gradient)
                .mask {
                    GeometryReader { g in
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            Rectangle().frame(height: g.size.height * fraction)
                        }
                    }
                }
            PiggyShape()
                .stroke(color, lineWidth: 2)
            PiggyDetails() // dark on any fill, so the eye and the slot always show
                .stroke(.black.opacity(0.45), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
        .aspectRatio(100 / 80, contentMode: .fit)
        .animation(.smooth, value: fraction)
        .accessibilityHidden(true)
    }

    private var color: Color {
        fraction > 0.5 ? .green : fraction > 0.2 ? .orange : .red
    }
}

/// The pig's outline, facing right, drawn on a 100 x 80 grid: body, snout, ear, legs, tail.
private nonisolated struct PiggyShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 100
        let sy = rect.height / 80
        func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x * sx, y: rect.minY + y * sy, width: w * sx, height: h * sy)
        }
        func rounded(_ frame: CGRect, _ radius: CGFloat) -> Path {
            Path(roundedRect: frame, cornerSize: CGSize(width: radius * sx, height: radius * sy))
        }
        var ear = Path()
        ear.move(to: CGPoint(x: rect.minX + 56 * sx, y: rect.minY + 22 * sy))
        ear.addLine(to: CGPoint(x: rect.minX + 64 * sx, y: rect.minY + 4 * sy))
        ear.addLine(to: CGPoint(x: rect.minX + 74 * sx, y: rect.minY + 24 * sy))
        ear.closeSubpath()
        // one outline (the parts joined, so the stroke goes only around the pig)
        return Path(ellipseIn: r(8, 16, 80, 54)) // body
            .union(rounded(r(82, 34, 15, 18), 6)) // snout
            .union(rounded(r(22, 58, 13, 20), 4)) // legs
            .union(rounded(r(60, 58, 13, 20), 4))
            .union(ear)
            .union(Path(ellipseIn: r(1, 34, 10, 10))) // tail
    }
}

/// The coin slot on its back and its eye.
private nonisolated struct PiggyDetails: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 100
        let sy = rect.height / 80
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + 38 * sx, y: rect.minY + 24 * sy))
        p.addLine(to: CGPoint(x: rect.minX + 54 * sx, y: rect.minY + 24 * sy))
        p.addEllipse(in: CGRect(x: rect.minX + 70 * sx, y: rect.minY + 32 * sy, width: 3 * sx, height: 3 * sy))
        return p
    }
}

/// A category's color as a round mark (with its first letter), as in the history and the pickers.
struct CategoryMark: View {
    let category: ExpenseCategory?
    var size: CGFloat = 36

    var body: some View {
        let hex = category?.color ?? "#8B8D98"
        Circle()
            .fill(Color(hex: hex).gradient)
            .frame(width: size, height: size)
            .overlay {
                Text(verbatim: String(category?.name.prefix(1) ?? "?").uppercased())
                    .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.readable(onHex: hex))
            }
            .accessibilityHidden(true)
    }
}

/// A category to pick: a capsule of its color, filled when chosen.
struct CategoryChip: View {
    let category: ExpenseCategory
    let selected: Bool

    var body: some View {
        let color = Color(hex: category.color)
        Text(category.name)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.s)
            .frame(maxWidth: .infinity)
            .foregroundStyle(selected ? Color.readable(onHex: category.color) : color)
            .background(selected ? AnyShapeStyle(color) : AnyShapeStyle(color.opacity(0.15)), in: .capsule)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
