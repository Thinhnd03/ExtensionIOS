import Foundation

/// The realtime stream of Chat (GET /api/v1/chat/events, text/event-stream), read only while the app is in the
/// foreground. The server ends it every 10 minutes; it reconnects at once with a fresh token, and after each
/// reconnection asks the app to read again what it may have missed (.reload).
final class EventStream {
    enum State: Equatable { case connecting, live, offline }

    private var task: Task<Void, Never>?
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 90 // between two bytes: the server pings every 20 s
        config.timeoutIntervalForResource = 15 * 60
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    var isRunning: Bool { task != nil }
    /// Connected once already (this sign-in): every later connection, after a cut or the app's return to the
    /// foreground, asks for a .reload of what may have been missed.
    private var connectedBefore = false

    func start(
        api: APIClient,
        onState: @escaping (State) -> Void,
        onLocked: @escaping () -> Void,
        onEvent: @escaping (ChatEvent) -> Void
    ) {
        guard task == nil else { return }
        task = Task { [session, weak self] in
            guard let self else { return }
            var failures = 0
            while !Task.isCancelled {
                onState(.connecting)
                do {
                    let request = try await api.authorizedRequest("chat/events")
                    let (bytes, response) = try await session.bytes(for: request)
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    if status == 401 {
                        if case .signedOut = await api.renew() { break }
                        continue
                    }
                    if status == 403 { onLocked(); break }
                    guard status == 200 else { throw APIError(code: "SERVER", status: status) }
                    onState(.live)
                    failures = 0
                    if self.connectedBefore { onEvent(.reload) }
                    self.connectedBefore = true
                    let decoder = JSON.decoder()
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data:") else { continue }
                        let payload = Data(line.dropFirst(5).trimmingCharacters(in: .whitespaces).utf8)
                        if let event = try? decoder.decode(ChatEvent.self, from: payload) { onEvent(event) }
                    }
                } catch {
                    if error.isCancellation || Task.isCancelled { break }
                    failures += 1
                }
                if Task.isCancelled { break }
                onState(.offline)
                // 1 s, 2 s, 4 s ... up to 30 s between attempts while the network or the server is down
                let wait = failures == 0 ? 0.3 : min(30, pow(2, Double(failures - 1)))
                try? await Task.sleep(for: .seconds(wait))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}
