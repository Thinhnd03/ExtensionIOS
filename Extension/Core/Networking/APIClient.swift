import Foundation

/// Where the app talks to: the same API as the web, through the thinhnd.id.vn Worker (never Render directly).
nonisolated enum AppConfig {
    static let site = URL(string: "https://thinhnd.id.vn")!
    static let api = URL(string: "https://thinhnd.id.vn/api/v1")!
    /// The app's URL scheme (Info.plist), where Facebook's answer comes back.
    static let scheme = "vtkext"

    /// A link of the API ("/api/v1/chat/tg/..." for Telegram pictures) or of another site, as a full URL.
    static func url(_ text: String?) -> URL? {
        guard let text, !text.isEmpty else { return nil }
        return URL(string: text, relativeTo: site)?.absoluteURL
    }
}

/// An answer with nothing in it (204).
nonisolated struct Empty: Decodable, Sendable {}

/// The API's calls. Keeps the access token in memory and the refresh token in the Keychain; an access token that
/// expired is renewed once (several calls at once share the same renewal), and a refused renewal signs out.
final class APIClient {
    enum Renewal { case ok(User), signedOut, offline }

    private let session: URLSession
    private var accessToken: String?
    private var accessUntil = Date.distantPast
    private var renewal: Task<Renewal, Never>?
    /// Called when the server ended the sign-in (refresh refused): the app shows the sign-in screen.
    var onSignedOut: (() -> Void)?

    private static let refreshKey = "refreshToken"

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.httpAdditionalHeaders = ["X-Ext-Client": "ios", "Accept": "application/json"]
        config.httpCookieStorage = nil // nothing of the web's cookies: the app's sign-in is the Keychain token
        config.httpShouldSetCookies = false
        session = URLSession(configuration: config)
    }

    var hasSignIn: Bool { Keychain.read(Self.refreshKey) != nil }
    /// An access token that has not expired yet (no renewal needed).
    var hasValidAccess: Bool { accessToken != nil && accessUntil > .now }

    // ---- sign-in ----

    /// A sign-in answer (register, login, refresh, new password): keeps its tokens.
    func keep(_ s: SignIn) {
        accessToken = s.accessToken
        accessUntil = Date.now.addingTimeInterval(TimeInterval(s.expiresIn - 60))
        Keychain.write(Self.refreshKey, s.refreshToken)
    }

    func forget() {
        accessToken = nil
        accessUntil = .distantPast
        Keychain.write(Self.refreshKey, nil)
    }

    /// A new access token from the refresh token (one at a time).
    func renew() async -> Renewal {
        if let renewal { return await renewal.value }
        let task = Task { await self.doRenew() }
        renewal = task
        let result = await task.value
        renewal = nil
        return result
    }

    private func doRenew() async -> Renewal {
        guard let token = Keychain.read(Self.refreshKey) else { return .signedOut }
        do {
            let s: SignIn = try await send("POST", "auth/refresh", json: ["refreshToken": token], auth: false)
            keep(s)
            return .ok(s.user)
        } catch let e as APIError where e.status == 401 || e.status == 403 {
            forget()
            onSignedOut?()
            return .signedOut
        } catch {
            return .offline
        }
    }

    /// Ends this device's sign-in on the server (best effort) and here.
    func signOut() async {
        if let token = Keychain.read(Self.refreshKey) {
            let _: Empty? = try? await send("POST", "auth/logout", json: ["refreshToken": token], auth: false)
        }
        forget()
    }

    // ---- calls ----

    /// The JSON answer of *method* *path* (under /api/v1), with the access token unless *auth* is false.
    func send<T: Decodable>(
        _ method: String,
        _ path: String,
        query: [URLQueryItem] = [],
        json: (any Encodable)? = nil,
        file: (data: Data, type: String)? = nil,
        auth: Bool = true
    ) async throws -> T {
        var request = URLRequest(url: endpoint(path, query))
        request.httpMethod = method
        if let json {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSON.encoder().encode(json)
        } else if let file {
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            request.httpBody = file.data
            request.timeoutInterval = 120
        }
        let (data, status) = try await perform(request, auth: auth)
        if T.self == Empty.self, let none = Empty() as? T { return none }
        do {
            return try JSON.decoder().decode(T.self, from: data)
        } catch {
            throw APIError(code: "SERVER", status: status)
        }
    }

    /// A request for the realtime stream: signed in, no time limit of its own (the server sends a ping every 20 s).
    func authorizedRequest(_ path: String) async throws -> URLRequest {
        let token = try await validToken()
        var request = URLRequest(url: endpoint(path, []))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue("ios", forHTTPHeaderField: "X-Ext-Client")
        request.timeoutInterval = 90
        return request
    }

    private func endpoint(_ path: String, _ query: [URLQueryItem]) -> URL {
        var url = AppConfig.api.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        return url
    }

    private func validToken() async throws -> String {
        if let accessToken, accessUntil > .now { return accessToken }
        switch await renew() {
        case .ok: if let accessToken { return accessToken }
        case .signedOut: throw APIError.unauthorized
        case .offline: throw APIError.network
        }
        throw APIError.unauthorized
    }

    private func perform(_ original: URLRequest, auth: Bool, retried: Bool = false) async throws -> (Data, Int) {
        var request = original
        if auth { request.setValue("Bearer \(try await validToken())", forHTTPHeaderField: "Authorization") }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            if error.isCancellation { throw CancellationError() }
            throw APIError.network
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if (200..<300).contains(status) { return (data, status) }
        if status == 401, auth, !retried {
            accessUntil = .distantPast // the token was refused: renew it once
            return try await perform(original, auth: auth, retried: true)
        }
        throw Self.error(from: data, status: status)
    }

    private static func error(from data: Data, status: Int) -> APIError {
        struct Body: Decodable { struct Inner: Decodable { var code: String? }; var error: Inner? }
        if let code = (try? JSONDecoder().decode(Body.self, from: data))?.error?.code, !code.isEmpty {
            return APIError(code: code, status: status)
        }
        return APIError(code: status >= 500 ? "SERVER" : "VALIDATION", status: status)
    }
}
