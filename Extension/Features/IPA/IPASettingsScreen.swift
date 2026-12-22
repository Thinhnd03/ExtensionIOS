import SwiftUI
import UniformTypeIdentifiers

/// Cài đặt IPA: Extension's own expiry with "Gia hạn toàn bộ" and the reminder, the apps' order, the signing
/// certificate, and the runtime's licenses (zContainer / LiveContainer, AGPL-3.0).
struct IPASettingsScreen: View {
    @State private var library = IPALibrary.shared
    @State private var renewal = IPARenewal.shared
    @State private var summary = IPARuntime.CertificateSummary()
    @State private var importing = false
    @State private var p12: Data?
    @State private var password = ""
    @State private var message: String?
    @State private var notice: String?
    @State private var renewing = false
    @State private var signingDetails = false

    var body: some View {
        List {
            Section {
                IPAHostStatusRow(renewal: renewal) { signingDetails = true } renew: { renewing = true }
                Toggle("Nhắc trước hạn 24 giờ", isOn: Binding(
                    get: { renewal.remind },
                    set: { on in
                        Task {
                            if !(await renewal.setRemind(on)) {
                                message = String(localized: "Chưa được phép gửi thông báo. Hãy bật thông báo cho Extension trong Cài đặt của iPhone.", bundle: .app)
                            }
                        }
                    }))
            }

            if !library.apps.isEmpty {
                Section {
                    NavigationLink {
                        IPAOrderScreen()
                    } label: {
                        Label("Thứ tự ứng dụng", systemImage: "arrow.up.arrow.down")
                    }
                }
            }

            Section {
                LabeledContent("Chứng chỉ") {
                    Text(summary.has ? (summary.fromZeus ? String(localized: "Của Zeus", bundle: .app) : String(localized: "Đã nhập", bundle: .app)) : String(localized: "Chưa có", bundle: .app))
                }
                if let expires = summary.expires {
                    LabeledContent("Hết hạn", value: expires.formatted(date: .abbreviated, time: .shortened))
                }
                if let problem = summary.problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                Button {
                    importing = true
                } label: {
                    Label("Nhập chứng chỉ (.p12)", systemImage: "square.and.arrow.down")
                }
                if summary.zeusBundled {
                    Button {
                        notice = library.runtime.useZeusCertificate()
                            ? String(localized: "Đang dùng chứng chỉ của Zeus.", bundle: .app)
                            : String(localized: "Không dùng được chứng chỉ của Zeus.", bundle: .app)
                        summary = library.runtime.certificateSummary()
                    } label: {
                        Label("Dùng chứng chỉ của Zeus", systemImage: "arrow.uturn.backward")
                    }
                }
                NavigationLink(value: IPARoute.setupCheck) {
                    Label("Kiểm tra thiết lập", systemImage: "stethoscope")
                }
            } header: {
                Text("Chứng chỉ ký ứng dụng")
            } footer: {
                Text("Dùng chính chứng chỉ đã cài Extension. Chứng chỉ và mật khẩu chỉ lưu trên iPhone này.")
            }
            .disabled(!library.runtime.isAvailable)

            Section {
                NavigationLink {
                    IPALicensesScreen()
                } label: {
                    Label("Giấy phép mã nguồn mở", systemImage: "doc.text")
                }
            }
        }
        .navigationTitle("Cài đặt IPA")
        .onAppear { summary = library.runtime.certificateSummary() }
        .task {
            if !library.loadedOnce { await library.reload() }
            await renewal.refresh()
        }
        .sheet(isPresented: $renewing) {
            IPARenewSheet(library: library, renewal: renewal)
        }
        .sheet(isPresented: $signingDetails) {
            IPAHostSigningSheet(signing: renewal.signing)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [UTType(filenameExtension: "p12") ?? .data, .pkcs12]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) {
                password = ""
                p12 = data
            } else {
                message = String(localized: "Không đọc được tệp chứng chỉ.", bundle: .app)
            }
        }
        .alert("Mật khẩu chứng chỉ", isPresented: Binding(get: { p12 != nil }, set: { if !$0 { p12 = nil } })) {
            SecureField("Mật khẩu", text: $password)
            Button("Nhập") {
                guard let data = p12 else { return }
                let pass = password
                p12 = nil
                password = ""
                Task {
                    if let error = await library.runtime.importCertificate(data, password: pass) {
                        message = error
                    } else {
                        notice = String(localized: "Đã lưu chứng chỉ.", bundle: .app)
                    }
                    summary = library.runtime.certificateSummary()
                }
            }
            Button("Huỷ", role: .cancel) { password = "" }
        } message: {
            Text("Mật khẩu của tệp .p12, không phải mật khẩu Apple ID.")
        }
        .errorAlert($message)
        .noticeAlert($notice)
    }
}

/// ExtensionIOS's own signing: when it stops opening (exact and relative; a tap shows the details), and "Gia hạn toàn
/// bộ" under it, lined up with the text.
struct IPAHostStatusRow: View {
    let renewal: IPARenewal
    let details: () -> Void
    let renew: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Space.m) {
            Image(systemName: renewal.isExpiringSoon ? "exclamationmark.shield.fill" : "checkmark.shield.fill")
                .font(.title2)
                .foregroundStyle(renewal.signing.expires == nil ? Color.secondary : (renewal.isExpiringSoon ? .orange : .green))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.m) {
                Button(action: details) {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text("Extension").font(.body.weight(.semibold))
                        if let expires = renewal.signing.expires {
                            Text("Hết hạn \(expires.formatted(date: .abbreviated, time: .shortened))")
                                .font(.footnote)
                            Text(expires, style: .relative)
                                .font(.footnote)
                                .foregroundStyle(renewal.isExpiringSoon ? .orange : .secondary)
                        } else {
                            Text("Hạn: Chưa xác định").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Xem chi tiết chữ ký")
                renewButton
            }
        }
        // the same room above the text and under the button
        .padding(.vertical, Space.xs)
    }

    private var renewButton: some View {
        Button("Gia hạn toàn bộ", action: renew)
            .buttonStyle(.glass)
            .controlSize(.regular)
    }
}

/// Thứ tự ứng dụng: every app, dragged into the order the library shows (its sort becomes "Tự sắp xếp").
struct IPAOrderScreen: View {
    @State private var library = IPALibrary.shared

    var body: some View {
        List {
            Section {
                ForEach(library.arranged) { app in
                    HStack(spacing: Space.m) {
                        IPAIcon(image: library.icons[app.id], name: library.name(of: app), size: Size.appIconSmall)
                        Text(library.name(of: app)).lineLimit(1)
                    }
                }
                .onMove { library.move(from: $0, to: $1) }
            } footer: {
                Text("Kéo để sắp xếp. Danh sách ứng dụng sẽ theo thứ tự này.")
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Thứ tự ứng dụng")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Kiểm tra thiết lập: everything opening apps needs, tried for real on this iPhone.
struct IPASetupCheckScreen: View {
    /// What is checked, in this order.
    private nonisolated enum Check {
        case apps, validity, certificate, certificateValidity, signing

        var title: LocalizedStringKey {
            switch self {
            case .apps: "Ứng dụng IPA"
            case .validity: "Thời hạn của Extension"
            case .certificate: "Chứng chỉ"
            case .certificateValidity: "Hiệu lực chứng chỉ"
            case .signing: "Ký ứng dụng"
            }
        }
    }

    private nonisolated enum Outcome {
        case checking, passed(String), failed(String), unknown(String)
    }

    private nonisolated struct Row: Identifiable {
        let check: Check
        var outcome: Outcome
        var id: Check { check }
    }

    @State private var rows: [Row] = []
    @State private var running = false
    private let runtime = IPARuntime.shared

    var body: some View {
        List {
            Section {
                ForEach(rows) { row in
                    HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                        icon(row.outcome)
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text(row.check.title).font(.body.weight(.semibold))
                            switch row.outcome {
                            case .checking: Text("Đang kiểm tra…").foregroundStyle(.secondary)
                            case .passed(let text), .failed(let text), .unknown(let text):
                                Text(text).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        }
                    }
                }
            } footer: {
                Text("Mọi mục màu xanh: ứng dụng sẵn sàng để cài và mở.")
            }
            Section {
                Button("Kiểm tra lại") { Task { await run() } }.disabled(running)
            }
        }
        .navigationTitle("Kiểm tra thiết lập")
        .task { await run() }
    }

    @ViewBuilder private func icon(_ outcome: Outcome) -> some View {
        switch outcome {
        case .checking: ProgressView()
        case .passed: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed: Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        case .unknown: Image(systemName: "info.circle.fill").foregroundStyle(.secondary)
        }
    }

    private func set(_ check: Check, _ outcome: Outcome) {
        if let i = rows.firstIndex(where: { $0.check == check }) { rows[i].outcome = outcome } else { rows.append(Row(check: check, outcome: outcome)) }
    }

    /// Each check once the one before it passed, as far as it can go.
    private func run() async {
        running = true
        defer { running = false }
        rows = []
        guard runtime.isAvailable else {
            set(.apps, .failed(IPARuntime.missing))
            return
        }
        set(.apps, .passed(String(localized: "Sẵn sàng.", bundle: .app)))
        set(.validity, validity())
        let summary = runtime.certificateSummary()
        guard summary.has else {
            set(.certificate, .failed(String(localized: "Chưa có chứng chỉ. Hãy nhập chứng chỉ trong Cài đặt IPA.", bundle: .app)))
            return
        }
        if let own = summary.teamOfApp, let team = summary.team, own != team {
            set(.certificate, .failed(String(localized: "Chứng chỉ không khớp với Extension. Hãy nhập đúng chứng chỉ đã dùng để cài Extension.", bundle: .app)))
        } else {
            set(.certificate, .passed(summary.fromZeus ? String(localized: "Của Zeus", bundle: .app) : String(localized: "Đã nhập", bundle: .app)))
        }
        set(.certificateValidity, .checking)
        set(.certificateValidity, await certificateValidity())
        set(.signing, .checking)
        if let error = await runtime.checkSigning() {
            set(.signing, .failed(error))
        } else {
            set(.signing, .passed(String(localized: "Hoạt động bình thường.", bundle: .app)))
        }
    }

    private func validity() -> Outcome {
        guard let expires = IPAHostSigning.current().expires else {
            return .unknown(String(localized: "Chưa xác định.", bundle: .app))
        }
        guard expires > .now else { return .failed(String(localized: "Đã hết hạn.", bundle: .app)) }
        return .passed(String(localized: "Hết hạn \(expires.formatted(date: .abbreviated, time: .shortened))", bundle: .app))
    }

    private func certificateValidity() async -> Outcome {
        let apple = await runtime.checkCertificate()
        switch apple.status {
        case 0:
            guard let expires = apple.expires else { return .passed(String(localized: "Còn hiệu lực.", bundle: .app)) }
            return .passed(String(localized: "Còn hiệu lực tới \(expires.formatted(date: .abbreviated, time: .omitted)).", bundle: .app))
        case 1: return .failed(String(localized: "Chứng chỉ đã bị thu hồi.", bundle: .app))
        default: return .unknown(String(localized: "Chưa kiểm tra được. Hãy kết nối mạng rồi thử lại.", bundle: .app))
        }
    }
}

/// The license texts copied into the app with the runtime (Licenses/*.txt).
struct IPALicensesScreen: View {
    var body: some View {
        List {
            Section {
                ForEach(Self.licenses, id: \.self) { name in
                    NavigationLink(name) { IPALicenseText(file: name) }
                }
            } footer: {
                Text("Tính năng Ứng dụng IPA sử dụng zContainer và LiveContainer, theo giấy phép GNU AGPL-3.0.")
            }
        }
        .navigationTitle("Giấy phép")
    }

    static var licenses: [String] {
        guard let folder = Bundle.main.url(forResource: "Licenses", withExtension: nil),
              let files = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return [] }
        return files.filter { $0.hasSuffix(".txt") }.map { String($0.dropLast(4)) }.sorted()
    }
}

struct IPALicenseText: View {
    let file: String

    var body: some View {
        ScrollView {
            Text(verbatim: text)
                .font(.footnote.monospaced())
                .textSelection(.enabled)
                .padding(Space.l)
        }
        .navigationTitle(file)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var text: String {
        Bundle.main.url(forResource: "Licenses", withExtension: nil)
            .flatMap { try? String(contentsOf: $0.appendingPathComponent(file + ".txt"), encoding: .utf8) } ?? ""
    }
}
