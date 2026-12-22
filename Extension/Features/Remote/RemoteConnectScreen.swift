import SwiftUI

/// Tiện ích → Điều khiển máy tính: the saved PCs (online or not, when last used; rename, forget), the QR code to add
/// one, "connect to the last one by itself", and how to control a PC from another network (`RemoteAwaySheet`).
///
/// Opening it connects to the most recently used PC in the background (no full-screen wait): its control screen
/// (`RemoteScreen`) comes up once it is in. A PC is tapped to connect to it (the one connected stays connected);
/// a QR code scanned once pairs a new one.
struct RemoteConnectScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(RemoteStore.autoConnectKey) private var autoConnect = true
    @State private var finder = RemoteFinder()
    @State private var saved = RemoteStore.all()
    /// The connection being made or used (with the list's PC it belongs to).
    @State private var session: RemoteSession? = nil
    /// The control screen, shown for this session.
    @State private var shown: RemoteSession? = nil
    /// Connected by itself once per visit (not again after the user left a PC's screen).
    @State private var autoTried = false
    @State private var scanning = false
    @State private var showsAway = false
    @State private var tailscaleOn = Tailscale.isOn
    @State private var renaming: SavedPC? = nil
    @State private var newName = ""
    @State private var message: String? = nil
    /// "Trang chủ" in the control screen: back to Tiện ích, not to this list.
    @State private var leaving = false

    var body: some View {
        List {
            if finder.denied || session?.phase == .stopped(.localNetworkDenied) {
                Section {
                    Label("Extension chưa được phép dùng mạng cục bộ nên không thấy máy tính.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Button("Mở Cài đặt") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
            }

            if !saved.isEmpty {
                Section {
                    ForEach(saved) { pc in row(pc) }
                } header: {
                    Text("Máy tính đã lưu")
                } footer: {
                    Text("Cùng mạng với máy tính là tự kết nối, không cần quét lại mã QR.")
                }
                Section {
                    Toggle("Tự kết nối máy tính dùng gần nhất", isOn: $autoConnect)
                }
            }

            Section {
                Button {
                    scanning = true
                } label: {
                    Label("Quét mã QR để thêm máy tính", systemImage: "qrcode.viewfinder")
                        .font(.body.weight(.semibold))
                }
            } footer: {
                Text("Mở Extension Remote trên máy tính Windows rồi quét mã QR trên cửa sổ của nó. Chỉ cần quét một lần.")
            }

            Section {
                Button {
                    showsAway = true
                } label: {
                    Label("Điều khiển khi khác mạng", systemImage: "globe")
                }
            } footer: {
                Text("Khi iPhone dùng 4G/5G hoặc Wi-Fi khác với máy tính.")
            }
        }
        .navigationTitle("Điều khiển máy tính")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            finder.start()
            connectByItself()
        }
        .onDisappear {
            // the control screen covering the list is not leaving it
            guard shown == nil else { return }
            session?.stop()
            finder.stop()
        }
        .onChange(of: finder.denied) { _, denied in
            // allowed at iOS's prompt (or in Settings): a connection stopped for it goes again
            if !denied, let session, session.phase == .stopped(.localNetworkDenied) { session.retryNow() }
        }
        .onChange(of: session?.phase) { _, phase in
            saved = RemoteStore.all()
            if phase == .live, shown == nil, let session { shown = session }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { tailscaleOn = Tailscale.isOn }
        }
        .alert("Đổi tên máy tính", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Tên", text: $newName)
            Button("Lưu") { rename() }
            Button("Huỷ", role: .cancel) {}
        }
        .sheet(isPresented: $scanning) {
            QRScanSheet { text in
                scanning = false
                guard let pairing = RemotePairing(qr: text) else {
                    message = String(localized: "Mã QR này không phải của Extension Remote.", bundle: .app)
                    return
                }
                begin(RemoteSession(pairing: pairing), show: true)
            }
        }
        .sheet(isPresented: $showsAway) { RemoteAwaySheet(saved: saved) }
        .fullScreenCover(item: $shown, onDismiss: {
            saved = RemoteStore.all()
            if leaving { dismiss() }
        }) { session in
            RemoteScreen(session: session, canSwitch: saved.count > 1) {
                leaving = true
            }
        }
        .errorAlert($message)
    }

    // ---- a saved PC ----

    private func row(_ pc: SavedPC) -> some View {
        Button {
            open(pc)
        } label: {
            HStack(spacing: Space.m) {
                IconTile(symbol: "laptopcomputer", color: .indigo)
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text(verbatim: pc.displayName).font(.body.weight(.semibold))
                    Text(verbatim: detail(pc))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if session?.pcID == pc.id, session?.phase == .connecting || session?.phase == .searching {
                    ProgressView()
                }
            }
            .padding(.vertical, Space.xs)
        }
        .tint(.primary)
        .swipeActions {
            Button("Quên", systemImage: "trash", role: .destructive) { forget(pc) }
            Button("Đổi tên", systemImage: "pencil") { startRenaming(pc) }
        }
        .contextMenu {
            Button("Đổi tên", systemImage: "pencil") { startRenaming(pc) }
            Button("Quên máy tính", systemImage: "trash", role: .destructive) { forget(pc) }
        }
    }

    /// Its state now (connecting, online...) and when it was last used.
    private func detail(_ pc: SavedPC) -> String {
        var parts: [String] = []
        if let session, session.pcID == pc.id {
            parts.append(Self.text(session.phase))
        } else if let online = finder.isOnline(pc.id) {
            if online {
                parts.append(String(localized: "Trực tuyến", bundle: .app))
            } else if pc.worksAway, tailscaleOn {
                // not on this network: Tailscale reaches it (whether the PC is on shows once it is tapped)
                parts.append(String(localized: "Kết nối qua Tailscale", bundle: .app))
            } else {
                parts.append(String(localized: "Ngoại tuyến", bundle: .app))
            }
        }
        if let date = pc.lastConnected {
            parts.append(date.formatted(date: .abbreviated, time: .shortened))
        }
        return parts.joined(separator: " · ")
    }

    private static func text(_ phase: RemoteSession.Phase) -> String {
        switch phase {
        case .connecting: String(localized: "Đang kết nối…", bundle: .app)
        case .searching: String(localized: "Đang tìm máy tính…", bundle: .app)
        case .live: String(localized: "Đang điều khiển", bundle: .app)
        case .reconnecting: String(localized: "Đang kết nối lại…", bundle: .app)
        case .stopped(.forgotten): String(localized: "Cần quét lại mã QR", bundle: .app)
        case .stopped(.localNetworkDenied): String(localized: "Chưa được phép dùng mạng cục bộ", bundle: .app)
        case .stopped: String(localized: "Đã ngắt kết nối", bundle: .app)
        }
    }

    // ---- connecting ----

    /// The most recently used PC, by itself, once per visit.
    private func connectByItself() {
        guard autoConnect, !autoTried, session == nil, let last = saved.first else { return }
        autoTried = true
        let session = RemoteSession(saved: last)
        begin(session, show: false)
    }

    /// Tapped: its control screen now (the connection already made to it is used again).
    private func open(_ pc: SavedPC) {
        if let session, session.pcID == pc.id, !isStopped(session) {
            shown = session
            return
        }
        begin(RemoteSession(saved: pc), show: true)
    }

    private func begin(_ next: RemoteSession, show: Bool) {
        session?.stop()
        autoTried = true
        leaving = false
        next.bonjour = { [finder] id in finder.endpoint(for: id) }
        session = next
        next.start()
        if show { shown = next }
    }

    private func isStopped(_ session: RemoteSession) -> Bool {
        if case .stopped = session.phase { return true }
        return false
    }

    // ---- rename, forget ----

    private func startRenaming(_ pc: SavedPC) {
        newName = pc.displayName
        renaming = pc
    }

    private func rename() {
        guard let pc = renaming else { return }
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        RemoteStore.update(pc.id) { $0.customName = name.isEmpty || name == $0.name ? nil : name }
        saved = RemoteStore.all()
    }

    private func forget(_ pc: SavedPC) {
        if session?.pcID == pc.id {
            session?.stop()
            session = nil
        }
        RemoteStore.forget(pc.id)
        saved = RemoteStore.all()
    }
}
