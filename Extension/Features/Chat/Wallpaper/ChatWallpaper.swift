import SwiftUI

/// The background of the conversations (Cài đặt → Giao diện → Hình nền khung chat): none, one of the ready-made ones
/// (a color and its icons), or one of the user's own (their icons, a color, an arrangement they can shuffle). Kept on
/// this iPhone (UserDefaults), never on the server.
nonisolated struct ChatWallpaper: Codable, Equatable, Sendable {
    /// "none", a preset's id, or "custom".
    var kind: String
    /// The custom wallpaper's icons, color and arrangement (kept when another one is picked, to come back to it).
    var symbols: [String]
    var palette: Int
    var seed: UInt32

    static let key = "chat.wallpaper"
    static let none = ChatWallpaper(kind: "none", symbols: Self.presets[0].symbols, palette: 0, seed: 1)
    /// At most this many icons in a custom wallpaper (more and none of them reads).
    static let maxSymbols = 12

    var isNone: Bool { kind == "none" }
    var isCustom: Bool { kind == "custom" }

    /// What to draw: the preset's, or the user's own; nil for none.
    var look: (palette: WallpaperPalette, symbols: [String], seed: UInt32)? {
        if isCustom, !symbols.isEmpty {
            return (WallpaperPalette.all[min(max(palette, 0), WallpaperPalette.all.count - 1)], symbols, seed)
        }
        guard let p = Self.presets.first(where: { $0.id == kind }) else { return nil }
        return (p.palette, p.symbols, p.seed)
    }

    /// The stored one (UserDefaults, as JSON); none when nothing was picked.
    static func decode(_ raw: String) -> ChatWallpaper {
        guard let data = raw.data(using: .utf8), let w = try? JSONDecoder().decode(ChatWallpaper.self, from: data)
        else { return .none }
        return w
    }

    /// Version 1.0.4 to 1.0.6 could use a photo of the user's as the wallpaper (taken out since): its file goes.
    static func removeOldPhoto() {
        try? FileManager.default.removeItem(at: URL.applicationSupportDirectory.appending(path: "chat-wallpaper.jpg"))
    }

    var encoded: String {
        (try? JSONEncoder().encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    // ---- the ready-made ones ----

    struct Preset: Identifiable, Sendable {
        let id: String
        let palette: WallpaperPalette
        let symbols: [String]
        let seed: UInt32
    }

    static let presets: [Preset] = [
        Preset(id: "meadow", palette: WallpaperPalette.all[0],
               symbols: ["leaf", "sun.max", "cloud", "bird", "tree", "ladybug", "camera.macro", "drop", "umbrella"],
               seed: 101),
        Preset(id: "ocean", palette: WallpaperPalette.all[1],
               symbols: ["fish", "sailboat", "water.waves", "tortoise", "sun.horizon", "drop", "cloud", "camera"],
               seed: 202),
        Preset(id: "sunset", palette: WallpaperPalette.all[2],
               symbols: ["heart", "star", "moon", "sparkles", "gift", "balloon", "music.note", "camera"],
               seed: 303),
        Preset(id: "night", palette: WallpaperPalette.all[3],
               symbols: ["moon.stars", "star", "sparkle", "airplane", "globe.asia.australia", "cloud", "bolt"],
               seed: 404),
        Preset(id: "tech", palette: WallpaperPalette.all[4],
               symbols: ["laptopcomputer", "iphone", "gamecontroller", "headphones", "cpu", "wifi", "keyboard",
                         "bubble.left", "paperplane"],
               seed: 505),
        Preset(id: "food", palette: WallpaperPalette.all[5],
               symbols: ["cup.and.saucer", "fork.knife", "birthday.cake", "carrot", "mug",
                         "takeoutbag.and.cup.and.straw", "flame"],
               seed: 606),
    ]

    /// Icons a custom wallpaper can use.
    static let choices = [
        "bubble.left", "paperplane", "envelope", "bell", "heart", "star", "sparkles", "moon", "sun.max", "cloud",
        "bolt", "snowflake", "umbrella", "drop", "leaf", "tree", "flame", "bird", "fish", "pawprint", "cat", "dog",
        "hare", "tortoise", "ladybug", "music.note", "headphones", "gamecontroller", "camera", "photo",
        "laptopcomputer", "iphone", "book", "pencil", "gift", "balloon", "birthday.cake", "cup.and.saucer",
        "fork.knife", "car", "bicycle", "airplane", "sailboat", "house", "tag", "globe.asia.australia",
    ]
}

/// A wallpaper's colors: a gradient for light mode, a darker one for dark mode, and the icons' color in each.
nonisolated struct WallpaperPalette: Sendable {
    let light: (top: UInt32, bottom: UInt32)
    let dark: (top: UInt32, bottom: UInt32)
    /// The icons are white on a dark color (light mode); always white in dark mode.
    let lightIconsWhite: Bool

    static let all: [WallpaperPalette] = [
        WallpaperPalette(light: (0xD4E9A8, 0x86C79A), dark: (0x1E3A24, 0x0F2416), lightIconsWhite: false), // green
        WallpaperPalette(light: (0xBFE3F5, 0x6FB2E3), dark: (0x12304A, 0x0A1C2E), lightIconsWhite: false), // blue
        WallpaperPalette(light: (0xFFD3B0, 0xF49AC1), dark: (0x4A2235, 0x2A1220), lightIconsWhite: false), // pink
        WallpaperPalette(light: (0x5B5FC7, 0x262A6B), dark: (0x23265A, 0x101233), lightIconsWhite: true), // night
        WallpaperPalette(light: (0xC9EEE6, 0x8FD3C7), dark: (0x133B36, 0x0A2420), lightIconsWhite: false), // mint
        WallpaperPalette(light: (0xFFEBC2, 0xF7C47A), dark: (0x4A3315, 0x2A1C0A), lightIconsWhite: false), // cream
    ]
}

extension Color {
    init(rgb: UInt32) {
        self.init(red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255,
                  blue: Double(rgb & 0xFF) / 255)
    }
}

/// A wallpaper drawn: its gradient (light or dark, as the screen is) and its icons. None: the screen's own background.
struct WallpaperView: View {
    let wallpaper: ChatWallpaper
    /// Icons per row (fewer in the small previews of the settings).
    var columns = 6
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let look = wallpaper.look {
            let dark = scheme == .dark
            let colors = dark ? look.palette.dark : look.palette.light
            let white = dark || look.palette.lightIconsWhite
            IconPattern(
                symbols: look.symbols, seed: look.seed, columns: columns,
                color: white ? .white : .black,
                opacity: white ? 0.08...0.2 : 0.1...0.22)
                .background(LinearGradient(
                    colors: [Color(rgb: colors.top), Color(rgb: colors.bottom)], startPoint: .top, endPoint: .bottom))
        } else {
            Color(.systemBackground)
        }
    }
}

extension ChatWallpaper {
    /// The name shown in the settings.
    var title: LocalizedStringKey {
        switch kind {
        case "none": "Không có"
        case "meadow": "Đồng cỏ"
        case "ocean": "Biển"
        case "sunset": "Hoàng hôn"
        case "night": "Đêm sao"
        case "tech": "Công nghệ"
        case "food": "Ẩm thực"
        default: "Tự chọn"
        }
    }
}
