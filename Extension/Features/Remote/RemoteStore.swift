import Foundation

/// A PC this phone paired with (its QR code scanned once): who it is, where it was last, and the key it gave this
/// phone. Kept until it is forgotten here or the PC forgets this phone; nothing else ends a pairing.
nonisolated struct SavedPC: Codable, Hashable, Identifiable, Sendable {
    /// The PC's own id (hex): the same PC whatever its address or name.
    let id: String
    /// The PC's name (Windows' computer name, also its Bonjour name).
    var name: String
    /// The name given on this phone, if any.
    var customName: String?
    /// Its addresses (on the local network, and Tailscale's), the one that worked last first.
    var hosts: [String]
    var port: UInt16
    /// This phone's key for it (hex).
    var key: String
    /// Its key at the relay (hex), to reach it from any network; nil until the PC has told it.
    var relay: String?
    var lastConnected: Date?

    var displayName: String { customName ?? name }
}

/// The saved PCs (in the Keychain: their keys open the PCs) and this phone's own id for them.
nonisolated enum RemoteStore {
    private static let pcsKey = "remote.saved"
    private static let deviceKey = "remote.device"
    /// "Tự kết nối máy tính dùng gần nhất" (UserDefaults, on by default).
    static let autoConnectKey = "remote.autoConnect"

    /// Most recently used first.
    static func all() -> [SavedPC] {
        guard let text = Keychain.read(pcsKey), let data = text.data(using: .utf8),
              let list = try? JSONDecoder().decode([SavedPC].self, from: data)
        else { return [] }
        return list.sorted { ($0.lastConnected ?? .distantPast) > ($1.lastConnected ?? .distantPast) }
    }

    private static func write(_ list: [SavedPC]) {
        let data = (try? JSONEncoder().encode(list)) ?? Data()
        Keychain.write(pcsKey, list.isEmpty ? nil : String(data: data, encoding: .utf8))
    }

    static func pc(_ id: String) -> SavedPC? {
        all().first { $0.id == id }
    }

    /// Added, or replaced when the PC was paired before.
    static func save(_ pc: SavedPC) {
        write([pc] + all().filter { $0.id != pc.id })
    }

    static func update(_ id: String, _ change: (inout SavedPC) -> Void) {
        var list = all()
        guard let index = list.firstIndex(where: { $0.id == id }) else { return }
        change(&list[index])
        write(list)
    }

    static func forget(_ id: String) {
        write(all().filter { $0.id != id })
    }

    /// This phone's id for every PC (made once; a PC keeps its key under it).
    static var deviceID: Data {
        if let text = Keychain.read(deviceKey), let id = Data(hex: text), id.count == RemoteProtocol.idLength {
            return id
        }
        let id = remoteRandom(RemoteProtocol.idLength)
        Keychain.write(deviceKey, id.hex)
        return id
    }
}
