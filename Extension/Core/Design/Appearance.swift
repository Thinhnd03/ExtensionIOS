import SwiftUI

/// Light, dark, or as the iPhone is (Cài đặt → Giao diện).
nonisolated enum AppTheme: String, CaseIterable, Identifiable, Sendable {
    case system, light, dark

    static let key = "appearance.theme"
    var id: String { rawValue }

    /// nil: the system's.
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        }
    }
}

/// The app's language, picked in the app (or the iPhone's). Text views follow the `locale` environment; texts made
/// in code use `Bundle.app`, the .lproj of the language picked.
nonisolated enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case vi
    case en
    case zhHans = "zh-Hans"

    static let key = "appearance.language"
    var id: String { rawValue }

    static var current: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .system
    }

    /// The language actually shown: the one picked, else the first of the iPhone's languages the app has.
    var resolved: String {
        if self != .system { return rawValue }
        return Bundle.main.preferredLocalizations.first ?? "vi"
    }

    var locale: Locale { Locale(identifier: resolved) }

    /// Each language's name in itself (never translated).
    var nativeName: String? {
        switch self {
        case .system: nil
        case .vi: "Tiếng Việt"
        case .en: "English"
        case .zhHans: "简体中文"
        }
    }
}

extension Bundle {
    /// The texts of the language picked in the app.
    nonisolated static var app: Bundle {
        let language = AppLanguage.current
        guard language != .system,
              let path = Bundle.main.path(forResource: language.rawValue, ofType: "lproj"),
              let bundle = Bundle(path: path)
        else { return .main }
        return bundle
    }
}
