import SwiftUI
import UniformTypeIdentifiers

/// Where the library goes inside Tiện ích's navigation stack.
enum IPARoute: Hashable {
    case library
    case app(String)
    case settings
    case setupCheck
}

/// Tiện ích → Ứng dụng IPA: only the apps installed in its container (a tap on a row opens the app, ⓘ its page), or,
/// with none yet, a large picture and "Cài ứng dụng". Extension's own expiry and "Gia hạn toàn bộ" are in Cài đặt IPA.
/// Lives in Tiện ích's NavigationStack (no stack of its own).
struct IPALibraryScreen: View {
    @State private var library = IPALibrary.shared
    @State private var renewal = IPARenewal.shared
    @State private var install: IPAInstallFlow?
    @State private var picking = false
    @State private var resignRun: IPAResignRun?
    @State private var message: String?
    @State private var launchError: String?
    @State private var scrollTarget: String?
    @State private var restored = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var library = library
        Group {
            if !library.runtime.isAvailable {
                ContentUnavailableView {
                    Label("Chưa có bộ chạy IPA", systemImage: "square.stack.3d.up.slash")
                } description: {
                    Text(IPARuntime.missing)
                }
            } else {
                content
            }
        }
        .navigationTitle("Ứng dụng IPA")
        .searchable(text: $library.query, prompt: Text("Tên hoặc Bundle ID"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    picking = true
                } label: {
                    Label("Cài", systemImage: "plus")
                        .labelStyle(.titleAndIcon)
                }
                .disabled(!library.runtime.isAvailable || library.busy != nil)
                .accessibilityLabel("Cài ứng dụng từ tệp IPA")
            }
            ToolbarItem(placement: .topBarTrailing) { moreMenu }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: IPAInstallFlow.types) { result in
            switch result {
            case .success(let url): startInstall(url, expecting: nil)
            case .failure(let error): message = error.localizedDescription
            }
        }
        .sheet(item: $install) { flow in
            IPAInstallSheet(flow: flow) { opened in
                install = nil
                if let opened { Task { await open(opened) } }
            }
        }
        .sheet(item: $resignRun) { run in
            IPAResignSheet(run: run, library: library)
        }
        .errorAlert($message)
        .alert("Lần mở trước không thành công", isPresented: Binding(get: { launchError != nil }, set: { if !$0 { launchError = nil } })) {
            Button("Kiểm tra thiết lập") { launchError = nil; IPANavigation.shared.push(.setupCheck) }
            Button("OK", role: .cancel) {}
        } message: {
            Text(launchError ?? "")
        }
        .task {
            if !restored {
                restored = true
                if let state = IPAReturnState.take() {
                    library.query = state.query
                    scrollTarget = state.scrollTo
                }
                launchError = IPAReturnState.takeLaunchError()
            }
            await library.reload()
            // not shown here, but keeps the expiry reminder on the right date
            await renewal.refresh()
        }
        .onChange(of: phase) { _, now in
            if now == .active { Task { await library.reload(); await renewal.refresh() } }
        }
    }

    @ViewBuilder private var content: some View {
        let visible = library.visibleApps
        if library.loadedOnce && library.apps.isEmpty {
            empty
        } else if visible.isEmpty && library.isFiltering {
            ContentUnavailableView {
                Label("Không có kết quả", systemImage: "magnifyingglass")
            } description: {
                Text("Không có ứng dụng nào khớp tìm kiếm hoặc bộ lọc.")
            } actions: {
                Button("Xoá bộ lọc") {
                    library.query = ""
                    library.onlyNeedsAction = false
                }
            }
        } else {
            ScrollViewReader { proxy in
                List {
                    Section {
                        ForEach(visible) { app in
                            IPAAppRow(app: app, library: library) {
                                Task { await open(app) }
                            }
                            .id(app.id)
                        }
                    } header: {
                        if library.loadedOnce { Text("Đã cài (\(library.apps.count))") }
                    }
                }
                .refreshable {
                    // only reads the list and the signatures again: never renews or signs
                    await library.reload()
                }
                .onChange(of: library.loadedOnce) {
                    if let target = scrollTarget {
                        scrollTarget = nil
                        proxy.scrollTo(target, anchor: .center)
                    }
                }
            }
        }
    }

    /// No app yet: a large picture, what this is for, and the button that installs one.
    private var empty: some View {
        VStack(spacing: Space.xl) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: Size.appIconHero))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(spacing: Space.s) {
                Text("Chưa có ứng dụng IPA").font(.title2.bold())
                Text("Cài ứng dụng bạn tự build hoặc được phép dùng, từ tệp .ipa trong Tệp hoặc iCloud Drive.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Button {
                picking = true
            } label: {
                Label("Thêm ứng dụng", systemImage: "plus")
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, Space.l)
                    .frame(minHeight: Size.control)
            }
            .buttonStyle(.glassProminent)
            .disabled(library.busy != nil)
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var moreMenu: some View {
        @Bindable var library = library
        return Menu {
            Picker("Sắp xếp", selection: $library.sort) {
                Text("Mở gần đây").tag(IPASort.recent)
                Text("Tên").tag(IPASort.name)
                Text("Dung lượng").tag(IPASort.size)
            }
            Toggle(isOn: $library.onlyNeedsAction) {
                Label("Chỉ app cần xử lý", systemImage: "exclamationmark.triangle")
            }
            Divider()
            Button {
                let run = IPAResignRun()
                resignRun = run
                Task { await run.run(library) }
            } label: {
                Label("Kiểm tra và ký lại app cần thiết", systemImage: "signature")
            }
            .disabled(!library.runtime.isAvailable || library.apps.isEmpty)
            Button {
                IPANavigation.shared.push(.settings)
            } label: {
                Label("Cài đặt IPA", systemImage: "gearshape")
            }
        } label: {
            Label("Thêm", systemImage: "ellipsis")
        }
    }

    private func startInstall(_ url: URL, expecting: IPAInstalledApp?) {
        let flow = IPAInstallFlow(library: library, expecting: expecting)
        install = flow
        flow.start(url)
    }

    private func open(_ app: IPAInstalledApp) async {
        if let error = await library.open(app) { message = error }
    }
}

/// An app's icon: the runtime's drawing of it, else a tile with its initial.
struct IPAIcon: View {
    let image: UIImage?
    let name: String
    var size: CGFloat = Size.rowAvatar

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    Rectangle().fill(Color.teal.gradient)
                    Text(String(name.prefix(1)).uppercased())
                        .font(.system(size: size * 0.45, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: Radius.tile(size), style: .continuous))
        .accessibilityHidden(true)
    }
}

/// A row of the list: a tap opens the app (or its page, when it cannot run), ⓘ opens its page.
struct IPAAppRow: View {
    let app: IPAInstalledApp
    let library: IPALibrary
    let open: () -> Void

    var body: some View {
        let name = library.name(of: app)
        HStack(spacing: Space.m) {
            Button {
                if app.executableProblem != nil { IPANavigation.shared.push(.app(app.id)) } else { open() }
            } label: {
                HStack(spacing: Space.m) {
                    IPAIcon(image: library.icons[app.id], name: name)
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        HStack(spacing: Space.xs) {
                            if library.prefs[app.id]?.pinnedAt != nil {
                                Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.secondary)
                                    .accessibilityLabel("Đã ghim")
                            }
                            if library.prefs[app.id]?.locked == true {
                                Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.secondary)
                                    .accessibilityLabel("Đã khoá")
                            }
                            Text(name).font(.body.weight(.semibold)).lineLimit(1)
                        }
                        Text(detail).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        if let status = library.status(of: app) {
                            Label(status, systemImage: "exclamationmark.circle.fill")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.orange)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(library.busy != nil)
            .accessibilityLabel("Mở \(name)")

            Button {
                IPANavigation.shared.push(.app(app.id))
            } label: {
                Image(systemName: "info.circle")
                    .font(.title3)
                    .frame(width: Size.control, height: Size.control)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Chi tiết \(name)")
        }
        .padding(.vertical, Space.xxs)
    }

    private var detail: String {
        var parts = [app.versionText]
        if let size = library.sizes[app.id] {
            parts.append(ByteCountFormatter.string(fromByteCount: size.app + size.data, countStyle: .file))
        }
        return parts.joined(separator: " · ")
    }
}

/// Tiện ích's navigation path for the library (the library and its pages are pushed by value, so a full-screen open
/// can come back to them).
@Observable
final class IPANavigation {
    static let shared = IPANavigation()
    var path: [IPARoute] = []

    func push(_ route: IPARoute) {
        if path.first != .library { path = [.library] }
        if path.last != route { path.append(route) }
    }
}

extension View {
    /// The library's pages, for Tiện ích's stack.
    func ipaDestinations() -> some View {
        navigationDestination(for: IPARoute.self) { route in
            switch route {
            case .library: IPALibraryScreen()
            case .app(let id): IPAAppDetailScreen(appID: id)
            case .settings: IPASettingsScreen()
            case .setupCheck: IPASetupCheckScreen()
            }
        }
    }
}
