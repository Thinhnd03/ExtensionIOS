import SwiftUI

/// One installed app: what it is, its signature, the Face ID lock, and managing it (name, update, re-sign, remove).
/// The apps' order is set in Cài đặt IPA → Thứ tự ứng dụng.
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
        .noticeAlert($notice)
        .task { if !library.loadedOnce { await library.reload() } }
    }

    private func list(_ app: IPAInstalledApp) -> some View {
        let prefs = library.prefs[app.id] ?? IPAAppPrefs()
        let name = library.name(of: app)
        return List {
            Section {
                VStack(alignment: .leading, spacing: Space.l) {
                    HStack(spacing: Space.l) {
                        IPAIcon(image: library.icons[app.id], name: name, size: Size.appIconLarge)
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text(name).font(.title2.bold()).lineLimit(2)
                            if name != app.name { Text(app.name).foregroundStyle(.secondary).lineLimit(1) }
                            Text(app.versionText).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Button {
                        Task { await open(app) }
                    } label: {
                        Label("Mở", systemImage: "play.fill")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: Size.control)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(library.busy != nil || app.executableProblem != nil)
                }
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
                LabeledContent("Trạng thái") {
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
                            ProgressView(value: signProgress).frame(width: Size.rowProgress)
                        }
                    } else {
                        Label("Ký lại", systemImage: "signature")
                    }
                }
                .disabled(signing || library.busy != nil)
            } header: {
                Text("Chữ ký")
            } footer: {
                Text("Ký bằng chứng chỉ đã lưu trong Extension; không đổi hạn của Extension.")
            }

            Section {
                Toggle("Khoá bằng Face ID", isOn: Binding(
                    get: { prefs.locked },
                    set: { on in
                        Task {
                            // turning the lock off asks Face ID too
                            if !on, !(await DeviceLock.unlock(reason: String(localized: "Bỏ khoá \(name)"))) { return }
                            library.update(app.id) { $0.locked = on }
                        }
                    }))
            } footer: {
                Text("Khoá chỉ hỏi Face ID trước khi mở; ứng dụng không được cách ly như một ứng dụng cài riêng.")
            }

            Section("Quản lý") {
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
                if let opened { Task { await open(opened) } }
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

    private func open(_ app: IPAInstalledApp) async {
        if let error = await library.open(app) { message = error }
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
        case nil: message = IPALibrary.busyMessage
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
        case nil: message = IPALibrary.busyMessage
        case .some(nil): dismiss()
        case .some(.some(let error)): message = error
        }
    }
}
