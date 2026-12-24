@preconcurrency import AVFoundation
import Foundation
@preconcurrency import Network
import Observation
import UIKit

/// Controlling one PC, and staying connected to it:
///
/// - a lost connection (Wi-Fi gone for a moment, the PC asleep, the phone locked) is made again by itself: at once,
///   then every 0.5, 1, 2, 3 seconds, and at once when the network comes back or the app returns to the front. The
///   control screen stays as it was, with a small "reconnecting" line;
/// - in the background the PC is told the phone left (it lets go of the mouse and stops the video); back in front,
///   the connection is made again;
/// - it stops for good only when the user leaves, the PC disconnects the phone or forgets it, or another connection
///   takes over (never pushed back to the QR code by a drop).
///
/// From another network it goes the same way, through the relay (`RemoteRelay`); back on a Wi-Fi, the direct way is
/// looked for again.
///
/// Pairing (a QR code just scanned) saves the PC once WELCOME brings this phone's key; from then on it is a saved PC.
@Observable
final class RemoteSession: Identifiable {
    enum Phase: Equatable {
        /// The first connection, nothing shown yet.
        case connecting
        /// The PC did not answer: tried again every few seconds.
        case searching
        case live
        /// Was live: the picture and the controls stay while the connection is made again.
        case reconnecting
        case stopped(Stop)
    }

    enum Stop: Equatable {
        case byUser
        case pcDisconnected
        case replaced
        case forgotten
        case unsupported
        case qrExpired
        case localNetworkDenied
    }

    /// Why the PC is not found, when there is something to say (and do).
    enum Hint {
        /// The PC is off, asleep, without Internet, or its app is not running.
        case offline
        case relayBusy
        /// The PC has not told its key at the relay yet: on another network there is no way to it.
        case onlyNear
    }

    private static let backoff: [Duration] = [.milliseconds(500), .seconds(1), .seconds(2), .seconds(3)]

    let id = UUID()
    /// The PC's id (hex).
    let pcID: String
    private(set) var name: String
    private(set) var phase = Phase.connecting
    /// The PC's screen, in its pixels.
    private(set) var screen = CGSize(width: 1920, height: 1080)
    /// Where the cursor is, in 0...1 of the screen.
    private(set) var cursor = CGPoint(x: 0.5, y: 0.5)
    private(set) var cursorVisible = true
    /// The cursor's picture as the PC shows it now (nil: the phone's own arrow).
    private(set) var cursorShape: CursorShape?
    /// The PC's screen locked: black, its own keyboard and mouse off, the phone still in control.
    private(set) var locked = false
    private(set) var hint: Hint?
    /// The picture: the link decodes the screen straight into it.
    let layer = AVSampleBufferDisplayLayer()

    /// The PC's Bonjour address now, when the list's search has seen it (else its saved name is resolved).
    @ObservationIgnored var bonjour: (String) -> NWEndpoint? = { _ in nil }
    @ObservationIgnored private var saved: SavedPC?
    @ObservationIgnored private var pairing: RemotePairing?
    @ObservationIgnored private var link: RemoteLink?
    /// The link whose events are listened to (a closed link's late events are ignored).
    @ObservationIgnored private var linkID = UUID()
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var failures = 0
    /// Closed in a row by the PC before it let this phone in.
    @ObservationIgnored private var rejections = 0
    @ObservationIgnored private var onWiFi = false
    /// The live connection goes over the PC's own network.
    @ObservationIgnored private var direct = false
    @ObservationIgnored private var everLive = false
    @ObservationIgnored private var background = false
    @ObservationIgnored private var monitor: NWPathMonitor?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    /// The finger moved the cursor just now: the PC's (late) positions do not pull it back meanwhile.
    @ObservationIgnored private var movedAt = Date.distantPast

    init(saved: SavedPC) {
        self.saved = saved
        pcID = saved.id
        name = saved.displayName
        setUpLayer()
    }

    init(pairing: RemotePairing) {
        self.pairing = pairing
        pcID = pairing.pc
        name = pairing.name
        setUpLayer()
    }

    private func setUpLayer() {
        layer.videoGravity = .resizeAspect
        layer.backgroundColor = UIColor.black.cgColor
    }

    var isLive: Bool { phase == .live }

    // ---- the lifecycle ----

    func start() {
        watch()
        connect()
    }

    /// The user left (or chose another PC): the PC is told, and nothing reconnects.
    func stop() {
        end(.byUser)
        link?.close(sayBye: true)
        link = nil
    }

    /// "Kết nối lại" after a stop.
    func retryNow() {
        failures = 0
        phase = everLive ? .reconnecting : .connecting
        if monitor == nil { watch() }
        connect()
    }

    private func end(_ stop: Stop) {
        retry?.cancel()
        retry = nil
        locked = false
        phase = .stopped(stop)
        monitor?.cancel()
        monitor = nil
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
    }

    /// The network and the app's state, to reconnect at the right moments.
    private func watch() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let (online, wifi) = (path.status == .satisfied, path.usesInterfaceType(.wifi))
            MainActor.assumeIsolated { self?.networkChanged(online: online, wifi: wifi) }
        }
        monitor.start(queue: .main)
        self.monitor = monitor
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) {
                [weak self] _ in MainActor.assumeIsolated { self?.enterBackground() }
            },
            center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) {
                [weak self] _ in MainActor.assumeIsolated { self?.enterForeground() }
            },
        ]
    }

    /// The phone locked or the app left the front: the PC lets go now instead of waiting for the silence.
    private func enterBackground() {
        background = true
        retry?.cancel()
        retry = nil
        link?.close(sayBye: true)
        link = nil
        if phase == .live { phase = .reconnecting }
    }

    private func enterForeground() {
        background = false
        switch phase {
        case .stopped(.localNetworkDenied):
            // the setting may have been turned on meanwhile
            retryNow()
        case .stopped:
            break
        default:
            failures = 0
            connect()
        }
    }

    /// A network is back (or another one): a waiting retry goes at once. On a Wi-Fi again while the PC is reached the
    /// long way round (over 4G/5G): connected afresh, the direct way first (not while the PC's screen is locked: it would
    /// unlock).
    private func networkChanged(online: Bool, wifi: Bool) {
        let joined = wifi && !onWiFi
        onWiFi = wifi
        guard online else { return }
        if retry != nil {
            connect()
        } else if joined, phase == .live, !direct, !locked {
            phase = .reconnecting
            connect()
        }
    }

    // ---- connecting ----

    private func connect() {
        retry?.cancel()
        retry = nil
        link?.close(sayBye: false)
        link = nil
        guard !background, let plan = plan() else { return }
        let id = UUID()
        linkID = id
        let link = RemoteLink(plan: plan, renderer: layer.sampleBufferRenderer) { [weak self] event in
            Task { @MainActor in self?.handle(event, from: id) }
        }
        self.link = link
        link.start()
    }

    private func plan() -> RemoteLink.Plan? {
        guard let pc = Data(hex: pcID) else { return nil }
        let device = RemoteStore.deviceID
        if let saved, let key = Data(hex: saved.key) {
            return RemoteLink.Plan(
                pc: pc, mode: .paired, secret: key, device: device, name: UIDevice.current.name,
                near: near(hosts: saved.hosts, port: saved.port, name: saved.name),
                away: away(hosts: saved.hosts, port: saved.port),
                relay: RemoteRelay(pc: pcID, key: saved.relay))
        }
        if let pairing {
            return RemoteLink.Plan(
                pc: pc, mode: .pairing, secret: pairing.secret, device: device, name: UIDevice.current.name,
                near: near(hosts: pairing.hosts, port: pairing.port, name: pairing.name),
                away: away(hosts: pairing.hosts, port: pairing.port),
                relay: RemoteRelay(pc: pcID, key: pairing.relay))
        }
        return nil
    }

    /// On this network: its last addresses and its Bonjour service, tried at once.
    private func near(hosts: [String], port: UInt16, name: String) -> [NWEndpoint] {
        let service = bonjour(pcID)
            ?? .service(name: name, type: RemoteProtocol.service, domain: "local.", interface: nil)
        return hosts.filter { !Tailscale.owns($0) }.map { endpoint($0, port) } + [service]
    }

    /// From any network, through Tailscale.
    private func away(hosts: [String], port: UInt16) -> [NWEndpoint] {
        hosts.filter(Tailscale.owns).map { endpoint($0, port) }
    }

    private func endpoint(_ host: String, _ port: UInt16) -> NWEndpoint {
        let port = NWEndpoint.Port(rawValue: port) ?? NWEndpoint.Port(rawValue: RemoteProtocol.port)!
        return .hostPort(host: NWEndpoint.Host(host), port: port)
    }

    /// The next try after a while (shorter at first).
    private func scheduleRetry() {
        phase = everLive ? .reconnecting : .searching
        let delay = Self.backoff[min(failures, Self.backoff.count - 1)]
        failures += 1
        retry = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.connect()
        }
    }

    private func handle(_ event: RemoteLink.Event, from id: UUID) {
        guard id == linkID else { return }
        if case .stopped = phase { return }
        switch event {
        case .welcome(let welcome, let host, let direct):
            self.direct = direct
            welcomed(welcome, host: host)
        case .failed(let failure):
            link = nil
            rejections = failure == .rejected ? rejections + 1 : 0
            switch failure {
            case .offline: hint = .offline
            case .relayBusy: hint = .relayBusy
            case .unreachable where saved != nil && saved?.relay == nil: hint = .onlyNear
            default: hint = nil
            }
            switch failure {
            case .unreachable, .offline, .relayBusy: scheduleRetry()
            case .localNetworkDenied: end(.localNetworkDenied)
            case .refused(.unsupported): end(.unsupported)
            // a paired PC that closes early lost its network (when it does not know this phone it says so: refused);
            // again and again, it has another key for this phone: scanned again, and nothing is lost here meanwhile
            case .rejected where saved != nil && rejections < 3: scheduleRetry()
            case .rejected where saved != nil: end(.forgotten)
            case .refused, .rejected: forgotten()
            }
        case .lost:
            link = nil
            locked = false
            phase = everLive ? .reconnecting : .searching
            // at once (most drops are short), then by the backoff
            connect()
        case .bye(let reason):
            link = nil
            locked = false
            switch reason {
            case .disconnected: end(.pcDisconnected)
            case .replaced: end(.replaced)
            case .forgotten: forgotten()
            case .quit: scheduleRetry() // the PC's app may be opened again
            }
        case .locked(let on):
            locked = on
        case .cursor(let x, let y, let visible):
            cursorVisible = visible
            if Date.now.timeIntervalSince(movedAt) > 0.25 { cursor = CGPoint(x: x, y: y) }
        case .shape(let width, let height, let hotX, let hotY, let rgba):
            if let shape = CursorShape(width: width, height: height, hotX: hotX, hotY: hotY, rgba: rgba) {
                cursorShape = shape
            }
        }
    }

    private func welcomed(_ welcome: RemoteWelcome, host: String?) {
        screen = CGSize(width: max(1, welcome.width), height: max(1, welcome.height))
        // the address that worked first, then the PC's own list (a new address is learned here)
        var hosts = host.map { [$0] } ?? []
        for address in welcome.addresses where !hosts.contains(address) { hosts.append(address) }
        // its Tailscale address is always the same: kept while Tailscale is off on the PC
        if !hosts.contains(where: Tailscale.owns), let known = saved?.hosts.first(where: Tailscale.owns) {
            hosts.append(known)
        }
        if let pairing {
            guard let key = welcome.key else { return forgotten() }
            let pc = SavedPC(
                id: pairing.pc, name: welcome.name, customName: nil, hosts: hosts, port: welcome.port, key: key,
                relay: welcome.relay, lastConnected: .now)
            RemoteStore.save(pc)
            saved = pc
            self.pairing = nil
            name = pc.displayName
        } else {
            RemoteStore.update(pcID) { pc in
                pc.name = welcome.name
                if !hosts.isEmpty { pc.hosts = hosts }
                pc.port = welcome.port
                pc.relay = welcome.relay ?? pc.relay
                pc.lastConnected = .now
            }
            saved = RemoteStore.pc(pcID) ?? saved
        }
        failures = 0
        everLive = true
        rejections = 0
        hint = nil
        phase = .live
    }

    /// The PC no longer knows this phone (or the QR code changed): a new pairing is needed.
    private func forgotten() {
        if saved != nil {
            RemoteStore.forget(pcID)
            end(.forgotten)
        } else {
            end(.qrExpired)
        }
    }

    // ---- the mouse and keys ----

    /// Lock or unlock the PC's screen (the PC answers with its state).
    func setLocked(_ on: Bool) {
        link?.send(RemoteProtocol.privacy, Data([on ? 1 : 0]))
    }

    /// The cursor moved by (dx, dy) of the PC's pixels.
    func move(dx: CGFloat, dy: CGFloat) {
        guard isLive, dx != 0 || dy != 0 else { return }
        movedAt = .now
        cursor = CGPoint(
            x: min(1, max(0, cursor.x + dx / screen.width)), y: min(1, max(0, cursor.y + dy / screen.height)))
        link?.send(RemoteProtocol.move, RemoteProtocol.floats(Float(dx), Float(dy)))
    }

    func button(right: Bool, down: Bool) {
        link?.send(RemoteProtocol.button, Data([right ? 1 : 0, down ? 1 : 0]))
    }

    func click(right: Bool = false) {
        button(right: right, down: true)
        button(right: right, down: false)
    }

    /// The wheel: 120 = one notch, > 0 up.
    func scroll(_ amount: Int) {
        guard amount != 0 else { return }
        let value = UInt16(bitPattern: Int16(clamping: amount))
        link?.send(RemoteProtocol.scroll, Data([UInt8(value >> 8), UInt8(value & 0xFF)]))
    }

    func type(_ text: String) {
        guard !text.isEmpty else { return }
        link?.send(RemoteProtocol.text, Data(text.utf8))
    }

    /// enter, backspace, escape, tab, left, right, up, down, delete, home, end
    func key(_ name: String) {
        link?.send(RemoteProtocol.key, Data(name.utf8))
    }
}

/// The PC's cursor picture: drawn at the picture's scale, its hot spot on the cursor's place, as on the PC.
struct CursorShape {
    let image: UIImage
    /// In the PC's pixels.
    let size: CGSize
    let hotSpot: CGPoint

    init?(width: Int, height: Int, hotX: Int, hotY: Int, rgba: Data) {
        guard let provider = CGDataProvider(data: rgba as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let picture = CGImage(
                  width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                  space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider,
                  decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        image = UIImage(cgImage: picture)
        size = CGSize(width: width, height: height)
        hotSpot = CGPoint(x: hotX, y: hotY)
    }
}
