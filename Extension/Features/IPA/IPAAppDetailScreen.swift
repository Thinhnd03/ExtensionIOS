import SwiftUI

/// One installed app: what it is, its signature, how it opens, and managing it (pin, name, update, re-sign, remove).
struct IPAAppDetailScreen: View {
    let appID: String
    @State private var library = IPALibrary.shared
    @State private var renaming = false
    @State private var newName = ""
    @State private var removing = false
    @State private var picking = false
    @State private var install: IPAInstallFlow?
    @State private var signing = false
    @State private var signProgress = 0.0
    @State private var message: String?
    @State private var notice: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let app = library.app(appID) {
                list(app)
            } else {
                ContentUnavailableView("Ứng dụng đã được gỡ", systemImage: "square.stack.3d.up.slash")
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert($message)
        .alert("Xong", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(notice ?? "")
        }
        .task { if !library.loadedOnce { await library.reload() } }
    }

    private func list(_ app: IPAInstalledApp) -> some View {
        let prefs = library.prefs[app.id] ?? IPAAppPrefs()
        let name = library.name(of: app)
        return List {
            Section {
                HStack(spacing: Space.l) {
                    IPAIcon(image: library.icons[app.id], name: name, size: 72)
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(name).font(.title2.bold())
                        if name != app.name { Text(app.name).foregroundStyle(.secondary) }
                        Text(app.versionText).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, Space.xs)
                HStack(spacing: Space.s) {
                    Button {
                        Task { await open(app, .fullScreen) }
                    } label: {
                        Label("Mở toàn màn hình", systemImage: "arrow.up.left.and.arrow.down.right")
                            .frame(maxWidth: .infinity, minHeight: Size.control)
                    }
                    .buttonStyle(.glassProminent)
                    if library.runtime.supportsWindows {
                        Button {
                            Task { await open(app, .window) }
                        } label: {
                            Label("Mở trong cửa sổ", systemImage: "macwindow")
                                .frame(maxWidth: .infinity, minHeight: Size.control)
                        }
                        .buttonStyle(.glass)
                    }
                }
                .disabled(library.busy != nil || app.executableProblem != nil)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            Section("Thông tin") {
                LabeledContent("Bundle ID") {
                    Text(app.bundleID).textSelection(.enabled).multilineTextAlignment(.trailing)
                }
                .contextMenu {
                    Button { UIPasteboard.general.string = app.bundleID } label: { Label("Sao chép", systemImage: "doc.on.doc") }
                }
                LabeledContent("Phiên bản", value: app.versionText)
                if let size = library.sizes[app.id] {
                    LabeledContent("Ứng dụng", value: ByteCountFormatter.string(fromByteCount: size.app, countStyle: .file))
                    LabeledContent("Dữ liệu", value: ByteCountFormatter.string(fromByteCount: size.data, countStyle: .file))
                }
                LabeledContent("Mở gần nhất") {
                    if let date = app.lastLaunched {
                        Text(date.formatted(date: .abbreviated, time: .shortened))
                    } else {
                        Text("Chưa mở")
                    }
                }
                if let installed = app.installed {
                    LabeledContent("Cài lúc", value: installed.formatted(date: .abbreviated, time: .shortened))
                }
            }

            Section {
                LabeledContent("Chữ ký") {
                    Text(signText(library.signStates[app.id]))
                        .foregroundStyle(library.signStates[app.id]?.needsAction == true ? .orange : .secondary)
                }
                if let problem = app.executableProblem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                Button {
                    Task { await resign(app) }
                } label: {
                    if signing {
                        HStack {
                            Text("Đang ký…")
                            Spacer()
                            ProgressView(value: signProgress).frame(width: 80)
                        }
                    } else {
                        Label("Ký lại", systemImage: "signature")
                    }
                }
                .disabled(signing || library.busy != nil)
            } header: {
                Text("Chữ ký")
            } footer: {
                Text("Ứng dụng được ký bằng chứng chỉ đã lưu trong Extension. Ký lại không đổi hạn của Extension: hạn đó do Zeus gia hạn.")
            }

            Section {
                Picker("Chế độ mở", selection: Binding(
                    get: { prefs.openMode },
                    set: { mode in library.update(app.id) { $0.openMode = mode } })) {
                    Text("Theo mặc định").tag(IPAOpenMode?.none)
                    Text("Toàn màn hình").tag(Optional(IPAOpenMode.fullScreen))
                    if library.runtime.supportsWindows {
                        Text("Trong cửa sổ").tag(Optional(IPAOpenMode.window))
                    }
                }
                Toggle("Khoá bằng Face ID", isOn: Binding(
                    get: { prefs.locked },
                    set: { on in
                        Task {
                            // turning the lock off asks Face ID too
                            if !on, !(await DeviceLock.unlock(reason: String(localized: "Bỏ khoá \(name)"))) { return }
                            library.update(app.id) { $0.locked = on }
                        }
                    }))
            } header: {
                Text("Mở")
            } footer: {
                if !library.runtime.supportsWindows {
                    Text("Bản Extension này không có phần mở rộng để mở ứng dụng trong cửa sổ, nên chỉ mở toàn màn hình.")
                } else {
                    Text("Khoá chỉ hỏi Face ID trước khi mở; ứng dụng không được cách ly như một ứng dụng cài riêng.")
                }
            }

            Section("Quản lý") {
                Button {
                    library.togglePin(app)
                } label: {
                    Label(prefs.pinnedAt == nil ? "Ghim" : "Bỏ ghim", systemImage: prefs.pinnedAt == nil ? "pin" : "pin.slash")
                }
                Button {
                    newName = prefs.customName ?? ""
                    renaming = true
                } label: {
                    Label("Đổi tên hiển thị", systemImage: "character.cursor.ibeam")
                }
                Button {
                    picking = true
                } label: {
                    Label("Cập nhật từ tệp", systemImage: "arrow.down.doc")
                }
                .disabled(library.busy != nil)
                Button(role: .destructive) {
                    removing = true
                } label: {
                    Label("Gỡ ứng dụng", systemImage: "trash")
                }
                .disabled(library.busy != nil)
            }
        }
        .navigationTitle(name)
        .alert("Đổi tên hiển thị", isPresented: $renaming) {
            TextField(app.name, text: $newName)
            Button("Lưu") {
                let text = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                library.update(app.id) { $0.customName = text.isEmpty ? nil : text }
            }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Chỉ đổi tên trong thư viện này, không đổi ứng dụng.")
        }
        .confirmationDialog("Gỡ \(name)?", isPresented: $removing, titleVisibility: .visible) {
            Button("Gỡ và giữ dữ liệu", role: .destructive) { Task { await remove(app, deleteData: false) } }
            Button("Xoá cả ứng dụng và dữ liệu", role: .destructive) { Task { await remove(app, deleteData: true) } }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Giữ dữ liệu: khi cài lại ứng dụng này, bạn có thể dùng lại dữ liệu cũ.")
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: IPAInstallFlow.types) { result in
            if case .success(let url) = result {
                let flow = IPAInstallFlow(library: library, expecting: app)
                install = flow
                flow.start(url)
            }
        }
        .sheet(item: $install) { flow in
            IPAInstallSheet(flow: flow) { opened in
                install = nil
                if let opened { Task { await open(opened, nil) } }
            }
        }
    }

    private func signText(_ state: IPASignState?) -> String {
        switch state {
        case .valid: String(localized: "Hợp lệ")
        case .needsSigning: String(localized: "Cần ký lại")
        case .noCertificate: String(localized: "Thiếu chứng chỉ để ký")
        case .notSigned: String(localized: "Không ký (cần JIT)")
        case .unknown, nil: String(localized: "Chưa kiểm tra được")
        }
    }

    private func open(_ app: IPAInstalledApp, _ mode: IPAOpenMode?) async {
        let result = await library.open(app, mode: mode)
        if let error = result.error { message = error }
    }

    private func resign(_ app: IPAInstalledApp) async {
        signing = true
        signProgress = 0
        defer { signing = false }
        let result = await library.exclusive("sign") { () async -> String? in
            await library.runtime.resign(app.id) { value in Task { @MainActor in signProgress = value } }
        }
        await library.reload()
        switch result {
        case nil: message = String(localized: "Đang có thao tác khác (cài, ký hoặc mở ứng dụng). Hãy thử lại sau.")
        case .some(nil): notice = String(localized: "Đã ký lại và iOS chấp nhận chữ ký.")
        case .some(.some(let error)): message = error
        }
    }

    private func remove(_ app: IPAInstalledApp, deleteData: Bool) async {
        let result = await library.exclusive("remove") { () async -> String? in
            await library.runtime.uninstall(app.id, deleteData: deleteData)
        }
        await library.reload()
        switch result {
        case nil: message = String(localized: "Đang có thao tác khác (cài, ký hoặc mở ứng dụng). Hãy thử lại sau.")
        case .some(nil): dismiss()
        case .some(.some(let error)): message = error
        }
    }
}
