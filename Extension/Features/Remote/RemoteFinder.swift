import Observation
@preconcurrency import Network

/// The PCs running Extension Remote on this network (Bonjour, `_vtkremote._tcp`), known by the id in their TXT record:
/// which saved PCs are online, and where (the session tries that address with the saved ones). The first search asks
/// iOS's permission for the local network; refused, `denied` says so.
@Observable
final class RemoteFinder {
    /// The PC's id → its Bonjour endpoint, for the PCs seen now.
    private(set) var online: [String: NWEndpoint] = [:]
    /// The search ran (a PC missing from `online` is then offline, not unknown).
    private(set) var searched = false
    private(set) var denied = false
    @ObservationIgnored private var browser: NWBrowser?

    /// Bonjour's "not allowed" (kDNSServiceErr_PolicyDenied): the local network permission is off.
    private static let policyDenied: Int32 = -65570

    func start() {
        guard browser == nil else { return }
        let browser = NWBrowser(
            for: .bonjourWithTXTRecord(type: RemoteProtocol.service, domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            var found: [String: NWEndpoint] = [:]
            for result in results {
                if case .bonjour(let record) = result.metadata, let id = record["id"] { found[id] = result.endpoint }
            }
            MainActor.assumeIsolated {
                self?.online = found
                self?.searched = true
            }
        }
        browser.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .ready:
                    self?.denied = false
                case .waiting(let error), .failed(let error):
                    if case .dns(let code) = error, code == Self.policyDenied { self?.denied = true }
                default:
                    break
                }
            }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }

    func endpoint(for id: String) -> NWEndpoint? {
        online[id]
    }

    /// Online (true), offline (false), or not known yet (nil).
    func isOnline(_ id: String) -> Bool? {
        if online[id] != nil { return true }
        return searched ? false : nil
    }
}
