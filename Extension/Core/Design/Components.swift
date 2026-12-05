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

/// The small mark of the platform a conversation is on.
struct ProviderMark: View {
    let provider: Provider
    var size: CGFloat = 18
    /// On a picture: a ring of the screen's background sets it off.
    var ring = false

    var body: some View {
        // the platform's own logo (vector, Assets.xcassets)
        Image(provider.logo)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(shape)
            .background {
                if ring { shape.fill(Color(.systemBackground)).padding(-2) }
            }
            .accessibilityLabel(provider.title)
    }

    /// Facebook and Telegram are round; Zalo's logo is a rounded square.
    private var shape: AnyShape {
        provider == .zalo ? AnyShape(.rect(cornerRadius: size * 0.3, style: .continuous)) : AnyShape(.circle)
    }
}

/// A tag as a small capsule filled with its color, its name in white or black (whichever reads better).
struct TagChip: View {
    let tag: Tag

    var body: some View {
        Text(tag.name)
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, Space.s)
            .padding(.vertical, Space.xxs)
            .foregroundStyle(Color.readable(onHex: tag.color))
            .background(Color(hex: tag.color), in: .capsule)
    }
}

/// When something happened, as Messages shows it: the time today, "Hôm qua", the weekday this week, else the date.
enum When {
    static func short(_ date: Date, now: Date = .now) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
        if cal.isDateInYesterday(date) { return String(localized: "Hôm qua", bundle: .app) }
        if let days = cal.dateComponents([.day], from: date, to: now).day, days < 7 {
            return date.formatted(.dateTime.weekday(.wide))
        }
        return date.formatted(date: .numeric, time: .omitted)
    }

    /// The line above a day's first message ("Hôm nay", "Thứ Hai, 1 thg 12"...).
    static func day(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return String(localized: "Hôm nay", bundle: .app) }
        if cal.isDateInYesterday(date) { return String(localized: "Hôm qua", bundle: .app) }
        return date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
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
