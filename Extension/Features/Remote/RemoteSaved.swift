import Foundation
@preconcurrency import Network

/// A PC this phone came into once with its code: its addresses (Wi-Fi, Tailscale) and the key it gave the phone, to
/// come back with one tap from anywhere that reaches it (the same Wi-Fi, or Tailscale), without the code.
nonisolated struct SavedPC: Codable, Hashable, Identifiable, Sendable {
    /// The PC's own id (one entry per PC).
    let pc: String
    var name: String
    var hosts: [String]
    var port: UInt16
    var key: String

    var id: String { pc }

    /// Every address it had, and its name on the Wi-Fi (in case its Wi-Fi address changed): tried at once.
    var target: RemoteTarget {
        let port = NWEndpoint.Port(rawValue: port) ?? NWEndpoint.Port(rawValue: RemoteMessage.port)!
        let addresses = hosts.map { NWEndpoint.hostPort(host: NWEndpoint.Host($0), port: port) }
        let wifi = NWEndpoint.service(name: name, type: RemoteMessage.service, domain: "local.", interface: nil)
        return RemoteTarget(endpoints: addresses + [wifi], name: name, code: nil)
    }
}

/// The saved PCs, in the Keychain (only on this phone: the keys open the PCs).
nonisolated enum RemoteSaved {
    private static let keychainKey = "remote.saved"

    static func all() -> [SavedPC] {
        guard let text = Keychain.read(keychainKey), let data = text.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([SavedPC].self, from: data)) ?? []
    }

    private static func write(_ list: [SavedPC]) {
        let data = (try? JSONEncoder().encode(list)) ?? Data()
        Keychain.write(keychainKey, list.isEmpty ? nil : String(data: data, encoding: .utf8))
    }

    /// The PC said who it is: with a new key (came in with the code), saved or replaced; without one (came in with
    /// its key), only its name and addresses brought up to date.
    static func remember(pc: String, name: String, hosts: [String], port: UInt16, key: String?) {
        guard !pc.isEmpty else { return }
        var list = all()
        if let index = list.firstIndex(where: { $0.pc == pc }) {
            list[index].name = name
            if !hosts.isEmpty { list[index].hosts = hosts }
            list[index].port = port
            if let key { list[index].key = key }
        } else if let key {
            list.insert(SavedPC(pc: pc, name: name, hosts: hosts, port: port, key: key), at: 0)
        } else {
            return
        }
        write(list)
    }

    /// The PC forgot this phone (or it was removed here).
    static func forget(key: String) {
        write(all().filter { $0.key != key })
    }
}
