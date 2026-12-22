@preconcurrency import AVFoundation
import Foundation
@preconcurrency import Network

/// One connection to the PC, on a queue of its own (PROTOCOL.md, "Handshake"):
///
/// - every address of the PC is tried at once (its last addresses and its Bonjour name; its Tailscale address a moment
///   later, so on the same network the direct way gets in): the first the PC answers goes on and the others are
///   cancelled before they say who they are, so an old address never makes the phone wait and the PC never sees this
///   phone twice (it would let the newest in and drop the first: "replaced");
/// - each try says hello, checks it reached the right PC (its id), derives the keys and waits for WELCOME;
/// - live: the phone's mouse and keys are sealed and sent, the PC's messages opened; the screen (H.264) is decoded
///   straight into the picture's renderer; the rest goes to the session (`Event`);
/// - a ping every second; nothing heard for `silence` (out of range, the PC asleep): lost.
///
/// A link is used once: the session makes a new one to reconnect.
nonisolated final class RemoteLink: @unchecked Sendable {
    struct Plan: Sendable {
        /// The PC's id: a try that reaches another PC (an old address now someone else's) is dropped.
        let pc: Data
        let mode: RemoteProtocol.Mode
        /// The phone's key (paired) or the QR code's secret (pairing).
        let secret: Data
        let device: Data
        /// This phone's name, shown on the PC.
        let name: String
        /// Where it may be on this network.
        let near: [NWEndpoint]
        /// Its Tailscale address: from any network.
        let away: [NWEndpoint]
    }

    enum Failure: Equatable, Sendable {
        /// No address answered in time (the PC off, asleep, or on another network).
        case unreachable
        /// iOS does not let the app reach the local network (Settings → Extension → Local Network).
        case localNetworkDenied
        case refused(RemoteProtocol.Status)
        /// The PC closed during the handshake: the secret is wrong (an old QR code, a key the PC no longer has).
        case rejected
    }

    enum Event: Sendable {
        /// In; `host`: the address that worked (kept first for next time).
        case welcome(RemoteWelcome, host: String?)
        case failed(Failure)
        case cursor(x: Double, y: Double, visible: Bool)
        /// The cursor's picture: its size and hot spot in the PC's pixels, RGBA rows (straight alpha).
        case shape(width: Int, height: Int, hotX: Int, hotY: Int, rgba: Data)
        case locked(Bool)
        case bye(RemoteProtocol.ByeReason)
        /// The live connection was lost (silence, the network changed, closed).
        case lost
    }

    private static let attemptTimeout: TimeInterval = 4
    /// Through Tailscale: over 4G/5G the first answer may take a while.
    private static let awayTimeout: TimeInterval = 6
    /// The direct ways go first by this much.
    private static let headStart: TimeInterval = 0.4
    private static let silence: TimeInterval = 4
    /// No picture shown for this long: a fresh stream is asked for (at most this often).
    private static let pictureTimeout: TimeInterval = 3

    private let queue = DispatchQueue(label: "vn.id.thinhnd.extension.remote", qos: .userInteractive)
    private let plan: Plan
    private let video: VideoStream
    private let onEvent: @Sendable (Event) -> Void
    private var attempts: [Attempt] = []
    private var live: Attempt?
    private var ended = false
    /// What the tries ran into (for the failure reported when none got in).
    private var denied = false
    private var rejected = false
    private var timer: DispatchSourceTimer?
    private var heardAt = Date()
    private var keyAskedAt = Date.distantPast

    init(plan: Plan, renderer: AVSampleBufferVideoRenderer, onEvent: @escaping @Sendable (Event) -> Void) {
        self.plan = plan
        video = VideoStream(renderer: renderer)
        self.onEvent = onEvent
    }

    private static func parameters(away: Bool) -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.connectionTimeout = Int(away ? awayTimeout : attemptTimeout)
        let parameters = NWParameters(tls: nil, tcp: tcp)
        // an address of the local network is never tried over cellular; Tailscale's goes over any network
        if !away { parameters.prohibitedInterfaceTypes = [.cellular] }
        parameters.serviceClass = .interactiveVideo
        return parameters
    }

    func start() {
        queue.async { [self] in
            for endpoint in plan.near { add(endpoint, away: false).connection.start(queue: queue) }
            let away = plan.away.map { add($0, away: true) }
            if attempts.isEmpty { return fail(.unreachable) }
            if !away.isEmpty {
                queue.asyncAfter(deadline: .now() + Self.headStart) { [weak self] in
                    guard let self, self.live == nil, !self.ended else { return }
                    for attempt in away { attempt.connection.start(queue: self.queue) }
                }
            }
            queue.asyncAfter(deadline: .now() + (away.isEmpty ? Self.attemptTimeout : Self.awayTimeout)) {
                [weak self] in
                guard let self, self.live == nil, !self.ended else { return }
                self.fail(self.failure)
            }
        }
    }

    /// A try at *endpoint*, not started yet.
    private func add(_ endpoint: NWEndpoint, away: Bool) -> Attempt {
        let attempt = Attempt(NWConnection(to: endpoint, using: Self.parameters(away: away)))
        attempt.connection.stateUpdateHandler = { [weak self, weak attempt] state in
            guard let self, let attempt else { return }
            self.changed(attempt, state)
        }
        attempts.append(attempt)
        return attempt
    }

    /// One message to the PC (dropped when not connected: nothing piles up).
    func send(_ kind: UInt8, _ payload: Data = Data()) {
        queue.async { [self] in
            guard let live, !ended, let sealed = try? live.outbound?.seal(RemoteProtocol.message(kind, payload))
            else { return }
            live.connection.send(content: RemoteProtocol.record(sealed), completion: .idempotent)
        }
    }

    /// Closed here, without an event; `sayBye`: the PC is told first, so it lets go of the mouse at once.
    func close(sayBye: Bool) {
        queue.async { [self] in
            guard !ended else { return }
            ended = true
            if sayBye, let live, let sealed = try? live.outbound?.seal(RemoteProtocol.message(RemoteProtocol.bye)) {
                live.connection.send(
                    content: RemoteProtocol.record(sealed),
                    completion: .contentProcessed { [weak self] _ in self?.teardown() })
                // the BYE gets a moment, not more
                queue.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.teardown() }
            } else {
                teardown()
            }
        }
    }

    // ---- the tries ----

    private var failure: Failure {
        rejected ? .rejected : denied ? .localNetworkDenied : .unreachable
    }

    private func changed(_ attempt: Attempt, _ state: NWConnection.State) {
        guard !ended else { return }
        switch state {
        case .ready where attempt.stage == .hello && !attempt.started:
            attempt.started = true
            let hello = RemoteProtocol.clientHello(mode: plan.mode, device: plan.device, nonce: attempt.nonce)
            attempt.connection.send(content: RemoteProtocol.record(hello), completion: .idempotent)
            receive(attempt)
        case .waiting:
            // Network keeps trying by itself (the Wi-Fi may come back); only the reason is noted
            if attempt.connection.currentPath?.unsatisfiedReason == .localNetworkDenied { denied = true }
            if attempt === live { lose() }
        case .failed:
            if attempt === live { lose() } else { drop(attempt) }
        default:
            break
        }
    }

    private func receive(_ attempt: Attempt) {
        attempt.connection.receive(minimumIncompleteLength: 1, maximumLength: 256 * 1024) {
            [weak self, weak attempt] data, _, complete, error in
            guard let self, let attempt, !self.ended else { return }
            if let data, !data.isEmpty {
                attempt.buffer.append(contentsOf: data)
                self.process(attempt)
            }
            guard !self.ended, attempt.connection.state != .cancelled else { return }
            if error != nil || complete {
                self.closed(attempt)
            } else {
                self.receive(attempt)
            }
        }
    }

    /// Every whole record received.
    private func process(_ attempt: Attempt) {
        while !ended, attempt.connection.state != .cancelled {
            guard let record = attempt.nextRecord() else { return }
            switch attempt.stage {
            case .hello: serverHello(record, attempt)
            case .welcome: welcome(record, attempt)
            case .live: message(record, attempt)
            }
        }
    }

    private func serverHello(_ record: Data, _ attempt: Attempt) {
        guard let hello = RemoteServerHello(record) else { return drop(attempt) }
        guard hello.status == .ok else { return fail(.refused(hello.status)) }
        // an address that is now another PC's: not this one
        guard hello.pc == plan.pc else { return drop(attempt) }
        // another address got this far first: only one try ever logs in, so the PC never replaces this phone with
        // itself
        guard live == nil, !attempts.contains(where: { $0 !== attempt && $0.stage != .hello }) else {
            return drop(attempt)
        }
        let keys = RemoteKeys(
            secret: plan.secret, phoneNonce: attempt.nonce, pcNonce: hello.nonce, device: plan.device, pc: hello.pc)
        attempt.outbound = RemoteCipher(keys.phoneToPC)
        attempt.inbound = RemoteCipher(keys.pcToPhone)
        attempt.stage = .welcome
        let body = (try? JSONEncoder().encode(["name": plan.name])) ?? Data()
        guard let sealed = try? attempt.outbound?.seal(RemoteProtocol.message(RemoteProtocol.hello, body)) else {
            return drop(attempt)
        }
        attempt.connection.send(content: RemoteProtocol.record(sealed), completion: .idempotent)
    }

    private func welcome(_ record: Data, _ attempt: Attempt) {
        guard let plain = try? attempt.inbound?.open(record), plain.first == RemoteProtocol.welcome,
              let welcome = try? JSONDecoder().decode(RemoteWelcome.self, from: plain.dropFirst())
        else {
            rejected = true
            return drop(attempt)
        }
        guard live == nil else { return drop(attempt) }
        // in: the other tries are dropped
        attempt.stage = .live
        live = attempt
        for other in attempts where other !== attempt { cancel(other) }
        attempts = [attempt]
        heardAt = Date()
        video.shownAt = Date()
        startTimer()
        onEvent(.welcome(welcome, host: Self.host(of: attempt.connection)))
    }

    private func message(_ record: Data, _ attempt: Attempt) {
        guard let plain = try? attempt.inbound?.open(record), let kind = plain.first else { return lose() }
        heardAt = Date()
        let payload = plain.dropFirst()
        switch kind {
        case RemoteProtocol.video:
            video.feed(payload)
        case RemoteProtocol.cursor where payload.count >= 9:
            onEvent(.cursor(
                x: Double(RemoteProtocol.float(payload, at: 0)), y: Double(RemoteProtocol.float(payload, at: 4)),
                visible: payload[payload.startIndex + 8] != 0))
        case RemoteProtocol.shape where payload.count >= 8:
            let start = payload.startIndex
            let number = { (at: Int) in Int(payload[start + at]) << 8 | Int(payload[start + at + 1]) }
            let (width, height) = (number(0), number(2))
            guard width > 0, height > 0, payload.count == 8 + width * height * 4 else { return }
            onEvent(.shape(width: width, height: height, hotX: number(4), hotY: number(6),
                           rgba: Data(payload.dropFirst(8))))
        case RemoteProtocol.locked where !payload.isEmpty:
            onEvent(.locked(payload[payload.startIndex] != 0))
        case RemoteProtocol.pcBye:
            let reason = payload.first.flatMap { RemoteProtocol.ByeReason(rawValue: $0) } ?? .disconnected
            ended = true
            teardown()
            onEvent(.bye(reason))
        default:
            break // PONG (heard: enough), or a newer message this version does not know
        }
    }

    /// The other side closed or the receive failed.
    private func closed(_ attempt: Attempt) {
        if attempt === live {
            lose()
        } else {
            // closed after our hello was sealed: the PC could not open it (a wrong secret)
            if attempt.stage == .welcome { rejected = true }
            drop(attempt)
        }
    }

    /// Every second while live: a ping, the silence watch, and a fresh stream when the picture stopped.
    private func startTimer() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [weak self] in
            guard let self, !self.ended else { return }
            let now = Date()
            if now.timeIntervalSince(self.heardAt) > Self.silence { return self.lose() }
            self.send(RemoteProtocol.ping)
            if now.timeIntervalSince(self.video.shownAt) > Self.pictureTimeout,
               now.timeIntervalSince(self.keyAskedAt) > Self.pictureTimeout {
                self.keyAskedAt = now
                self.send(RemoteProtocol.keyframe)
            }
        }
        timer.resume()
        self.timer = timer
    }

    // ---- the end ----

    private func drop(_ attempt: Attempt) {
        cancel(attempt)
        attempts.removeAll { $0 === attempt }
        if attempts.isEmpty, live == nil, !ended { fail(failure) }
    }

    private func cancel(_ attempt: Attempt) {
        attempt.connection.stateUpdateHandler = nil
        attempt.connection.cancel()
    }

    private func fail(_ failure: Failure) {
        guard !ended else { return }
        ended = true
        teardown()
        onEvent(.failed(failure))
    }

    private func lose() {
        guard !ended else { return }
        ended = true
        teardown()
        onEvent(.lost)
    }

    private func teardown() {
        timer?.cancel()
        timer = nil
        for attempt in attempts { cancel(attempt) }
        attempts = []
        live = nil
    }

    /// The address a connection reached: an IP without the interface it went through ("%en0", "%utun4": another one
    /// next time). A link-local one is left out: it needs its interface.
    private static func host(of connection: NWConnection) -> String? {
        guard case .hostPort(let host, _) = connection.currentPath?.remoteEndpoint else { return nil }
        let address: String
        switch host {
        case .ipv4(let ip): address = "\(ip)"
        case .ipv6(let ip) where !ip.isLinkLocal: address = "\(ip)"
        default: return nil
        }
        return String(address.prefix { $0 != "%" })
    }
}

/// One try at one address: its connection, what it received, its stage and, once the PC answered, its ciphers.
private nonisolated final class Attempt: @unchecked Sendable {
    enum Stage { case hello, welcome, live }

    let connection: NWConnection
    let nonce = remoteRandom(RemoteProtocol.nonceLength)
    var stage = Stage.hello
    var started = false
    var outbound: RemoteCipher?
    var inbound: RemoteCipher?
    var buffer: [UInt8] = []
    private var head = 0

    init(_ connection: NWConnection) {
        self.connection = connection
    }

    /// The next whole record, if received (a record bigger than the protocol allows ends the connection).
    func nextRecord() -> Data? {
        guard buffer.count - head >= 4 else { return nil }
        let length = Int(buffer[head]) << 24 | Int(buffer[head + 1]) << 16 | Int(buffer[head + 2]) << 8
            | Int(buffer[head + 3])
        guard length <= RemoteProtocol.maxRecord else {
            connection.cancel()
            return nil
        }
        guard buffer.count - head - 4 >= length else { return nil }
        let record = Data(buffer[(head + 4)..<(head + 4 + length)])
        head += 4 + length
        if head == buffer.count || head > 1 << 20 {
            buffer.removeFirst(head)
            head = 0
        }
        return record
    }
}
