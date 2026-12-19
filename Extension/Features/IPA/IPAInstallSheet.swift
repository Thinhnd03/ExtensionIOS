import SwiftUI
import UniformTypeIdentifiers

/// One install, from the file picked to the app in the list: a private copy of the file, the package checked, the
/// preview (nothing installs until "Cài đặt"), then the runtime unpacks and signs it. The original file is never
/// changed; the copy is deleted however it ends.
@Observable
final class IPAInstallFlow: Identifiable {
    enum Phase: Equatable {
        case copying
        case checking
        case preview
        case installing
        case done(IPAInstalledApp, warning: String?)
        case failed(String, canRetry: Bool)
    }

    /// What happens to an app already installed with the same bundle ID.
    enum Choice: Hashable {
        /// Replace this copy, keeping its data (the default).
        case update(String)
        /// A separate app beside it.
        case new
    }

    static let types: [UTType] = [UTType(filenameExtension: "ipa"), UTType(filenameExtension: "tipa")].compactMap { $0 } + [.zip]

    private(set) var phase: Phase = .copying
    private(set) var package: IPAPackage?
    private(set) var existing: [IPAInstalledApp] = []
    private(set) var leftData: [IPALeftData] = []
    private(set) var progress: Double = 0
    var choice: Choice = .new
    /// Data an earlier copy left, to use again (new installs only).
    var reuseData: String?

    let library: IPALibrary
    /// For "Cập nhật từ tệp": the app this file must be a version of.
    let expecting: IPAInstalledApp?
    @ObservationIgnored private var folder: URL?
    @ObservationIgnored private var copy: URL?
    @ObservationIgnored private var cancelled = false
    @ObservationIgnored private var source: URL?

    init(library: IPALibrary, expecting: IPAInstalledApp?) {
        self.library = library
        self.expecting = expecting
    }

    // MARK: copy and check

    func start(_ url: URL) {
        source = url
        phase = .copying
        Task { await prepare(url) }
    }

    func retry() {
        guard let source else { return }
        cleanUp()
        cancelled = false
        start(source)
    }

    private func prepare(_ url: URL) async {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("IPAImport-\(UUID().uuidString)", isDirectory: true)
        self.folder = folder
        // a private copy: the picked file stays as it is, and its access ends as soon as it is copied
        let copied: Result<URL, IPAPackageError> = await Task.detached(priority: .userInitiated) {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let target = folder.appendingPathComponent("app.ipa")
                try FileManager.default.copyItem(at: url, to: target)
                return .success(target)
            } catch {
                return .failure(.unreadable)
            }
        }.value
        guard !cancelled else { cleanUp(); return }
        let copyURL: URL
        switch copied {
        case .failure(let error):
            fail(error.localizedDescription, canRetry: true)
            return
        case .success(let url):
            copyURL = url
            self.copy = url
        }
        phase = .checking
        let inspected: Result<IPAPackage, IPAPackageError> = await Task.detached(priority: .userInitiated) {
            do {
                return .success(try IPAPackage.inspect(copyURL))
            } catch let error as IPAPackageError {
                return .failure(error)
            } catch {
                return .failure(.unreadable)
            }
        }.value
        guard !cancelled else { cleanUp(); return }
        switch inspected {
        case .failure(let error):
            fail(error.localizedDescription, canRetry: false)
        case .success(let package):
            if let expecting, expecting.bundleID != package.bundleID {
                fail(String(localized: "Tệp này là \(package.name) (\(package.bundleID)), không phải bản của \(expecting.name) (\(expecting.bundleID))."), canRetry: false)
                return
            }
            self.package = package
            await library.reload()
            existing = library.apps.filter { $0.bundleID == package.bundleID }
            if let expecting, existing.contains(where: { $0.id == expecting.id }) {
                choice = .update(expecting.id)
            } else if let first = existing.first {
                choice = .update(first.id)
            } else {
                choice = .new
            }
            leftData = library.runtime.leftData(for: package.bundleID)
            phase = .preview
        }
    }

    // MARK: what the preview says

    /// Versions compared with the copy to replace.
    enum Comparison { case newer, same, older }

    func comparison(with app: IPAInstalledApp) -> Comparison? {
        guard let package else { return nil }
        switch IPAPackage.compareVersions(package.version, app.version) {
        case .orderedDescending: return .newer
        case .orderedAscending: return .older
        case .orderedSame:
            switch IPAPackage.compareVersions(package.build, app.build) {
            case .orderedDescending: return .newer
            case .orderedAscending: return .older
            case .orderedSame: return .same
            }
        }
    }

    var target: IPAInstalledApp? {
        if case .update(let id) = choice { return existing.first { $0.id == id } }
        return nil
    }

    // MARK: install

    func install() {
        guard let package, let copy, phase == .preview else { return }
        let free = (try? FileManager.default.temporaryDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage) ?? nil
        let need = package.unpackedSize + package.unpackedSize / 5
        if let free, free < need {
            fail(IPAPackageError.notEnoughSpace(need).localizedDescription, canRetry: false)
            return
        }
        phase = .installing
        progress = 0
        let replacing = target?.id
        let reuse = replacing == nil ? reuseData : nil
        Task {
            let result = await library.exclusive("install") { () async -> IPARuntime.InstallResult in
                await library.runtime.install(ipa: copy, bundleID: package.bundleID, replacing: replacing) { value in
                    Task { @MainActor in self.progress = value }
                }
            }
            cleanUp()
            guard let result else {
                fail(IPALibrary.busyMessage, canRetry: false)
                return
            }
            guard let app = result.app else {
                fail(result.error ?? String(localized: "Không cài được ứng dụng."), canRetry: false)
                return
            }
            var warning = result.warning
            if let reuse, let error = library.runtime.attachData(reuse, to: app.id) {
                warning = [warning, String(localized: "Không dùng lại được dữ liệu cũ: \(error)")].compactMap { $0 }.joined(separator: "\n")
            }
            await library.reload()
            phase = .done(library.app(app.id) ?? app, warning: warning)
        }
    }

    /// The step the progress is at: unpacking until 80 %, then signing.
    var stage: String {
        progress < 0.8 ? String(localized: "Đang giải nén…") : (progress < 1 ? String(localized: "Đang ký…") : String(localized: "Đang hoàn tất…"))
    }

    /// Cancel is safe until the runtime starts installing (it then finishes or puts the old copy back).
    var canCancel: Bool {
        switch phase {
        case .copying, .checking, .preview, .failed, .done: true
        case .installing: false
        }
    }

    func cancel() {
        cancelled = true
        cleanUp()
    }

    private func fail(_ message: String, canRetry: Bool) {
        cleanUp()
        phase = .failed(message, canRetry: canRetry)
    }

    private func cleanUp() {
        if let folder { try? FileManager.default.removeItem(at: folder) }
        folder = nil
        copy = nil
    }
}

/// The install sheet: each step as it happens, the preview with what the app is and what happens to a copy already
/// installed, and "Mở" once it is in.
struct IPAInstallSheet: View {
    let flow: IPAInstallFlow
    /// Closes the sheet; with an app, opens it.
    let finish: (IPAInstalledApp?) -> Void
    @State private var picking = false

    var body: some View {
        NavigationStack {
            Group {
                switch flow.phase {
                case .copying:
                    progressView("Đang đọc tệp…")
                case .checking:
                    progressView("Đang kiểm tra gói…")
                case .preview:
                    preview
                case .installing:
                    installing
                case .done(let app, let warning):
                    done(app, warning: warning)
                case .failed(let message, let canRetry):
                    failed(message, canRetry: canRetry)
                }
            }
            .navigationTitle(flow.expecting == nil ? "Cài ứng dụng" : "Cập nhật từ tệp")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if flow.canCancel {
                        Button(isDone ? LocalizedStringKey("Xong") : "Huỷ") {
                            flow.cancel()
                            finish(nil)
                        }
                    }
                }
            }
        }
        .interactiveDismissDisabled(!flow.canCancel)
        .fileImporter(isPresented: $picking, allowedContentTypes: IPAInstallFlow.types) { result in
            if case .success(let url) = result { flow.start(url) }
        }
    }

    private var isDone: Bool {
        if case .done = flow.phase { return true }
        return false
    }

    private func progressView(_ text: LocalizedStringKey) -> some View {
        VStack(spacing: Space.l) {
            ProgressView()
            Text(text).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var preview: some View {
        if let package = flow.package {
            @Bindable var flow = flow
            List {
                Section {
                    HStack(spacing: Space.m) {
                        IPAIcon(image: package.iconData.flatMap(UIImage.init(data:)), name: package.name, size: Size.appIcon)
                        VStack(alignment: .leading, spacing: Space.xxs) {
                            Text(package.name).font(.title3.weight(.semibold))
                            Text(package.versionText).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, Space.xs)
                    LabeledContent("Bundle ID") {
                        Text(package.bundleID).textSelection(.enabled).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Dung lượng tệp", value: ByteCountFormatter.string(fromByteCount: package.fileSize, countStyle: .file))
                    LabeledContent("Sau khi giải nén", value: ByteCountFormatter.string(fromByteCount: package.unpackedSize, countStyle: .file))
                    if let minimum = package.minimumOS {
                        LabeledContent("iOS tối thiểu", value: minimum)
                    }
                    LabeledContent("Kiến trúc", value: package.architectures.joined(separator: ", "))
                }

                if !flow.existing.isEmpty {
                    Section {
                        Picker("Khi đã có ứng dụng này", selection: $flow.choice) {
                            ForEach(flow.existing) { app in
                                Text("Cập nhật và giữ dữ liệu: \(app.name) \(app.versionText)").tag(IPAInstallFlow.Choice.update(app.id))
                            }
                            Text("Cài thành ứng dụng riêng").tag(IPAInstallFlow.Choice.new)
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                        if let target = flow.target, let comparison = flow.comparison(with: target) {
                            switch comparison {
                            case .newer:
                                Label("Bản mới hơn bản đang cài (\(target.versionText)).", systemImage: "arrow.up.circle")
                                    .foregroundStyle(.secondary)
                            case .same:
                                Label("Cùng phiên bản với bản đang cài: ứng dụng sẽ được cài lại.", systemImage: "arrow.clockwise.circle")
                                    .foregroundStyle(.orange)
                            case .older:
                                Label("Bản này cũ hơn bản đang cài (\(target.versionText)). Hạ cấp có thể làm ứng dụng không đọc được dữ liệu mới.", systemImage: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                            }
                        }
                    } header: {
                        Text("Đã cài ứng dụng này")
                    } footer: {
                        Text("Bản đang chạy và dữ liệu chỉ bị thay sau khi bản mới giải nén và ký xong. Lỗi hoặc huỷ giữa chừng sẽ giữ nguyên bản cũ.")
                    }
                } else if !flow.leftData.isEmpty {
                    Section {
                        Picker("Dữ liệu", selection: $flow.reuseData) {
                            Text("Bắt đầu mới").tag(String?.none)
                            ForEach(flow.leftData) { data in
                                Text("Dùng lại dữ liệu cũ (\(data.name))").tag(Optional(data.id))
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } header: {
                        Text("Dữ liệu từ lần cài trước")
                    }
                }

                Section {
                    Label("Chỉ cài IPA mà bạn tin cậy. Ứng dụng chạy trong cùng môi trường có thể truy cập dữ liệu dùng chung. Một số tính năng như thông báo đẩy hoặc tiện ích mở rộng có thể không hoạt động.",
                          systemImage: "exclamationmark.shield")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Button {
                        flow.install()
                    } label: {
                        Text(flow.target == nil ? LocalizedStringKey("Cài đặt") : "Cập nhật")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: Size.control)
                    }
                    .buttonStyle(.glassProminent)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
        }
    }

    /// The app being installed, large in the middle; the stage and the progress bar at the bottom.
    private var installing: some View {
        VStack(spacing: Space.xl) {
            Spacer(minLength: 0)
            VStack(spacing: Space.l) {
                if let package = flow.package {
                    IPAIcon(image: package.iconData.flatMap(UIImage.init(data:)), name: package.name, size: Size.appIconHero)
                        .shadow(color: .black.opacity(0.15), radius: Space.m, y: Space.xs)
                    VStack(spacing: Space.xs) {
                        Text(package.name).font(.title2.bold()).multilineTextAlignment(.center).lineLimit(2)
                        Text(package.versionText).foregroundStyle(.secondary)
                    }
                } else {
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: Size.appIconHero * 0.6))
                        .foregroundStyle(.tint)
                        .frame(width: Size.appIconHero, height: Size.appIconHero)
                        .accessibilityHidden(true)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: Space.s) {
                HStack {
                    Text(flow.stage).font(.subheadline.weight(.medium))
                    Spacer(minLength: Space.s)
                    Text(flow.progress, format: .percent.precision(.fractionLength(0)))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: flow.progress)
                Text("Đừng thoát Extension cho tới khi xong.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func done(_ app: IPAInstalledApp, warning: String?) -> some View {
        VStack(spacing: Space.xl) {
            IPAIcon(image: flow.library.icons[app.id], name: app.name, size: Size.appIconHero)
            VStack(spacing: Space.s) {
                Text("Đã cài \(app.name)").font(.title2.bold())
                Text(app.versionText).foregroundStyle(.secondary)
                if let warning {
                    Text(warning).font(.footnote).foregroundStyle(.orange).multilineTextAlignment(.center)
                }
            }
            Button {
                finish(app)
            } label: {
                Label("Mở", systemImage: "play.fill").font(.body.weight(.semibold)).padding(.horizontal, Space.s)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func failed(_ message: String, canRetry: Bool) -> some View {
        ContentUnavailableView {
            Label("Không cài được", systemImage: "xmark.octagon")
        } description: {
            Text(message)
        } actions: {
            if canRetry {
                Button("Thử lại") { flow.retry() }.buttonStyle(.glassProminent)
            }
            Button("Chọn tệp khác") { picking = true }.buttonStyle(.glass)
            Button("Kiểm tra thiết lập") {
                finish(nil)
                IPANavigation.shared.push(.setupCheck)
            }
        }
    }
}
