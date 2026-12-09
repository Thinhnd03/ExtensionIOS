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
                return RemoteTarget(endpoint: result.endpoint, name: name, code: nil)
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

/// Tiện ích → Điều khiển máy tính: scan the PC's QR code, or pick it on the Wi-Fi and type its code; then its
/// screen, held sideways (`RemoteScreen`).
struct RemoteConnectScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var finder = RemoteFinder()
    @State private var session: RemoteSession? = nil
    @State private var scanning = false
    @State private var asking: RemoteTarget? = nil
    @State private var code = ""
    @State private var message: String? = nil
    /// "Trang chủ" in the control screen: back to Tiện ích, not to this list.
    @State private var leaving = false

    var body: some View {
        List {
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
            } footer: {
                Text("Mở Extension Remote trên laptop Windows (cùng mạng Wi-Fi với điện thoại): máy tính hiện mã QR và mã 6 số.")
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
                        code = ""
                        asking = target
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
            if leaving { dismiss() }
        }) { session in
            RemoteScreen(session: session) {
                leaving = true
            }
        }
        .errorAlert($message)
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
