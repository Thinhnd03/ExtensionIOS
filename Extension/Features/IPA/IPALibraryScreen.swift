import SwiftUI
import UniformTypeIdentifiers

/// Where the library goes inside Tiện ích's navigation stack.
enum IPARoute: Hashable {
    case library
    case app(String)
    case settings
    case setupCheck
}

/// Tiện ích → Ứng dụng IPA: ExtensionIOS's own signing at the top (with "Gia hạn toàn bộ"), then the apps installed
/// in its container, each opening with one tap. Lives in Tiện ích's NavigationStack (no stack of its own).
struct IPALibraryScreen: View {
    @State private var library = IPALibrary.shared
    @State private var renewal = IPARenewal.shared
    @State private var install: IPAInstallFlow?
    @State private var picking = false
    @State private var renewing = false
    @State private var signingDetails = false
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
                if let opened { Task { await open(opened, mode: nil) } }
            }
        }
        .sheet(isPresented: $renewing) {
            IPARenewSheet(library: library, renewal: renewal)
        }
        .sheet(isPresented: $signingDetails) {
            IPAHostSigningSheet(signing: renewal.signing)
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
            await renewal.refresh()
        }
        .onChange(of: phase) { _, now in
            if now == .active { Task { await library.reload(); await renewal.refresh() } }
        }
    }

    @ViewBuilder private var content: some View {
        let visible = library.visibleApps
        ScrollViewReader { proxy in
            List {
                Section {
                    IPAHostStatusRow(renewal: renewal) { signingDetails = true } renew: { renewing = true }
                }
                if library.loadedOnce && library.apps.isEmpty {
                    Section {
                        ContentUnavailableView {
                            Label("Chưa có ứng dụng IPA", systemImage: "square.stack.3d.up")
                        } description: {
                            Text("Cài ứng dụng bạn tự build hoặc được phép dùng, từ tệp .ipa trong Tệp hoặc iCloud Drive.")
                        } actions: {
                            Button("Cài tệp IPA") { picking = true }
                                .buttonStyle(.glassProminent)
                        }
                    }
                } else if visible.isEmpty && library.isFiltering {
                    Section {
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
                    }
                } else if !visible.isEmpty {
                    Section {
                        if library.layout == .grid {
                            IPAGrid(apps: visible, library: library) { app in
                                Task { await open(app, mode: nil) }
                            }
                            .cardInsets()
                        } else {
                            ForEach(visible) { app in
                                IPAAppRow(app: app, library: library) {
                                    Task { await open(app, mode: nil) }
                                } openAs: { mode in
                                    Task { await open(app, mode: mode) }
                                }
                                .id(app.id)
                            }
                        }
                    } header: {
                        Text("Đã cài (\(library.apps.count))")
                    }
                }
            }
            .refreshable {
                // only reads the list and the signatures again: never renews or signs
                await library.reload()
                await renewal.refresh()
            }
            .onChange(of: library.loadedOnce) {
                if let target = scrollTarget {
                    scrollTarget = nil
                    proxy.scrollTo(target, anchor: .center)
                }
            }
        }
    }

    private var moreMenu: some View {
        @Bindable var library = library
        return Menu {
            Picker("Hiển thị", selection: $library.layout) {
                Label("Danh sách", systemImage: "list.bullet").tag(IPALayout.list)
                Label("Lưới", systemImage: "square.grid.2x2").tag(IPALayout.grid)
            }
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

    private func open(_ app: IPAInstalledApp, mode: IPAOpenMode?) async {
        if let error = await library.open(app, mode: mode) { message = error }
    }
}

/// ExtensionIOS's own signing in one line: when it stops opening (exact and relative), and "Gia hạn toàn bộ".
struct IPAHostStatusRow: View {
    let renewal: IPARenewal
    let details: () -> Void
    let renew: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.m) {
                summary
                Spacer(minLength: Space.s)
                renewButton
            }
            VStack(alignment: .leading, spacing: Space.s) {
                summary
                renewButton
            }
        }
        .padding(.vertical, Space.xs)
    }

    private var summary: some View {
        Button(action: details) {
            HStack(spacing: Space.m) {
                Image(systemName: renewal.isExpiringSoon ? "exclamationmark.shield.fill" : "checkmark.shield.fill")
                    .font(.title2)
                    .foregroundStyle(renewal.signing.expires == nil ? Color.secondary : (renewal.isExpiringSoon ? .orange : .green))
                    .accessibilityHidden(true)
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
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Xem chi tiết chữ ký")
    }

    private var renewButton: some View {
        Button("Gia hạn toàn bộ", action: renew)
            .buttonStyle(.glass)
            .controlSize(.regular)
            .frame(minHeight: Size.control)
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

/// A row of the list: the body opens the details, "Mở" opens the app, a long press offers both ways to open it.
struct IPAAppRow: View {
    let app: IPAInstalledApp
    let library: IPALibrary
    let open: () -> Void
    let openAs: (IPAOpenMode) -> Void

    var body: some View {
        HStack(spacing: Space.m) {
            NavigationLink(value: IPARoute.app(app.id)) {
                HStack(spacing: Space.m) {
                    IPAIcon(image: library.icons[app.id], name: library.name(of: app))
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
                            Text(library.name(of: app)).font(.body.weight(.semibold)).lineLimit(1)
                        }
                        Text(detail).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        if let status = library.status(of: app) {
                            Label(status, systemImage: "exclamationmark.circle.fill")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.orange)
                        }
                    }
                }
            }
            Button("Mở", action: open)
                .buttonStyle(.glassProminent)
                .controlSize(.small)
                .frame(minWidth: Size.control, minHeight: Size.control)
                .disabled(library.busy != nil || app.executableProblem != nil)
                .accessibilityLabel("Mở \(library.name(of: app))")
        }
        .contextMenu {
            Button { openAs(.fullScreen) } label: { Label("Mở toàn màn hình", systemImage: "arrow.up.left.and.arrow.down.right") }
            if library.runtime.supportsWindows {
                Button { openAs(.window) } label: { Label("Mở trong cửa sổ", systemImage: "macwindow") }
            }
            Button { library.togglePin(app) } label: {
                Label(library.prefs[app.id]?.pinnedAt == nil ? LocalizedStringKey("Ghim") : "Bỏ ghim", systemImage: "pin")
            }
        }
    }

    private var detail: String {
        var parts = [app.versionText]
        if let size = library.sizes[app.id] {
            parts.append(ByteCountFormatter.string(fromByteCount: size.app + size.data, countStyle: .file))
        }
        return parts.joined(separator: " · ")
    }
}

/// The grid: icons that fit the width; a tap opens the app, a long press manages it.
struct IPAGrid: View {
    let apps: [IPAInstalledApp]
    let library: IPALibrary
    let open: (IPAInstalledApp) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let width = typeSize.isAccessibilitySize ? Size.gridCellLarge : Size.gridCell
        LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: Space.l, alignment: .top)], spacing: Space.l) {
            ForEach(apps) { app in
                Button {
                    open(app)
                } label: {
                    VStack(spacing: Space.xs) {
                        IPAIcon(image: library.icons[app.id], name: library.name(of: app), size: Size.appIcon)
                            .overlay(alignment: .topTrailing) {
                                if library.status(of: app) != nil {
                                    Image(systemName: "exclamationmark.circle.fill")
                                        .foregroundStyle(.white, .orange)
                                        .offset(x: Space.xs, y: -Space.xs)
                                }
                            }
                        Text(library.name(of: app))
                            .font(.caption)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.primary)
                    }
                    .frame(maxWidth: .infinity, minHeight: Size.control)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(library.busy != nil)
                .id(app.id)
                .accessibilityLabel("Mở \(library.name(of: app))")
                .contextMenu {
                    Button { IPANavigation.shared.push(.app(app.id)) } label: { Label("Chi tiết", systemImage: "info.circle") }
                    Button { open(app) } label: { Label("Mở", systemImage: "play.fill") }
                    Button { library.togglePin(app) } label: {
                        Label(library.prefs[app.id]?.pinnedAt == nil ? LocalizedStringKey("Ghim") : "Bỏ ghim", systemImage: "pin")
                    }
                }
            }
        }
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
