import SwiftUI
import UniformTypeIdentifiers

/// Cài đặt IPA: the Shortcut that renews Extension through Zeus, the reminder, how apps open by default, the signing
/// certificate, and where the runtime comes from (zContainer / LiveContainer, AGPL-3.0).
struct IPASettingsScreen: View {
    @State private var library = IPALibrary.shared
    @State private var renewal = IPARenewal.shared
    @State private var summary = IPARuntime.CertificateSummary()
    @State private var importing = false
    @State private var p12: Data?
    @State private var password = ""
    @State private var message: String?
    @State private var notice: String?

    var body: some View {
        @Bindable var library = library
        @Bindable var renewal = renewal
        List {
            Section {
                TextField("Tên phím tắt", text: $renewal.shortcutName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button {
                    Task { _ = await renewal.runShortcut() }
                } label: {
                    Label("Chạy thử", systemImage: "play.fill")
                }
                .disabled(renewal.shortcutURL() == nil)
                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Cách tạo phím tắt").font(.subheadline.weight(.semibold))
                    Text("1. Mở ứng dụng Phím tắt, chạm + để tạo phím tắt mới.")
                    Text("2. Thêm tác vụ của Zeus: “Refresh All Apps”.")
                    Text("3. Đặt tên “\(IPARenewal.defaultShortcut)” (hoặc tên bạn nhập ở trên) rồi lưu.")
                    Text("Không cần phím tắt để cài hay mở ứng dụng; nếu không dùng, mở Zeus → Library → Refresh All.")
                        .foregroundStyle(.secondary)
                }
                .font(.footnote)
                .padding(.vertical, Space.xs)
            } header: {
                Text("Gia hạn qua Zeus")
            }

            Section {
                Toggle("Nhắc trước hạn 24 giờ", isOn: Binding(
                    get: { renewal.remind },
                    set: { on in
                        Task {
                            if !(await renewal.setRemind(on)) {
                                message = String(localized: "Chưa được phép gửi thông báo. Hãy bật thông báo cho Extension trong Cài đặt của iPhone.")
                            }
                        }
                    }))
            } footer: {
                Text("Một thông báo trên iPhone này, 24 giờ trước khi Extension hết hạn. Lịch nhắc tự đổi khi hạn đổi.")
            }

            Section {
                Picker("Mặc định", selection: $library.defaultOpenMode) {
                    Text("Toàn màn hình").tag(IPAOpenMode.fullScreen)
                    if library.runtime.supportsWindows {
                        Text("Trong cửa sổ").tag(IPAOpenMode.window)
                    }
                }
            } header: {
                Text("Mở ứng dụng")
            } footer: {
                Text("Toàn màn hình: ứng dụng chiếm cả màn hình như một ứng dụng thường; dùng nút nổi Trang chủ để quay về thư viện. Mỗi ứng dụng có thể chọn riêng trong phần chi tiết.")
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
                Text("Chỉ nhập chứng chỉ chính đã ký Extension (cùng team), khi Zeus không gửi kèm. Mật khẩu chỉ dùng trên máy này; Extension không hỏi mật khẩu Apple ID và không tạo hay thu hồi chứng chỉ.")
            }
            .disabled(!library.runtime.isAvailable)

            Section {
                NavigationLink {
                    IPAAboutScreen()
                } label: {
                    Label("Giới thiệu bộ chạy IPA", systemImage: "info.circle")
                }
            }
        }
        .navigationTitle("Cài đặt IPA")
        .onAppear { summary = library.runtime.certificateSummary() }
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
        .alert("Xong", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(notice ?? "")
        }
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
            ? .info(String(localized: "Không có: ứng dụng vẫn chạy, nhưng không mở được trong cửa sổ."))
            : .passed(summary.appGroup))
        set(String(localized: "Mở trong cửa sổ"), runtime.supportsWindows
            ? .passed(String(localized: "Có phần mở rộng LiveProcess."))
            : .info(String(localized: "Không có phần mở rộng LiveProcess: chỉ mở toàn màn hình.")))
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

/// Where the runtime comes from, its license and what ExtensionIOS changed in it.
struct IPAAboutScreen: View {
    var body: some View {
        List {
            Section {
                Text("Bộ chạy IPA dùng mã nguồn zContainer (bản LiveContainer chỉnh cho Zeus), nhánh zcontainer, commit d166a95.")
                Link("github.com/getzeusapp/LiveContainer", destination: URL(string: "https://github.com/getzeusapp/LiveContainer/tree/d166a95d4f2fe1af9f6aa8b8055ffdc4bfd9bfb0")!)
                Link("LiveContainer", destination: URL(string: "https://github.com/LiveContainer/LiveContainer")!)
            } header: {
                Text("Nguồn")
            } footer: {
                Text("Công sức chính thuộc về các tác giả LiveContainer và zContainer. zContainer không do LiveContainer phát hành hay hỗ trợ.")
            }
            Section("Thay đổi trong Extension") {
                Text("Giao diện của Extension chạy thay giao diện zContainer; khởi động, ký và chạy ứng dụng giữ nguyên.")
                Text("Cài từ màn xem trước của Extension (không hỏi lại), chuỗi chữ của zContainer nằm trong bảng riêng, nhóm keychain theo Bundle ID của Extension.")
            }
            Section {
                Text("zContainer và LiveContainer phát hành theo GNU Affero General Public License v3.0. Bản Extension có bộ chạy này cũng theo giấy phép đó; mã nguồn đầy đủ được giữ cùng bản build. Phần mềm không kèm bảo hành.")
                ForEach(IPAAboutScreen.licenses, id: \.self) { name in
                    NavigationLink(name) { IPALicenseText(file: name) }
                }
            } header: {
                Text("Giấy phép")
            }
        }
        .navigationTitle("Giới thiệu")
    }

    /// The license texts copied into the app with the runtime (Licenses/*.txt).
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
