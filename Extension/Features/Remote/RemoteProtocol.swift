import Foundation
@preconcurrency import Network

/// The messages with Extension Remote on the PC (D:\Tool\ExtensionRemote, `remote_host/protocol.py`): over one TCP
/// connection, each is 1 byte of type, 4 bytes of length (big-endian), then the payload.
nonisolated enum RemoteMessage {
    static let port: UInt16 = 47820
    static let service = "_vtkremote._tcp"

    // the phone's
    static let hello: UInt8 = 0x01
    static let move: UInt8 = 0x10
    static let button: UInt8 = 0x11
    static let scroll: UInt8 = 0x12
    static let text: UInt8 = 0x13
    static let key: UInt8 = 0x14
    /// The PC's screen locked (1) or not (0).
    static let privacy: UInt8 = 0x15
    /// No picture shown for a while (the decoder reset, the stream lost): the PC starts a fresh stream (a key frame).
    static let keyframe: UInt8 = 0x16
    static let ping: UInt8 = 0x1F
    // the PC's
    static let welcome: UInt8 = 0x81
    static let denied: UInt8 = 0x82
    static let video: UInt8 = 0x83
    static let cursor: UInt8 = 0x84
    static let bye: UInt8 = 0x85
    /// The PC's screen is locked (1) or not (0).
    static let locked: UInt8 = 0x86
    /// The cursor's picture as the PC shows it (arrow, hand, I-beam...): width, height, hot spot (4 x UInt16), RGBA.
    static let shape: UInt8 = 0x87

    static func frame(_ kind: UInt8, _ payload: Data = Data()) -> Data {
        var data = Data(capacity: 5 + payload.count)
        data.append(kind)
        let length = UInt32(payload.count)
        data.append(contentsOf: [UInt8(length >> 24 & 0xFF), UInt8(length >> 16 & 0xFF), UInt8(length >> 8 & 0xFF),
                                 UInt8(length & 0xFF)])
        data.append(payload)
        return data
    }

    static func floats(_ values: Float...) -> Data {
        var data = Data()
        for value in values {
            let bits = value.bitPattern
            data.append(contentsOf: [UInt8(bits >> 24 & 0xFF), UInt8(bits >> 16 & 0xFF), UInt8(bits >> 8 & 0xFF),
                                     UInt8(bits & 0xFF)])
        }
        return data
    }

    static func float(_ bytes: ArraySlice<UInt8>, at offset: Int) -> Float {
        let i = bytes.startIndex + offset
        let bits = UInt32(bytes[i]) << 24 | UInt32(bytes[i + 1]) << 16 | UInt32(bytes[i + 2]) << 8 | UInt32(bytes[i + 3])
        return Float(bitPattern: bits)
    }
}

/// A PC to connect to: read from its QR code (its Wi-Fi address and, with Tailscale on, its Tailscale address; its
/// code), found on the Wi-Fi (its name; the code typed), or its address typed. Every address is tried at once: the
/// first to answer is kept (on the same Wi-Fi, the Wi-Fi one; on 4G / 5G or elsewhere, Tailscale's).
nonisolated struct RemoteTarget: Hashable, Sendable, Identifiable {
    let endpoints: [NWEndpoint]
    let name: String
    var code: String?

    var id: String { name + endpoints.map(\.debugDescription).joined(separator: ",") }

    /// vtkremote://192.168.1.5:47820?code=123456&name=LAPTOP&alt=100.101.102.103
    static func from(qr text: String) -> RemoteTarget? {
        guard let parts = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              parts.scheme == "vtkremote", let host = parts.host, !host.isEmpty,
              let port = NWEndpoint.Port(rawValue: UInt16(exactly: parts.port ?? Int(RemoteMessage.port)) ?? 0),
              port.rawValue > 0
        else { return nil }
        let items = parts.queryItems ?? []
        let code = items.first { $0.name == "code" }?.value
        let name = items.first { $0.name == "name" }?.value ?? host
        let others = (items.first { $0.name == "alt" }?.value ?? "")
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let endpoints = ([host] + others).map { NWEndpoint.hostPort(host: NWEndpoint.Host($0), port: port) }
        return RemoteTarget(endpoints: endpoints, name: name, code: code)
    }

    /// An address typed: "100.101.102.103", "192.168.1.5:47820" or a name.
    static func from(address text: String) -> RemoteTarget? {
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty, !typed.contains(" ") else { return nil }
        var host = typed
        var port = RemoteMessage.port
        if let colon = typed.lastIndex(of: ":"), typed.filter({ $0 == ":" }).count == 1 {
            host = String(typed[..<colon])
            guard let value = UInt16(typed[typed.index(after: colon)...]) else { return nil }
            port = value
        }
        guard !host.isEmpty, let nwPort = NWEndpoint.Port(rawValue: port) else { return nil }
        return RemoteTarget(
            endpoints: [.hostPort(host: NWEndpoint.Host(host), port: nwPort)], name: host, code: nil)
    }
}
