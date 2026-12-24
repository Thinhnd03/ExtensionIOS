import Foundation
@preconcurrency import Network

/// The way to the PC from another network (4G/5G, another Wi-Fi), with nothing to install: the PC keeps a line open to
/// a relay on the Internet, and the phone calls it there (PROTOCOL.md in ExtensionRemote, "Khác mạng"). The relay
/// passes the connection's sealed records on; it cannot read them.
///
/// The bytes are those of a direct connection, carried in WebSocket messages. Every message from the phone begins with
/// how many bytes it has received so far: the PC sends no faster than they arrive.
nonisolated struct RemoteRelay: Sendable, Equatable {
    private static let host = "remote.thinhnd.id.vn"
    /// The close code that says the PC has no line open: it is off, asleep, without Internet, or its app is not running.
    static let offline: UInt16 = 4404
    /// The relay cannot take the call now (its free use for the day is over, or it is in trouble).
    static let busy: UInt16 = 4429
    /// What the phone sends leaves at most this often, together (the relay counts messages).
    static let sendEvery: TimeInterval = 0.03
    /// And what it received is told this soon when it has nothing else to send.
    static let answerWithin: TimeInterval = 0.1
    /// 16 bytes in hex.
    private static let keyDigits = 32

    /// The PC's id and its key at the relay (hex).
    let pc: String
    let key: String

    init?(pc: String, key: String?) {
        guard let key, key.count == Self.keyDigits, Data(hex: key) != nil, Data(hex: pc) != nil else { return nil }
        self.pc = pc.lowercased()
        self.key = key.lowercased()
    }

    func connection(timeout: TimeInterval) -> NWConnection {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.connectionTimeout = Int(timeout)
        let parameters = NWParameters(tls: NWProtocolTLS.Options(), tcp: tcp)
        parameters.serviceClass = .interactiveVideo
        let socket = NWProtocolWebSocket.Options()
        socket.autoReplyPing = true
        socket.maximumMessageSize = RemoteProtocol.maxRecord
        socket.setAdditionalHeaders([(name: "Authorization", value: "Bearer \(key)")])
        parameters.defaultProtocolStack.applicationProtocols.insert(socket, at: 0)
        return NWConnection(to: .url(URL(string: "wss://\(Self.host)/phone/\(pc)")!), using: parameters)
    }

    /// One message to the relay: how much was received (UInt64, big-endian), then the bytes, maybe none.
    static func message(received: UInt64, _ bytes: Data) -> Data {
        var data = Data(capacity: 8 + bytes.count)
        withUnsafeBytes(of: received.bigEndian) { data.append(contentsOf: $0) }
        data.append(bytes)
        return data
    }

    /// What makes a message of the bytes sent with it.
    static func context() -> NWConnection.ContentContext {
        NWConnection.ContentContext(identifier: "remote", metadata: [NWProtocolWebSocket.Metadata(opcode: .binary)])
    }

    /// Why the relay closed, when *context* is its last word (nil: an ordinary message).
    static func closing(_ context: NWConnection.ContentContext?) -> NWProtocolWebSocket.CloseCode? {
        let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition)
        guard let socket = metadata as? NWProtocolWebSocket.Metadata, socket.opcode == .close else { return nil }
        return socket.closeCode
    }
}
