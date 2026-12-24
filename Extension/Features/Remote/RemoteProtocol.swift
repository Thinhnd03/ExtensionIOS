import Foundation

/// The messages with Extension Remote on the PC, version 2. The whole protocol is in D:\Tool\ExtensionRemote\PROTOCOL.md
/// (the PC's side: `src/protocol.rs` there); every number here must match it.
///
/// One TCP connection carries records: a UInt32 length (big-endian), then the record. The first two are the handshake
/// in the clear (ClientHello, ServerHello); every record after them is sealed (`RemoteCipher`) and its plain text is
/// one message: a type byte, then its payload.
nonisolated enum RemoteProtocol {
    static let port: UInt16 = 47820
    static let service = "_vtkremote._tcp"
    static let version: UInt8 = 2
    static let magic = Data("VTKR".utf8)
    static let idLength = 16
    static let nonceLength = 32
    static let keyLength = 32
    static let helloLength = 4 + 1 + 1 + idLength + nonceLength
    /// The biggest record the PC sends (a cursor's picture is at most 256 x 256 RGBA; video comes in 64 KiB pieces).
    static let maxRecord = 1 << 20

    /// What the phone holds: the key the PC gave it, or the secret of the QR code (pairing).
    enum Mode: UInt8 {
        case paired = 0
        case pairing = 1
    }

    enum Status: UInt8 {
        case ok = 0
        /// The PC does not know this phone (forgotten there): it must be paired again.
        case unknownDevice = 1
        /// Another protocol version: one of the two apps must be updated.
        case unsupported = 2
    }

    /// Why the PC ended the connection (its BYE).
    enum ByeReason: UInt8 {
        /// "Ngắt kết nối" on the PC: not reconnected by itself.
        case disconnected = 0
        /// A newer connection (this phone again, or another one) took over.
        case replaced = 1
        /// The PC's app quit (it may be opened again: the phone keeps looking).
        case quit = 2
        /// The PC forgot this phone.
        case forgotten = 3
    }

    // the phone's messages
    static let hello: UInt8 = 0x01
    static let move: UInt8 = 0x10
    static let button: UInt8 = 0x11
    static let scroll: UInt8 = 0x12
    static let text: UInt8 = 0x13
    static let key: UInt8 = 0x14
    /// The PC's screen locked (1) or not (0).
    static let privacy: UInt8 = 0x15
    /// No picture shown for a while: the PC starts a fresh stream (a key frame first).
    static let keyframe: UInt8 = 0x16
    /// Leaving on purpose (closed, in the background): the PC lets go of the mouse at once.
    static let bye: UInt8 = 0x1E
    /// Every second; the PC answers PONG.
    static let ping: UInt8 = 0x1F
    // the PC's messages
    static let welcome: UInt8 = 0x81
    static let video: UInt8 = 0x83
    static let cursor: UInt8 = 0x84
    static let pcBye: UInt8 = 0x85
    /// The PC's screen is locked (1) or not (0).
    static let locked: UInt8 = 0x86
    /// The cursor's picture (arrow, hand, I-beam...): width, height, hot spot (4 x UInt16), RGBA.
    static let shape: UInt8 = 0x87
    static let pong: UInt8 = 0x9F

    /// A record: its length, then its bytes.
    static func record(_ body: Data) -> Data {
        var data = Data(capacity: 4 + body.count)
        data.append(contentsOf: bigEndian(UInt32(body.count)))
        data.append(body)
        return data
    }

    /// A message's plain text: its type, then its payload.
    static func message(_ kind: UInt8, _ payload: Data = Data()) -> Data {
        var data = Data(capacity: 1 + payload.count)
        data.append(kind)
        data.append(payload)
        return data
    }

    static func clientHello(mode: Mode, device: Data, nonce: Data) -> Data {
        var data = magic
        data.append(version)
        data.append(mode.rawValue)
        data.append(device)
        data.append(nonce)
        return data
    }

    static func floats(_ values: Float...) -> Data {
        var data = Data(capacity: values.count * 4)
        for value in values { data.append(contentsOf: bigEndian(value.bitPattern)) }
        return data
    }

    static func float(_ bytes: Data, at offset: Int) -> Float {
        Float(bitPattern: bytes.be32(offset))
    }

    private static func bigEndian(_ value: UInt32) -> [UInt8] {
        [UInt8(value >> 24 & 0xFF), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)]
    }
}

/// The PC's answer to the ClientHello.
nonisolated struct RemoteServerHello {
    let status: RemoteProtocol.Status
    let pc: Data
    let nonce: Data

    init?(_ bytes: Data) {
        guard bytes.count == RemoteProtocol.helloLength, bytes.prefix(4) == RemoteProtocol.magic else { return nil }
        let start = bytes.startIndex
        status = RemoteProtocol.Status(rawValue: bytes[start + 5]) ?? .unsupported
        pc = bytes.subdata(in: (start + 6)..<(start + 6 + RemoteProtocol.idLength))
        nonce = bytes.subdata(in: (start + 6 + RemoteProtocol.idLength)..<bytes.endIndex)
    }
}

/// The PC's WELCOME: its screen, its name and addresses now, and this phone's key when it is pairing.
nonisolated struct RemoteWelcome: Decodable, Sendable {
    let name: String
    let width: Int
    let height: Int
    let port: UInt16
    let addresses: [String]
    /// Hex, only after pairing.
    let key: String?
    /// The PC's key at the relay (hex); nil from an older app on the PC.
    let relay: String?
}

/// What the PC's QR code holds: `vtkremote://pair?v=2&id=<pc>&s=<secret>&r=<relay>&n=<name>&p=<port>&a=<ip>,<ip>`.
nonisolated struct RemotePairing: Sendable, Equatable {
    let pc: String
    let secret: Data
    let name: String
    let port: UInt16
    let hosts: [String]
    let relay: String?

    init?(qr text: String) {
        guard let parts = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              parts.scheme == "vtkremote", parts.host == "pair"
        else { return nil }
        let items = parts.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard value("v") == String(RemoteProtocol.version),
              let pc = value("id"), Data(hex: pc)?.count == RemoteProtocol.idLength,
              let secret = value("s").flatMap({ Data(hex: $0) }), secret.count == RemoteProtocol.keyLength
        else { return nil }
        self.pc = pc
        self.secret = secret
        name = value("n") ?? "Windows"
        port = value("p").flatMap { UInt16($0) } ?? RemoteProtocol.port
        hosts = (value("a") ?? "").split(separator: ",").map(String.init).filter { !$0.isEmpty }
        relay = value("r")
    }
}

nonisolated extension Data {
    /// Lower-case hex (ids and keys, as the PC writes them).
    var hex: String { map { String(format: "%02x", $0) }.joined() }

    init?(hex text: String) {
        let digits = Array(text.utf8)
        guard digits.count.isMultiple(of: 2) else { return nil }
        var bytes = [UInt8]()
        bytes.reserveCapacity(digits.count / 2)
        for i in stride(from: 0, to: digits.count, by: 2) {
            guard let high = Self.nibble(digits[i]), let low = Self.nibble(digits[i + 1]) else { return nil }
            bytes.append(high << 4 | low)
        }
        self.init(bytes)
    }

    private static func nibble(_ c: UInt8) -> UInt8? {
        switch c {
        case UInt8(ascii: "0")...UInt8(ascii: "9"): c - UInt8(ascii: "0")
        case UInt8(ascii: "a")...UInt8(ascii: "f"): c - UInt8(ascii: "a") + 10
        case UInt8(ascii: "A")...UInt8(ascii: "F"): c - UInt8(ascii: "A") + 10
        default: nil
        }
    }
}
