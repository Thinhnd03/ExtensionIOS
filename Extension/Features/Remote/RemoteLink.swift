@preconcurrency import AVFoundation
import Foundation
@preconcurrency import Network

/// One connection to the PC, on a queue of its own (PROTOCOL.md, "Handshake"):
///
/// - every address of the PC is tried at once (its last addresses and its Bonjour name), and a moment later the ways
///   from another network (the relay, its Tailscale address), so on the same network the direct way gets in: the first
///   the PC answers goes on and the others are cancelled before they say who they are, so an old address never makes the
///   phone wait and the PC never sees this phone twice (it would let the newest in and drop the first: "replaced");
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
        /// The relay: from any network too (nil: a PC whose app is older).
        let relay: RemoteRelay?
    }

    enum Failure: Equatable, Sendable {
        /// No address answered in time (the PC off, asleep, or on another network).
        case unreachable
        /// The relay says so: the PC is off, asleep, without Internet, or its app is not running.
        case offline
        /// The relay cannot take the call now.
        case relayBusy
        /// iOS does not let the app reach the local network (Settings → Extension → Local Network).
        case localNetworkDenied
        case refused(RemoteProtocol.Status)
        /// The PC closed during the handshake: the secret is wrong (an old QR code, a key the PC no longer has).
        case rejected
    }

    enum Event: Sendable {
        /// In; `host`: the address that worked (kept first for next time); `direct`: on the PC's own network.
        case welcome(RemoteWelcome, host: String?, direct: Bool)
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
    /// Through the relay the PC opens its side only when called.
    private static let relayTimeout: TimeInterval = 8
    private static let silence: TimeInterval = 4
    /// A phone network may stop for a few seconds.
    private static let relaySilence: TimeInterval = 8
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
    /// What the relay said when it closed.
    private var relaySaid: Failure?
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
            for endpoint in plan.near {
                add(NWConnection(to: endpoint, using: Self.parameters(away: false))).connection.start(queue: queue)
            }
            let relay = plan.relay.map { add($0.connection(timeout: Self.relayTimeout), relay: true) }
            let later = plan.away.map { add(NWConnection(to: $0, using: Self.parameters(away: true))) }
                + [relay].compactMap { $0 }
            if attempts.isEmpty { return fail(.unreachable) }
            if !later.isEmpty {
                queue.asyncAfter(deadline: .now() + Self.headStart) { [weak self] in
                    guard let self, self.live == nil, !self.ended else { return }
                    for attempt in later { attempt.connection.start(queue: self.queue) }
                }
            }
            let timeout = relay != nil ? Self.relayTimeout
                : later.isEmpty ? Self.attemptTimeout : Self.awayTimeout
            queue.asyncAfter(deadline: .now() + timeout) { [weak self] in
                guard let self, self.live == nil, !self.ended else { return }
                self.fail(self.failure)
            }
        }
    }

    /// A try, not started yet.
    private func add(_ connection: NWConnection, relay: Bool = false) -> Attempt {
        let attempt = Attempt(connection, relay: relay)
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
            write(RemoteProtocol.record(sealed), to: live)
        }
    }

    /// Closed here, without an event; `sayBye`: the PC is told first, so it lets go of the mouse at once.
    func close(sayBye: Bool) {
        queue.async { [self] in
            guard !ended else { return }
            ended = true
            if sayBye, let live, let sealed = try? live.outbound?.seal(RemoteProtocol.message(RemoteProtocol.bye)) {
                let done = NWConnection.SendCompletion.contentProcessed { [weak self] _ in self?.teardown() }
                if live.relay {
                    live.pending.append(RemoteProtocol.record(sealed))
                    flush(live, done)
                } else {
                    live.connection.send(content: RemoteProtocol.record(sealed), completion: done)
                }
                // the BYE gets a moment, not more
                queue.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.teardown() }
            } else {
                teardown()
            }
        }
    }

    // ---- sending ----

    private func write(_ bytes: Data, to attempt: Attempt) {
        guard attempt.relay else {
            return attempt.connection.send(content: bytes, completion: .idempotent)
        }
        attempt.pending.append(bytes)
        guard !attempt.flushing else { return }
        // at once when nothing left lately, else with what comes meanwhile
        attempt.flushing = true
        let wait = RemoteRelay.sendEvery - Date().timeIntervalSince(attempt.flushedAt)
        guard wait > 0 else { return flush(attempt) }
        queue.asyncAfter(deadline: .now() + wait) { [weak self, weak attempt] in
            guard let self, let attempt, attempt.flushing else { return }
            self.flush(attempt)
        }
    }

    private func flush(_ attempt: Attempt, _ completion: NWConnection.SendCompletion = .idempotent) {
        let message = RemoteRelay.message(received: attempt.received, attempt.pending)
        attempt.pending = Data()
        attempt.flushing = false
        attempt.flushedAt = Date()
        attempt.told = attempt.received
        attempt.connection.send(
            content: message, contentContext: RemoteRelay.context(), isComplete: true, completion: completion)
    }

    /// The PC learns how much arrived, soon, whether or not there is something to send it.
    private func tellReceived(_ attempt: Attempt) {
        guard !attempt.telling else { return }
        attempt.telling = true
        queue.asyncAfter(deadline: .now() + RemoteRelay.answerWithin) { [weak self, weak attempt] in
            guard let self, let attempt, !self.ended, attempt.connection.state != .cancelled else { return }
            attempt.telling = false
            if attempt.told != attempt.received { self.flush(attempt) }
        }
    }

    // ---- the tries ----

    private var failure: Failure {
        if rejected { return .rejected }
        // the relay needs no permission: its word counts, and it is tried again
        if plan.relay != nil { return relaySaid ?? .unreachable }
        return denied ? .localNetworkDenied : .unreachable
    }

    private func changed(_ attempt: Attempt, _ state: NWConnection.State) {
        guard !ended else { return }
        switch state {
        case .ready where attempt.stage == .hello && !attempt.started:
            attempt.started = true
            let hello = RemoteProtocol.clientHello(mode: plan.mode, device: plan.device, nonce: attempt.nonce)
            write(RemoteProtocol.record(hello), to: attempt)
            if attempt.relay { receiveFromRelay(attempt) } else { receive(attempt) }
        case .waiting:
            // Network keeps trying by itself (the Wi-Fi may come back); only the reason is noted
            if attempt.connection.currentPath?.unsatisfiedReason == .localNetworkDenied { denied = true }
            if attempt === live { lose() }
        case .failed:
            if attempt.relay, attempt.started {
                // the relay closed: why, and the PC's last words, may still be on their way to `receiveFromRelay`
                queue.asyncAfter(deadline: .now() + 1) { [weak self, weak attempt] in
                    guard let self, let attempt, !self.ended, self.attempts.contains(where: { $0 === attempt })
                    else { return }
                    self.closed(attempt)
                }
            } else if attempt === live {
                lose()
            } else {
                drop(attempt)
            }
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

    /// The same bytes, in the relay's messages.
    private func receiveFromRelay(_ attempt: Attempt) {
        attempt.connection.receiveMessage { [weak self, weak attempt] data, context, _, error in
            guard let self, let attempt, !self.ended else { return }
            if let code = RemoteRelay.closing(context) {
                switch code {
                case .privateCode(RemoteRelay.offline): self.relayRefused(.offline)
                case .privateCode(RemoteRelay.busy): self.relayRefused(.relayBusy)
                default: break
                }
                return self.closed(attempt)
            }
            if let data, !data.isEmpty {
                attempt.received += UInt64(data.count)
                attempt.buffer.append(contentsOf: data)
                self.process(attempt)
            }
            guard !self.ended, attempt.connection.state != .cancelled else { return }
            if error != nil || data == nil { return self.closed(attempt) }
            self.tellReceived(attempt)
            self.receiveFromRelay(attempt)
        }
    }

    /// Not through the relay: if the PC is not on this network either (it would have answered by then), the wait is
    /// over.
    private func relayRefused(_ failure: Failure) {
        relaySaid = failure
        queue.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, !self.ended, self.attempts.allSatisfy({ $0.stage == .hello }) else { return }
            self.fail(self.failure)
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
        // an address that is now another PC's: not this one, whatever it answers
        guard hello.pc == plan.pc else { return drop(attempt) }
        guard hello.status == .ok else { return fail(.refused(hello.status)) }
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
        write(RemoteProtocol.record(sealed), to: attempt)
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
        let host = attempt.relay ? nil : Self.host(of: attempt.connection)
        onEvent(.welcome(welcome, host: host, direct: !attempt.relay && host.map(Tailscale.owns) != true))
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
            let silence = self.live?.relay == true ? Self.relaySilence : Self.silence
            if now.timeIntervalSince(self.heardAt) > silence { return self.lose() }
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
    let relay: Bool
    let nonce = remoteRandom(RemoteProtocol.nonceLength)
    var stage = Stage.hello
    var started = false
    var outbound: RemoteCipher?
    var inbound: RemoteCipher?
    var buffer: [UInt8] = []
    private var head = 0
    // through the relay: what waits to leave together, and how much came (and was told to the PC)
    var pending = Data()
    var flushing = false
    var flushedAt = Date.distantPast
    var received: UInt64 = 0
    var told: UInt64 = 0
    var telling = false

    init(_ connection: NWConnection, relay: Bool) {
        self.connection = connection
        self.relay = relay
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
