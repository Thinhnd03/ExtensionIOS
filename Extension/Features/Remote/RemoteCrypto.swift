import CryptoKit
import Foundation
import Security

/// The connection's encryption (PROTOCOL.md, "Keys" and "Records"), the same as the PC's `src/net/secure.rs`.
///
/// Both sides hold one 32-byte secret: this phone's key for the PC (paired) or the QR code's secret (pairing). Each
/// connection mixes it with two fresh nonces through HKDF-SHA256 into one key per direction; every record after the
/// handshake is ChaCha20-Poly1305 with a counter as its nonce. A record that does not open ends the connection.
nonisolated struct RemoteKeys {
    let phoneToPC: SymmetricKey
    let pcToPhone: SymmetricKey

    init(secret: Data, phoneNonce: Data, pcNonce: Data, device: Data, pc: Data) {
        let okm = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: secret), salt: Data("vtkremote/2".utf8),
            info: phoneNonce + pcNonce + device + pc, outputByteCount: 2 * RemoteProtocol.keyLength)
        let bytes = okm.withUnsafeBytes { Data($0) }
        phoneToPC = SymmetricKey(data: bytes.prefix(RemoteProtocol.keyLength))
        pcToPhone = SymmetricKey(data: bytes.suffix(RemoteProtocol.keyLength))
    }
}

/// One direction: its key and how many records it has handled (each record's nonce).
nonisolated struct RemoteCipher {
    enum Failure: Error { case tooShort }

    private static let tagLength = 16
    private let key: SymmetricKey
    private var counter: UInt64 = 0

    init(_ key: SymmetricKey) {
        self.key = key
    }

    /// 4 zero bytes, then the counter (big-endian).
    private mutating func nextNonce() throws -> ChaChaPoly.Nonce {
        var bytes = Data(count: 4)
        withUnsafeBytes(of: counter.bigEndian) { bytes.append(contentsOf: $0) }
        counter += 1
        return try ChaChaPoly.Nonce(data: bytes)
    }

    /// The sealed record: cipher text, then the 16-byte tag.
    mutating func seal(_ plain: Data) throws -> Data {
        let box = try ChaChaPoly.seal(plain, using: key, nonce: nextNonce())
        return box.ciphertext + box.tag
    }

    mutating func open(_ sealed: Data) throws -> Data {
        guard sealed.count >= Self.tagLength else { throw Failure.tooShort }
        let box = try ChaChaPoly.SealedBox(
            nonce: nextNonce(), ciphertext: sealed.prefix(sealed.count - Self.tagLength),
            tag: sealed.suffix(Self.tagLength))
        return try ChaChaPoly.open(box, using: key)
    }
}

/// Fresh random bytes (nonces, this phone's id).
nonisolated func remoteRandom(_ count: Int) -> Data {
    var bytes = [UInt8](repeating: 0, count: count)
    // the system generator (it does not fail on iOS)
    _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
    return Data(bytes)
}
