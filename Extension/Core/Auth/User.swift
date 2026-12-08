import Foundation

// The account as the API gives it (D:\Tool\ExtensionApi\src\auth\router.ts: publicUser), and a sign-in's answer.

nonisolated struct User: Codable, Sendable, Equatable {
    var id: String
    var email: String
    var displayName: String
    var createdAt: Date
    /// Opens the admin pages of the web (ADMIN_EMAILS); always has Chat.
    var admin: Bool
    /// Chat may be used until then (nil: not paid or not approved yet).
    var chatUntil: Date?

    var hasChat: Bool { admin || (chatUntil.map { $0 > .now } ?? false) }
}

nonisolated struct SignIn: Decodable, Sendable {
    var accessToken: String
    var expiresIn: Int
    var refreshToken: String
    var user: User
}
