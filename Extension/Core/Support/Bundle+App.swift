import Foundation

extension Bundle {
    /// The version people see ("1.0.3"), without the build number.
    var version: String {
        infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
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
