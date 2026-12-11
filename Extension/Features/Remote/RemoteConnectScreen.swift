import Observation
import SwiftUI
import VisionKit
@preconcurrency import Network

/// The PCs running Extension Remote on this Wi-Fi (Bonjour), found while the screen is open. The first search asks
/// iOS's permission for the local network.
@Observable
final class RemoteFinder {
    private(set) var targets: [RemoteTarget] = []
    @ObservationIgnored private var browser: NWBrowser?

    func start() {
        guard browser == nil else { return }
        let browser = NWBrowser(for: .bonjour(type: RemoteMessage.service, domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self else { return }
            let found = results.compactMap { result -> RemoteTarget? in
                guard case .service(let name, _, _, _) = result.endpoint else { return nil }
                return RemoteTarget(endpoints: [result.endpoint], name: name, code: nil)
            }
            MainActor.assumeIsolated {
                self.targets = found.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    func stop() {
        browser?.cancel()
        browser = nil
        targets = []
    }
}

/// Tiện ích → Điều khiển máy tính: the saved PCs first (one tap, no code: saved the first time the code was used);
/// else scan the PC's QR code, or pick it on the Wi-Fi and type its code; then its screen, held sideways
/// (`RemoteScreen`).
struct RemoteConnectScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var finder = RemoteFinder()
    @State private var session: RemoteSession? = nil
    @State private var saved = RemoteSaved.all()
    @State private var scanning = false
    @State private var asking: RemoteTarget? = nil
    @State private var code = ""
    @State private var typingAddress = false
    @State private var address = ""
    @State private var message: String? = nil
    /// "Trang chủ" in the control screen: back to Tiện ích, not to this list.
    @State private var leaving = false

    var body: some View {
        List {
            if !saved.isEmpty {
                Section {
                    ForEach(saved) { pc in
                        Button {
                            open(pc)
                        } label: {
                            Label {
                                Text(verbatim: pc.name)
                            } icon: {
                                Image(systemName: "laptopcomputer")
                            }
                        }
                        .tint(.primary)
                    }
                    .onDelete { rows in
                        for row in rows { RemoteSaved.forget(key: saved[row].key) }
                        saved = RemoteSaved.all()
                    }
                } header: {
                    Text("Máy tính đã lưu")
                } footer: {
                    Text("Chạm để kết nối, không cần mã. Ở xa (4G, 5G, Wi-Fi khác) thì cần bật Tailscale trên cả hai máy.")
                }
            }

            Section {
                Button {
                    if DataScannerViewController.isSupported {
                        scanning = true
                    } else {
                        message = String(localized: "Máy này không quét được mã QR: hãy chọn máy tính ở dưới và nhập mã.", bundle: .app)
                    }
                } label: {
                    Label("Quét mã QR trên máy tính", systemImage: "qrcode.viewfinder")
                        .font(.body.weight(.semibold))
                }
                Button {
                    code = ""
                    typingAddress = true
                } label: {
                    Label("Nhập địa chỉ máy tính", systemImage: "keyboard")
                }
            } footer: {
                Text("Mở Extension Remote trên laptop Windows: máy tính hiện mã QR và mã 6 số. Cùng Wi-Fi thì quét là vào; ở xa (4G, 5G, Wi-Fi khác) thì bật Tailscale trên cả laptop và điện thoại, cùng một tài khoản. Kết nối một lần là máy được lưu, lần sau chạm tên máy là vào.")
            }

            Section {
                if finder.targets.isEmpty {
                    HStack(spacing: Space.m) {
                        ProgressView()
                        Text("Đang tìm máy tính trong mạng…").foregroundStyle(.secondary)
                    }
                }
                ForEach(finder.targets) { target in
                    Button {
                        // a saved PC found on the Wi-Fi: no code
                        if let pc = saved.first(where: { $0.name == target.name }) {
                            leaving = false
                            session = RemoteSession(target: target, code: "", key: pc.key)
                        } else {
                            code = ""
                            asking = target
                        }
                    } label: {
                        Label {
                            Text(verbatim: target.name)
                        } icon: {
                            Image(systemName: "laptopcomputer")
                        }
                    }
                    .tint(.primary)
                }
            } header: {
                Text("Máy tính trong mạng")
            }
        }
        .navigationTitle("Điều khiển máy tính")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { finder.start() }
        .onDisappear { finder.stop() }
        .alert(
            "Nhập mã trên máy tính",
            isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }),
            presenting: asking
        ) { target in
            TextField("Mã 6 số", text: $code)
                .keyboardType(.numberPad)
            Button("Kết nối") { open(target, code: code) }
            Button("Huỷ", role: .cancel) {}
        } message: { target in
            Text(verbatim: target.name)
        }
        .alert("Nhập địa chỉ máy tính", isPresented: $typingAddress) {
            TextField("Địa chỉ (VD 100.101.102.103)", text: $address)
                .keyboardType(.numbersAndPunctuation)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            TextField("Mã 6 số", text: $code)
                .keyboardType(.numberPad)
            Button("Kết nối") {
                guard let target = RemoteTarget.from(address: address) else {
                    message = String(localized: "Địa chỉ không đúng: nhập dạng 100.101.102.103 hoặc 192.168.1.5.", bundle: .app)
                    return
                }
                open(target, code: code)
            }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Địa chỉ Wi-Fi hoặc Tailscale hiện trên cửa sổ Extension Remote.")
        }
        .sheet(isPresented: $scanning) {
            QRScanSheet { text in
                scanning = false
                guard let target = RemoteTarget.from(qr: text), let code = target.code else {
                    message = String(localized: "Mã QR này không phải của Extension Remote.", bundle: .app)
                    return
                }
                open(target, code: code)
            }
        }
        .fullScreenCover(item: $session, onDismiss: {
            saved = RemoteSaved.all()
            if leaving { dismiss() }
        }) { session in
            RemoteScreen(session: session) {
                leaving = true
            }
        }
        .errorAlert($message)
    }

    private func open(_ pc: SavedPC) {
        leaving = false
        session = RemoteSession(target: pc.target, code: "", key: pc.key)
    }

    private func open(_ target: RemoteTarget, code: String) {
        let digits = code.filter(\.isNumber)
        guard digits.count == 6 else {
            message = String(localized: "Mã gồm 6 số, hiện trên màn hình máy tính.", bundle: .app)
            return
        }
        leaving = false
        session = RemoteSession(target: target, code: digits)
    }
}

/// The camera, reading the PC's QR code (VisionKit): the first one read is given back.
private struct QRScanSheet: View {
    let found: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            QRScanner(found: found)
                .ignoresSafeArea()
                .navigationTitle("Quét mã QR")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Huỷ", systemImage: "xmark") { dismiss() }
                    }
                }
        }
    }
}

private struct QRScanner: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(found: found) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced,
            recognizesMultipleItems: false, isHighFrameRateTrackingEnabled: false, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Void
        private var done = false

        init(found: @escaping (String) -> Void) {
            self.found = found
        }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in items {
                if case .barcode(let code) = item, let text = code.payloadStringValue, !done {
                    done = true
                    found(text)
                    return
                }
            }
        }
    }
}
