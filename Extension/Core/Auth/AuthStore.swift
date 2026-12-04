import Foundation
import Observation

/// The signed-in account. Opens straight on the last known account (kept in UserDefaults) while the sign-in is
/// renewed in the background, so the app shows its content at once, even offline.
@Observable
final class AuthStore {
    enum Phase: Equatable { case starting, signedOut, signedIn }

    private(set) var phase: Phase = .starting
    private(set) var user: User?
    let api: APIClient

    private static let userKey = "account.user"

    init(api: APIClient) {
        self.api = api
        api.onSignedOut = { [weak self] in self?.ended() }
        if api.hasSignIn, let data = UserDefaults.standard.data(forKey: Self.userKey),
           let cached = try? JSON.decoder().decode(User.self, from: data) {
            user = cached
            phase = .signedIn
        } else if !api.hasSignIn {
            phase = .signedOut
        }
    }

    /// At launch (and when the app comes back): a fresh access token and the account as the server has it.
    func start() async {
        guard api.hasSignIn else { return ended() }
        if api.hasValidAccess, user != nil, phase == .signedIn { return }
        switch await api.renew() {
        case .ok(let fresh): signedIn(fresh)
        case .signedOut: ended()
        case .offline: if user == nil { phase = .signedOut }
        }
    }

    func signIn(email: String, password: String) async throws {
        let s: SignIn = try await api.send("POST", "auth/login", json: ["email": email, "password": password], auth: false)
        api.keep(s)
        signedIn(s.user)
    }

    func register(name: String, email: String, password: String) async throws {
        let s: SignIn = try await api.send(
            "POST", "auth/register", json: ["displayName": name, "email": email, "password": password], auth: false)
        api.keep(s)
        signedIn(s.user)
    }

    /// The account again (after paying for Chat, the plan's end may have changed).
    func reload() async {
        struct Me: Decodable { var user: User }
        if let me: Me = try? await api.send("GET", "auth/me") { signedIn(me.user) }
    }

    func rename(_ name: String) async throws {
        struct Me: Decodable { var user: User }
        let me: Me = try await api.send("PATCH", "auth/me", json: ["displayName": name])
        signedIn(me.user)
    }

    /// New password: every other device is signed out, this one keeps going with a new sign-in.
    func changePassword(current: String, new: String) async throws {
        let s: SignIn = try await api.send("POST", "auth/password", json: ["currentPassword": current, "newPassword": new])
        api.keep(s)
        signedIn(s.user)
    }

    func signOut() async {
        await api.signOut()
        ended()
    }

    /// Every device signed out, this one too.
    func signOutEverywhere() async throws {
        let _: Empty = try await api.send("POST", "auth/logout-all")
        api.forget()
        ended()
    }

    /// The account and its Chat data deleted for good.
    func deleteAccount(password: String) async throws {
        let _: Empty = try await api.send("DELETE", "auth/me", json: ["password": password])
        api.forget()
        ended()
    }

    private func signedIn(_ fresh: User) {
        user = fresh
        phase = .signedIn
        if let data = try? JSON.encoder().encode(fresh) { UserDefaults.standard.set(data, forKey: Self.userKey) }
    }

    private func ended() {
        user = nil
        phase = .signedOut
        UserDefaults.standard.removeObject(forKey: Self.userKey)
        Cache.clearAll()
    }
}
