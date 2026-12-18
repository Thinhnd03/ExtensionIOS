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
    var size: CGFloat = 44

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
        .frame(maxWidth: 420)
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
