import CryptoKit
import Foundation
import Testing
@testable import Extension

/// Điều khiển máy tính: the phone's side of the protocol must match Extension Remote's (D:\Tool\ExtensionRemote): the
/// same keys and sealed bytes for the same inputs (the PC's `known_answer` test in src/net/secure.rs has these very
/// values), the records, the hellos and the QR code.
struct RemoteTests {
    private static func bytes(_ value: UInt8, _ count: Int) -> Data { Data(repeating: value, count: count) }

    @Test func derivesTheSameKeysAsThePC() throws {
        let keys = RemoteKeys(
            secret: Self.bytes(1, 32), phoneNonce: Self.bytes(2, 32), pcNonce: Self.bytes(3, 32),
            device: Self.bytes(4, 16), pc: Self.bytes(5, 16))
        #expect(keys.phoneToPC.withUnsafeBytes { Data($0) }.hex
            == "d8f2640d78a37bc3273468c31556833df9ae2dbc272dac13ddd77ef492217d61")
        #expect(keys.pcToPhone.withUnsafeBytes { Data($0) }.hex
            == "03ba27f44558fab5ff67d11b1a19f79db4963c5e9fa0a9be2e6f959f34365598")
        var phone = RemoteCipher(keys.phoneToPC)
        #expect(try phone.seal(Data([RemoteProtocol.ping])).hex == "783b1fa8919c79ffbf59324da4bcd15029")
    }

    @Test func recordsOpenInOrderOnly() throws {
        let key = SymmetricKey(size: .bits256)
        var phone = RemoteCipher(key)
        var pc = RemoteCipher(key)
        let first = try phone.seal(Data("one".utf8))
        let second = try phone.seal(Data("two".utf8))
        #expect(try pc.open(first) == Data("one".utf8))
        #expect(try pc.open(second) == Data("two".utf8))
        // replayed: the counter moved on
        #expect(throws: (any Error).self) { try pc.open(first) }
    }

    @Test func handshakeShapes() {
        let hello = RemoteProtocol.clientHello(mode: .pairing, device: Self.bytes(7, 16), nonce: Self.bytes(9, 32))
        #expect(hello.count == RemoteProtocol.helloLength)
        #expect(hello.prefix(4) == RemoteProtocol.magic)
        #expect(hello[4] == RemoteProtocol.version)
        #expect(hello[5] == RemoteProtocol.Mode.pairing.rawValue)

        var answer = RemoteProtocol.magic
        answer.append(contentsOf: [RemoteProtocol.version, RemoteProtocol.Status.unknownDevice.rawValue])
        answer.append(Self.bytes(5, 16))
        answer.append(Self.bytes(6, 32))
        let parsed = RemoteServerHello(answer)
        #expect(parsed?.status == .unknownDevice)
        #expect(parsed?.pc == Self.bytes(5, 16))
        #expect(RemoteServerHello(answer.prefix(10)) == nil)

        let record = RemoteProtocol.record(Data([1, 2, 3]))
        #expect(record == Data([0, 0, 0, 3, 1, 2, 3]))
        #expect(RemoteProtocol.float(RemoteProtocol.floats(1.5, -2), at: 4) == -2)
    }

    @Test func readsThePCsQRCode() {
        let id = String(repeating: "ab", count: 16)
        let secret = String(repeating: "01", count: 32)
        let link = "vtkremote://pair?v=2&id=\(id)&s=\(secret)&n=M%C3%A1y%20An&p=47821&a=192.168.1.5,10.0.0.2"
        let pairing = RemotePairing(qr: link)
        #expect(pairing?.pc == id)
        #expect(pairing?.secret == Self.bytes(1, 32))
        #expect(pairing?.name == "Máy An")
        #expect(pairing?.port == 47821)
        #expect(pairing?.hosts == ["192.168.1.5", "10.0.0.2"])
        #expect(pairing?.relay == nil)
        let relay = String(repeating: "0c", count: 16)
        #expect(RemotePairing(qr: link + "&r=\(relay)")?.relay == relay)
        // the old app's code, another version, a broken secret
        #expect(RemotePairing(qr: "vtkremote://192.168.1.5:47820?code=123456&name=PC") == nil)
        #expect(RemotePairing(qr: link.replacingOccurrences(of: "v=2", with: "v=3")) == nil)
        #expect(RemotePairing(qr: link.replacingOccurrences(of: secret, with: "zz")) == nil)
    }

    @Test func reachesThePCAtTheRelay() throws {
        let (pc, key) = (String(repeating: "ab", count: 16), String(repeating: "0c", count: 16))
        #expect(RemoteRelay(pc: pc, key: key) != nil)
        // a PC with an older app, a broken key
        #expect(RemoteRelay(pc: pc, key: nil) == nil)
        #expect(RemoteRelay(pc: pc, key: "0c") == nil)
        #expect(RemoteRelay(pc: pc, key: String(repeating: "zz", count: 16)) == nil)
        // how much was received, then the bytes (the PC's side: `from_phone` in src/net/relay.rs)
        #expect(RemoteRelay.message(received: 258, Data([7, 8])) == Data([0, 0, 0, 0, 0, 0, 1, 2, 7, 8]))
        #expect(RemoteRelay.message(received: 0, Data()).count == 8)

        let old = #"{"name": "PC", "width": 1920, "height": 1080, "port": 47820, "addresses": []}"#
        #expect(try JSONDecoder().decode(RemoteWelcome.self, from: Data(old.utf8)).relay == nil)
        // a PC saved before there was a relay
        let saved = #"{"id": "\#(pc)", "name": "PC", "hosts": ["192.168.1.5"], "port": 47820, "key": "00"}"#
        #expect(try JSONDecoder().decode(SavedPC.self, from: Data(saved.utf8)).relay == nil)
    }

    @Test func knowsTailscalesAddresses() {
        for host in ["100.64.0.1", "100.101.102.103", "100.127.255.254"] { #expect(Tailscale.owns(host)) }
        for host in ["100.63.0.1", "100.128.0.1", "192.168.1.5", "100.64.0", "fd7a:115c:a1e0::1", "LAPTOP"] {
            #expect(!Tailscale.owns(host))
        }
    }

    @Test func hexRoundTrip() {
        let data = Data([0x00, 0x7F, 0xFF, 0x10])
        #expect(data.hex == "007fff10")
        #expect(Data(hex: "007FFF10") == data)
        #expect(Data(hex: "007") == nil)
        #expect(Data(hex: "0g") == nil)
    }
}
