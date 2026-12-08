import SwiftUI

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
