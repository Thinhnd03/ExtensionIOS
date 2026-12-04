import Foundation

/// An error answer of the API ({error: {code}}), or NETWORK when it could not be reached.
nonisolated struct APIError: Error, Sendable, Equatable {
    var code: String
    var status: Int = 0

    static let network = APIError(code: "NETWORK")
    static let server = APIError(code: "SERVER")
    static let unauthorized = APIError(code: "UNAUTHORIZED", status: 401)

    /// The text shown to the person, in the language picked in the app (Localizable.xcstrings: "error.<CODE>").
    var message: String { Self.text(for: code) }

    static func text(for code: String) -> String {
        let key = "error.\(code)"
        let text = Bundle.app.localizedString(forKey: key, value: nil, table: nil)
        if text != key { return text }
        return Bundle.app.localizedString(forKey: "error.GENERIC", value: nil, table: nil)
    }
}

extension Error {
    /// The text to show for any error (an APIError's own, else the generic one).
    var shownText: String {
        if let e = self as? APIError { return e.message }
        if self is URLError { return APIError.network.message }
        return APIError.text(for: "GENERIC")
    }

    /// The person cancelled (a closed screen, a cancelled sign-in): nothing to show.
    var isCancellation: Bool {
        if self is CancellationError { return true }
        if let u = self as? URLError, u.code == .cancelled { return true }
        return false
    }
}
