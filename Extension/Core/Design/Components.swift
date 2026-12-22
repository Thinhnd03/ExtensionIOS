import SwiftUI

extension Color {
    /// "#RRGGBB" (the tags' colors).
    init(hex: String) {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let value = UInt64(digits, radix: 16) ?? 0x8E8E93
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255)
    }

    /// White or black, whichever reads better on "#RRGGBB" (the higher WCAG contrast).
    static func readable(onHex hex: String) -> Color {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let value = UInt64(digits, radix: 16) ?? 0x8E8E93
        func linear(_ c: UInt64) -> Double {
            let v = Double(c & 0xFF) / 255
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(value >> 16) + 0.7152 * linear(value >> 8) + 0.0722 * linear(value)
        let onWhite = 1.05 / (luminance + 0.05)
        let onBlack = (luminance + 0.05) / 0.05
        return onBlack > onWhite ? .black : .white
    }
}

/// A person's picture, or their initials on a color of their own while there is none.
struct Avatar: View {
    let name: String
    let url: String?
    var size: CGFloat = Size.rowAvatar

    var body: some View {
        RemoteImage(url: AppConfig.url(url), size: size) { initials }
            .frame(width: size, height: size)
            .clipShape(.circle)
            .accessibilityHidden(true)
    }

    private var initials: some View {
        let letters = Self.initials(of: name)
        // the same color for a name on every launch (hashValue changes per launch)
        let hue = Double(name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 360 }) / 360
        return Circle()
            .fill(Color(hue: hue, saturation: 0.45, brightness: 0.85).gradient)
            .overlay {
                Text(verbatim: letters.isEmpty ? "?" : letters)
                    .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            }
    }

    /// The first letter (or digit) of the name's last two words, skipping dashes, dots, emoji and the like before
    /// it ("- IT - Nhanh.vn Hải" → "NH"); words without any letter ("-", "|") do not count.
    nonisolated static func initials(of name: String) -> String {
        name.split(whereSeparator: \.isWhitespace)
            .compactMap { word in word.first(where: { $0.isLetter || $0.isNumber }) }
            .suffix(2)
            .map(String.init)
            .joined()
            .uppercased()
    }
}

/// A white symbol (or a step's *number*) on a colored rounded square, like the icons of Settings.
struct IconTile: View {
    let symbol: String
    let color: Color
    var number: Int?
    var size: CGFloat = Size.toolTile

    var body: some View {
        Group {
            if let number {
                Text(verbatim: "\(number)").font(.system(size: size / 2, weight: .bold, design: .rounded))
            } else {
                Image(systemName: symbol).font(.system(size: size / 2, weight: .semibold))
            }
        }
        .foregroundStyle(.white)
        .frame(width: size, height: size)
        .background(color.gradient, in: .rect(cornerRadius: Radius.tile(size), style: .continuous))
    }
}

/// The eye beside an amount: shows it, or hides it as ***. Only the eye takes the tap, not the whole row of the list;
/// its 44 pt target makes neither the row taller nor the room around the eye wider.
struct EyeButton: View {
    let hidden: Bool
    let show: LocalizedStringKey
    let hide: LocalizedStringKey
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            Image(systemName: hidden ? "eye.slash" : "eye")
                .frame(width: Size.control, height: Size.control)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .padding(.vertical, -Space.m)
        .padding(.horizontal, -Space.s)
        .accessibilityLabel(Text(hidden ? show : hide))
    }
}

/// A number in a small capsule (unread messages, hidden conversations).
struct CountBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(verbatim: text)
            .font(.caption2.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, Space.xs + Space.xxs)
            .frame(minWidth: Size.dot + Space.s, minHeight: Size.dot + Space.s)
            .background(color, in: .capsule)
    }
}

/// The colors of the palette to pick one from (a tag's, a category's), in a list's card.
struct PaletteGrid: View {
    @Binding var selection: String

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: Space.m) {
            ForEach(Palette.colors, id: \.self) { c in
                Button { selection = c } label: {
                    Circle()
                        .fill(Color(hex: c))
                        .frame(width: Size.swatch, height: Size.swatch)
                        .overlay {
                            if c == selection {
                                Image(systemName: "checkmark").font(.headline).foregroundStyle(Color.readable(onHex: c))
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(c == selection ? .isSelected : [])
            }
        }
        .cardInsets()
    }
}

/// The button of an empty screen: its text, its symbol, what it does.
struct EmptyAction {
    let title: LocalizedStringKey
    let symbol: String
    let run: () -> Void
}

/// A full-screen message (empty list, error, locked): a large symbol, the title, the text, then the button, each
/// with room around it (24 pt between the blocks, 8 pt between title and text).
struct EmptyState: View {
    let title: LocalizedStringKey
    let symbol: String
    var text: String?
    var action: EmptyAction?

    var body: some View {
        VStack(spacing: Space.xl) {
            Image(systemName: symbol)
                .font(.system(size: 64, weight: .light))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(spacing: Space.s) {
                Text(title)
                    .font(.title2.bold())
                if let text {
                    Text(text)
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.center)
            if let action {
                Button(action: action.run) {
                    Label(action.title, systemImage: action.symbol)
                        .font(.body.weight(.semibold))
                        .padding(.horizontal, Space.s)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
            }
        }
        .padding(.horizontal, Space.xl)
        .frame(maxWidth: Width.message)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension View {
    /// An error as a system alert, cleared when closed.
    func errorAlert(_ text: Binding<String?>) -> some View {
        alert(
            "Không thực hiện được",
            isPresented: Binding(get: { text.wrappedValue != nil }, set: { if !$0 { text.wrappedValue = nil } }),
            actions: { Button("OK", role: .cancel) {} },
            message: { Text(text.wrappedValue ?? "") })
    }
}

extension View {
    /// A finished action's message ("Xong"), cleared when closed.
    func noticeAlert(_ text: Binding<String?>) -> some View {
        alert(
            "Xong",
            isPresented: Binding(get: { text.wrappedValue != nil }, set: { if !$0 { text.wrappedValue = nil } }),
            actions: { Button("OK", role: .cancel) {} },
            message: { Text(text.wrappedValue ?? "") })
    }
}

extension View {
    /// A drawn block in a list's card (the balance, a chart, a grid): the same room on every side, lined up with the
    /// system's rows (`Space.row`).
    func cardInsets() -> some View {
        listRowInsets(EdgeInsets(top: Space.row, leading: Space.row, bottom: Space.row, trailing: Space.row))
    }
}
