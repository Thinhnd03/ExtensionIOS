import SwiftUI
import UniformTypeIdentifiers

/// Cài đặt IPA: Extension's own expiry with "Gia hạn toàn bộ", which apps are pinned, the Shortcut that renews
/// Extension through Zeus and the reminder, the signing certificate, and the runtime's licenses (zContainer /
/// LiveContainer, AGPL-3.0).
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
        @Bindable var renewal = renewal
        List {
            Section {
                IPAHostStatusRow(renewal: renewal) { signingDetails = true } renew: { renewing = true }
            }

            if !library.apps.isEmpty {
                Section {
                    ForEach(pinOrder) { app in
                        Toggle(isOn: Binding(
                            get: { library.prefs[app.id]?.pinnedAt != nil },
                            set: { on in if on != (library.prefs[app.id]?.pinnedAt != nil) { library.togglePin(app) } })) {
                            HStack(spacing: Space.m) {
                                IPAIcon(image: library.icons[app.id], name: library.name(of: app), size: Size.appIconSmall)
                                Text(library.name(of: app)).lineLimit(1)
                            }
                        }
                    }
                } header: {
                    Text("Ghim")
                } footer: {
                    Text("Ứng dụng đã ghim luôn ở đầu danh sách, theo thứ tự ghim.")
                }
            }

            Section {
                LabeledContent("Phím tắt") {
                    TextField(IPARenewal.defaultShortcut, text: $renewal.shortcutName)
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Button {
                    Task { _ = await renewal.runShortcut() }
                } label: {
                    Label("Chạy thử", systemImage: "play.fill")
                }
                .disabled(renewal.shortcutURL() == nil)
                Toggle("Nhắc trước hạn 24 giờ", isOn: Binding(
                    get: { renewal.remind },
                    set: { on in
                        Task {
                            if !(await renewal.setRemind(on)) {
                                message = String(localized: "Chưa được phép gửi thông báo. Hãy bật thông báo cho Extension trong Cài đặt của iPhone.")
                            }
                        }
                    }))
            } header: {
                Text("Gia hạn qua Zeus")
            } footer: {
                Text("Tạo phím tắt trong ứng dụng Phím tắt với tác vụ “Refresh All Apps” của Zeus, đặt đúng tên ở trên.")
            }

            Section {
                LabeledContent("Chứng chỉ") {
                    Text(summary.has ? (summary.fromZeus ? String(localized: "Của Zeus") : String(localized: "Đã nhập")) : String(localized: "Chưa có"))
                }
                if let team = summary.team { LabeledContent("Team", value: team) }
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
                            ? String(localized: "Đã dùng lại chứng chỉ Zeus gửi kèm Extension.")
                            : String(localized: "Không dùng được chứng chỉ Zeus gửi kèm.")
                        summary = library.runtime.certificateSummary()
                    } label: {
                        Label("Dùng chứng chỉ Zeus gửi kèm", systemImage: "arrow.uturn.backward")
                    }
                }
                NavigationLink(value: IPARoute.setupCheck) {
                    Label("Kiểm tra thiết lập", systemImage: "stethoscope")
                }
            } header: {
                Text("Chứng chỉ ký ứng dụng")
            } footer: {
                Text("Chỉ nhập chứng chỉ đã ký Extension (cùng team) khi Zeus không gửi kèm. Mật khẩu chỉ dùng trên máy này.")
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
                message = String(localized: "Không đọc được tệp chứng chỉ.")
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
                        notice = String(localized: "Đã lưu chứng chỉ. Hãy chạy Kiểm tra thiết lập.")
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

    /// Every app by name: the rows stay in place while pins are switched (the library shows pinned apps first).
    private var pinOrder: [IPAInstalledApp] {
        library.apps.sorted { library.name(of: $0).localizedStandardCompare(library.name(of: $1)) == .orderedAscending }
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
        .padding(.vertical, Space.xs)
    }

    private var renewButton: some View {
        Button("Gia hạn toàn bộ", action: renew)
            .buttonStyle(.glass)
            .controlSize(.regular)
            .frame(minHeight: Size.control)
    }
}

/// Kiểm tra thiết lập: everything opening apps without JIT needs, checked with this app's real bundle ID.
struct IPASetupCheckScreen: View {
    enum CheckState: Equatable {
        case checking, passed(String), failed(String), info(String)
    }

    @State private var rows: [(String, CheckState)] = []
    @State private var running = false
    private let runtime = IPARuntime.shared

    var body: some View {
        List {
            Section {
                ForEach(rows, id: \.0) { title, state in
                    HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                        icon(state)
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text(title).font(.body.weight(.semibold))
                            switch state {
                            case .checking: Text("Đang kiểm tra…").foregroundStyle(.secondary)
                            case .passed(let text), .failed(let text), .info(let text):
                                Text(text).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        }
                    }
                }
            } footer: {
                Text("Thiếu chứng chỉ: nhập chứng chỉ đã ký Extension trong Cài đặt IPA. Chứng chỉ không khớp team: ứng dụng ký bằng nó sẽ không mở được.")
            }
            Section {
                Button("Kiểm tra lại") { Task { await check() } }.disabled(running)
            }
        }
        .navigationTitle("Kiểm tra thiết lập")
        .task { await check() }
    }

    @ViewBuilder private func icon(_ state: CheckState) -> some View {
        switch state {
        case .checking: ProgressView()
        case .passed: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .failed: Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        case .info: Image(systemName: "info.circle.fill").foregroundStyle(.secondary)
        }
    }

    private func set(_ title: String, _ state: CheckState) {
        if let i = rows.firstIndex(where: { $0.0 == title }) { rows[i].1 = state } else { rows.append((title, state)) }
    }

    private func check() async {
        running = true
        defer { running = false }
        rows = []
        let bundleID = Bundle.main.bundleIdentifier ?? "?"
        let signing = IPAHostSigning.current()
        set(String(localized: "Bundle ID"), .info(bundleID))
        guard runtime.isAvailable else {
            set(String(localized: "Bộ chạy IPA"), .failed(IPARuntime.missing))
            return
        }
        set(String(localized: "Bộ chạy IPA"), .passed(String(localized: "Có trong bản Extension này.")))
        if let expires = signing.expires {
            set(String(localized: "Hồ sơ cấp phép"), expires > .now
                ? .passed(String(localized: "Hết hạn \(expires.formatted(date: .abbreviated, time: .shortened))"))
                : .failed(String(localized: "Đã hết hạn.")))
        } else {
            set(String(localized: "Hồ sơ cấp phép"), .info(String(localized: "Chưa xác định (không đọc được embedded.mobileprovision).")))
        }
        let summary = runtime.certificateSummary()
        set(String(localized: "App Group"), summary.appGroup.isEmpty || summary.appGroup == "Unknown"
            ? .info(String(localized: "Không có."))
            : .passed(summary.appGroup))
        guard summary.has else {
            set(String(localized: "Chứng chỉ"), .failed(String(localized: "Thiếu chứng chỉ. Zeus chưa gửi kèm chứng chỉ cho bản Extension này: hãy nhập chứng chỉ trong Cài đặt IPA.")))
            return
        }
        if let own = summary.teamOfApp, let team = summary.team, own != team {
            set(String(localized: "Chứng chỉ"), .failed(String(localized: "Chứng chỉ không khớp: team \(team), còn Extension do team \(own) ký.")))
        } else {
            set(String(localized: "Chứng chỉ"), .passed(summary.fromZeus ? String(localized: "Của Zeus.") : String(localized: "Đã nhập.")))
        }
        set(String(localized: "Apple xác nhận chứng chỉ"), .checking)
        let apple = await runtime.checkCertificate()
        switch apple.status {
        case 0: set(String(localized: "Apple xác nhận chứng chỉ"), .passed(apple.expires.map { String(localized: "Còn hiệu lực tới \($0.formatted(date: .abbreviated, time: .omitted)).") } ?? String(localized: "Còn hiệu lực.")))
        case 1: set(String(localized: "Apple xác nhận chứng chỉ"), .failed(String(localized: "Chứng chỉ đã bị thu hồi.")))
        default: set(String(localized: "Apple xác nhận chứng chỉ"), .info(apple.error ?? String(localized: "Không hỏi được Apple (cần mạng).")))
        }
        set(String(localized: "Ký không cần JIT"), .checking)
        if let error = await runtime.checkSigning() {
            set(String(localized: "Ký không cần JIT"), .failed(error))
        } else {
            set(String(localized: "Ký không cần JIT"), .passed(String(localized: "Ký thử thành công, iOS chấp nhận chữ ký.")))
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
                Text("Bộ chạy IPA dùng mã nguồn zContainer và LiveContainer, theo giấy phép GNU AGPL-3.0.")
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
