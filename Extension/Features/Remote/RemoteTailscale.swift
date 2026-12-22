import Darwin
import Foundation

/// The way to the PC from another network (4G/5G, another Wi-Fi): Tailscale, running on both. The PC's address there
/// is always the same; the phone learns it from the PC (WELCOME, the QR code) and tries it with the others.
nonisolated enum Tailscale {
    static let appStore = URL(string: "https://apps.apple.com/app/tailscale/id1470499037")!

    /// One of Tailscale's addresses: 100.64.0.0/10.
    static func owns(_ host: String) -> Bool {
        let parts = host.split(separator: ".").compactMap { UInt8($0) }
        return parts.count == 4 && parts[0] == 100 && (64..<128).contains(parts[1])
    }

    /// Whether it is on now on this iPhone: its tunnel is there, with an address.
    static var isOn: Bool {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return false }
        defer { freeifaddrs(first) }
        var next = first
        while let interface = next?.pointee {
            next = interface.ifa_next
            guard let address = interface.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  String(cString: interface.ifa_name).hasPrefix("utun")
            else { continue }
            let ip = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                UInt32(bigEndian: $0.pointee.sin_addr.s_addr)
            }
            if ip & 0xFFC0_0000 == 0x6440_0000 { return true }
        }
        return false
    }
}

nonisolated extension SavedPC {
    /// Its Tailscale address is known: it can be reached from another network.
    var worksAway: Bool { hosts.contains(where: Tailscale.owns) }
}
