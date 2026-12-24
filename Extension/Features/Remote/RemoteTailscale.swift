import Foundation

/// Tailscale on both the PC and the iPhone is another way across networks, used by itself when it is on: the PC says
/// its address there with the others.
nonisolated enum Tailscale {
    /// One of Tailscale's addresses: 100.64.0.0/10.
    static func owns(_ host: String) -> Bool {
        let parts = host.split(separator: ".").compactMap { UInt8($0) }
        return parts.count == 4 && parts[0] == 100 && (64..<128).contains(parts[1])
    }
}
