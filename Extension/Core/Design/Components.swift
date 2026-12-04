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
        let letters = name.split(separator: " ").suffix(2).compactMap(\.first).map(String.init).joined().uppercased()
        // the same color for a name on every launch (hashValue changes per launch)
        let hue = Double(name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 360 }) / 360
        return Circle()
            .fill(Color(hue: hue, saturation: 0.45, brightness: 0.85).gradient)
            .overlay {
                Text(letters.isEmpty ? "?" : letters)
                    .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            }
    }
}

/// The small mark of the platform a conversation is on.
struct ProviderMark: View {
    let provider: Provider
    var size: CGFloat = 18

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay { symbol.foregroundStyle(.white) }
            .overlay { Circle().strokeBorder(Color(.systemBackground), lineWidth: size > 20 ? 0 : 1.5) }
            .accessibilityLabel(provider.title)
    }

    private var color: Color {
        switch provider {
        case .facebook: Color(red: 0.03, green: 0.40, blue: 1.0)
        case .telegram: Color(red: 0.16, green: 0.63, blue: 0.89)
        case .zalo: Color(red: 0.0, green: 0.41, blue: 0.95)
        }
    }

    @ViewBuilder private var symbol: some View {
        switch provider {
        case .facebook: Text(verbatim: "f").font(.system(size: size * 0.7, weight: .heavy, design: .rounded))
        case .telegram: Image(systemName: "paperplane.fill").font(.system(size: size * 0.45, weight: .bold))
        case .zalo: Text(verbatim: "Z").font(.system(size: size * 0.58, weight: .heavy, design: .rounded))
        }
    }
}

/// A tag as a small colored capsule.
struct TagChip: View {
    let tag: Tag

    var body: some View {
        Text(tag.name)
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, Space.s)
            .padding(.vertical, Space.xxs)
            .foregroundStyle(Color(hex: tag.color))
            .background(Color(hex: tag.color).opacity(0.15), in: .capsule)
    }
}

/// When something happened, as Messages shows it: the time today, "Hôm qua", the weekday this week, else the date.
enum When {
    static func short(_ date: Date, now: Date = .now) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
        if cal.isDateInYesterday(date) { return String(localized: "Hôm qua") }
        if let days = cal.dateComponents([.day], from: date, to: now).day, days < 7 {
            return date.formatted(.dateTime.weekday(.wide))
        }
        return date.formatted(date: .numeric, time: .omitted)
    }

    /// The line above a day's first message ("Hôm nay", "Thứ Hai, 1 thg 12"...).
    static func day(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return String(localized: "Hôm nay") }
        if cal.isDateInYesterday(date) { return String(localized: "Hôm qua") }
        return date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }
}

/// A full-screen message (empty list, error, locked) in the system's own style.
struct EmptyState: View {
    let title: LocalizedStringKey
    let symbol: String
    var text: String?
    var action: (title: LocalizedStringKey, run: () -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            if let text { Text(text) }
        } actions: {
            if let action {
                Button(action.title, action: action.run)
                    .buttonStyle(.glassProminent)
            }
        }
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
