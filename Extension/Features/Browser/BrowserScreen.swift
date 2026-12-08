import SwiftUI
import UIKit
@preconcurrency import WebKit

/// Trình duyệt as an app of its own: the page of the tab on screen, on the whole screen, and a glass bar at the
/// bottom (back, forward, the address with its star, the tabs, the menu) that goes away while scrolling down and
/// comes back scrolling up. Locked in Cài đặt → Khoá chức năng: Face ID first.
struct BrowserScreen: View {
    var body: some View {
        FeatureLockGate(feature: .browser) { BrowserMain() }
            // videos of pages have their sound with the phone on silent, like Safari (the app's sounds stay ambient
            // elsewhere)
            .onAppear { AppAudio.media() }
            .onDisappear { AppAudio.ambient() }
    }
}

/// What a sheet of Trình duyệt shows.
private enum BrowserSheet: String, Identifiable {
    case tabs, favorites, history, videos, pick, reader, hidden
    var id: String { rawValue }
}

private struct BrowserMain: View {
    @Environment(BrowserStore.self) private var store
    @Environment(AppRouter.self) private var router
    @State private var sheet: BrowserSheet? = nil
    @State private var editing = false
    @State private var text = ""
    @State private var barHeight: CGFloat = 0
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var store = store
        let tab = store.current
        let barShown = editing || tab?.picking == true || tab?.compact != true
        ZStack(alignment: .bottom) {
            if let tab {
                WebContainer(webView: tab.webView, bottom: barShown ? barHeight : 0)
                    .ignoresSafeArea(.container, edges: .bottom)
                if tab.url == nil, tab.pending == nil {
                    BrowserStartView { store.open($0) } showVideos: { sheet = .videos }
                }
            }
            if editing {
                suggestions
            }
            Group {
                if let tab, tab.picking {
                    pickBar(tab)
                } else {
                    bar(tab)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
            .offset(y: barShown ? 0 : barHeight + Space.xxl)
            .opacity(barShown ? 1 : 0)
            .allowsHitTesting(barShown)
        }
        .animation(.smooth(duration: 0.25), value: barShown)
        .onAppear { store.ensureTab() }
        .onChange(of: store.currentID, initial: true) { store.current?.wake() }
        .sheet(item: $sheet) { which in
            switch which {
            case .tabs: BrowserTabsScreen()
            case .favorites: BrowserPagesScreen(kind: .favorites)
            case .history: BrowserPagesScreen(kind: .history)
            case .videos: DownloadedVideosScreen()
            case .pick: PickVideoScreen()
            case .reader: if let tab { ReaderScreen(tab: tab) }
            case .hidden: HiddenPartsScreen()
            }
        }
        .sheet(item: $store.choosing) { StreamQualityScreen(choice: $0) }
        .errorAlert($store.message)
    }

    // ---- the bar ----

    private func bar(_ tab: BrowserTab?) -> some View {
        VStack(alignment: .trailing, spacing: Space.s) {
            if !editing, let tab, !tab.videos.isEmpty || !store.downloads.isEmpty || store.preparing {
                downloadButton(tab)
            }
            GlassEffectContainer(spacing: Space.s) {
                HStack(spacing: Space.s) {
                    if editing {
                        addressField
                        Button("Huỷ") { stopEditing() }
                            .font(.body.weight(.semibold))
                            .padding(.horizontal, Space.m)
                            .frame(height: Size.control)
                            .buttonStyle(.plain)
                            .glassEffect(.regular.interactive(), in: .capsule)
                    } else {
                        circle("chevron.backward", label: "Quay lại", enabled: tab?.canGoBack == true) {
                            tab?.webView.goBack()
                        }
                        circle("chevron.forward", label: "Tới", enabled: tab?.canGoForward == true) {
                            tab?.webView.goForward()
                        }
                        address(tab)
                        tabsButton(tab)
                        menu(tab)
                    }
                }
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.s)
    }

    private func circle(_ symbol: String, label: LocalizedStringKey, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(enabled ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                .frame(width: Size.control, height: Size.control)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .disabled(!enabled)
        .accessibilityLabel(Text(label))
    }

    /// The site (or "Tìm kiếm hoặc nhập địa chỉ"), its star; the page's loading under it. A tap edits the address.
    /// A private tab's bar is tinted.
    private func address(_ tab: BrowserTab?) -> some View {
        let url = tab?.url ?? tab?.pending?.url
        let isPrivate = tab?.isPrivate == true
        return HStack(spacing: Space.xs) {
            Image(systemName: isPrivate ? "hand.raised.fill" : url?.scheme == "https" ? "lock.fill" : "magnifyingglass")
                .font(.caption)
                .foregroundStyle(.secondary)
            Group {
                if let url {
                    Text(verbatim: SitePage(url: url, title: "").host)
                } else if isPrivate {
                    Text("Tab riêng tư").foregroundStyle(.secondary)
                } else {
                    Text("Tìm kiếm hoặc nhập địa chỉ").foregroundStyle(.secondary)
                }
            }
            .font(.subheadline)
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            if let tab, tab.url != nil {
                let saved = store.isFavorite(tab.url)
                Button { store.toggleFavorite(tab) } label: {
                    Image(systemName: saved ? "star.fill" : "star")
                        .foregroundStyle(saved ? AnyShapeStyle(.yellow) : AnyShapeStyle(.secondary))
                        .frame(height: Size.control)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(saved ? Text("Bỏ yêu thích") : Text("Thêm vào yêu thích"))
            }
        }
        .padding(.horizontal, Space.m)
        .frame(height: Size.control)
        .overlay(alignment: .bottom) {
            if let tab, tab.isLoading {
                ProgressView(value: tab.progress)
                    .progressViewStyle(.linear)
                    .padding(.horizontal, Space.l)
                    .padding(.bottom, Space.xxs)
            }
        }
        .contentShape(.capsule)
        .glassEffect(isPrivate ? .regular.tint(.indigo.opacity(0.35)).interactive() : .regular.interactive(), in: .capsule)
        .onTapGesture { startEditing(tab) }
    }

    private var addressField: some View {
        HStack(spacing: Space.xs) {
            TextField("Tìm kiếm hoặc nhập địa chỉ", text: $text)
                .keyboardType(.webSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .focused($focused)
                .onSubmit { go() }
                .onAppear { focused = true }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Xoá"))
            }
        }
        .padding(.horizontal, Space.l)
        .frame(height: Size.control)
        .glassEffect(.regular, in: .capsule)
    }

    /// The number of open tabs; opens their grid.
    private func tabsButton(_ tab: BrowserTab?) -> some View {
        let count = store.tabs.count
        return Button {
            guard let tab, tab.url != nil else {
                sheet = .tabs
                return
            }
            Task {
                tab.snapshot = try? await tab.webView.takeSnapshot(configuration: nil)
                sheet = .tabs
            }
        } label: {
            Image(systemName: count <= 50 ? "\(count).square" : "square.on.square")
                .font(.title3)
                .frame(width: Size.control, height: Size.control)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(Text("\(count) tab đang mở"))
    }

    private func menu(_ tab: BrowserTab?) -> some View {
        let page = tab?.url != nil ? tab : nil
        return Menu {
            Section {
                Button("Tab mới", systemImage: "plus.square.on.square") {
                    store.newTab()
                    startEditing(store.current)
                }
                Button("Tab riêng tư mới", systemImage: "hand.raised") {
                    store.newTab(isPrivate: true)
                    startEditing(store.current)
                }
                if let page {
                    Button("Tải lại", systemImage: "arrow.clockwise") { page.webView.reload() }
                }
            }
            if let page {
                Section {
                    Button("Tìm trong trang", systemImage: "doc.text.magnifyingglass") { page.findInPage() }
                    Button("Chế độ đọc", systemImage: "doc.plaintext") { sheet = .reader }
                    Button("Hình trong hình", systemImage: "pip.enter") {
                        Task {
                            if !(await page.pictureInPicture()) {
                                store.message = String(localized: "Trang này không có video mở được hình trong hình.", bundle: .app)
                            }
                        }
                    }
                    Button("Ẩn phần tử trên trang", systemImage: "eye.slash") { page.startPicking() }
                }
            }
            Section {
                Button("Trang yêu thích", systemImage: "star") { sheet = .favorites }
                Button("Lịch sử", systemImage: "clock") { sheet = .history }
                Button("Video đã tải", systemImage: "play.square.stack") { sheet = .videos }
                Button("Phần tử đã ẩn", systemImage: "eye.slash.circle") { sheet = .hidden }
            }
            Section {
                Toggle("Chặn quảng cáo", systemImage: "shield.lefthalf.filled",
                       isOn: Binding(get: { store.adBlock }, set: { store.setAdBlock($0) }))
                Toggle("Không lưu lịch sử", systemImage: "eye.slash",
                       isOn: Binding(get: { store.noHistory }, set: { store.setNoHistory($0) }))
                Picker("Tốc độ phát", systemImage: "gauge.with.dots.needle.67percent",
                       selection: Binding(get: { store.speed }, set: { store.setSpeed($0) })) {
                    ForEach(BrowserPrefs.speeds, id: \.self) { speed in
                        Text(verbatim: speed.formatted(.number) + "\u{00D7}").tag(speed)
                    }
                }
                .pickerStyle(.menu)
                Picker("Mức tua", systemImage: "goforward",
                       selection: Binding(get: { store.seek }, set: { store.setSeek($0) })) {
                    ForEach(BrowserPrefs.steps, id: \.self) { step in
                        Text("\(step) giây").tag(step)
                    }
                }
                .pickerStyle(.menu)
            } header: {
                if store.adBlock, let page, page.adsHidden > 0 {
                    Text("Đã ẩn \(page.adsHidden) quảng cáo trên trang này")
                }
            }
            Section {
                Button("Về trang chủ", systemImage: "house") { router.goHome() }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.semibold))
                .frame(width: Size.control, height: Size.control)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(Text("Thêm"))
    }

    /// "Tải video" when the page has one (one: at once; more: to pick), and the downloads' progress.
    private func downloadButton(_ tab: BrowserTab) -> some View {
        HStack(spacing: Space.s) {
            if !store.downloads.isEmpty {
                Button { sheet = .videos } label: {
                    HStack(spacing: Space.xs) {
                        ProgressView().controlSize(.small)
                        Text("Đang tải \(store.downloads.count)")
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.glass)
            }
            if store.preparing {
                HStack(spacing: Space.xs) {
                    ProgressView().controlSize(.small)
                    Text("Đang đọc video…")
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, Space.l)
                .frame(height: Size.control)
                .glassEffect(.regular, in: .capsule)
            } else if !tab.videos.isEmpty {
                Button("Tải video", systemImage: "arrow.down.circle.fill") {
                    if tab.videos.count == 1, let video = tab.videos.first {
                        store.download(video, from: tab)
                    } else {
                        sheet = .pick
                    }
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.glassProminent)
            }
        }
        .controlSize(.large)
    }

    /// Picking a part of the page to hide: what is picked, a bigger part, hide it, or stop.
    private func pickBar(_ tab: BrowserTab) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            if let picked = tab.picked {
                Text(verbatim: picked.name)
                    .font(.subheadline.monospaced())
                    .lineLimit(1)
            } else {
                Text("Chạm vào phần muốn ẩn trên trang.")
                    .font(.subheadline)
            }
            HStack(spacing: Space.s) {
                Button("Huỷ") { tab.stopPicking() }
                    .buttonStyle(.glass)
                Spacer(minLength: 0)
                Button("Chọn rộng hơn", systemImage: "arrow.up.left.and.arrow.down.right") { tab.pickParent() }
                    .buttonStyle(.glass)
                    .disabled(tab.picked == nil)
                Button("Ẩn", systemImage: "eye.slash") {
                    if let picked = tab.picked { store.hide(picked) }
                    tab.stopPicking()
                }
                .buttonStyle(.glassProminent)
                .disabled(tab.picked == nil)
            }
            .controlSize(.large)
        }
        .padding(Space.l)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.card))
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.s)
    }

    // ---- typing an address ----

    private var suggestions: some View {
        let pages = store.suggestions(text)
        return List {
            if pages.isEmpty {
                Text("Nhập địa chỉ trang hoặc từ khoá để tìm trên Google.")
                    .foregroundStyle(.secondary)
            }
            ForEach(pages) { page in
                Button {
                    stopEditing()
                    store.open(page.url)
                } label: {
                    PageRow(page: page, starred: store.isFavorite(page.url))
                }
                .tint(.primary)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.background)
    }

    private func startEditing(_ tab: BrowserTab?) {
        text = tab?.url?.absoluteString ?? ""
        editing = true
        focused = true
    }

    private func stopEditing() {
        editing = false
        focused = false
    }

    private func go() {
        guard let url = BrowserPrefs.address(text) else { return }
        stopEditing()
        store.open(url)
    }
}

/// The web view of the tab on screen: the same view is moved in and out, so a tab keeps its page and where it was
/// scrolled. The page runs under the bar; its end stays reachable above it (`bottom`).
private struct WebContainer: UIViewRepresentable {
    let webView: WKWebView
    let bottom: CGFloat

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        attach(to: view)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        if webView.superview !== view {
            view.subviews.forEach { $0.removeFromSuperview() }
            attach(to: view)
        }
        let scroll = webView.scrollView
        if scroll.contentInset.bottom != bottom {
            scroll.contentInset.bottom = bottom
            scroll.verticalScrollIndicatorInsets.bottom = bottom
        }
    }

    private func attach(to view: UIView) {
        webView.removeFromSuperview()
        webView.frame = view.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(webView)
    }
}

/// A new tab: the favorites to open, and the downloaded videos.
private struct BrowserStartView: View {
    let open: (URL) -> Void
    let showVideos: () -> Void
    @Environment(BrowserStore.self) private var store

    var body: some View {
        List {
            if store.current?.isPrivate == true {
                Section {
                    Label("Tab riêng tư: trang không vào lịch sử, đăng nhập và cookie mất khi đóng tab.", systemImage: "hand.raised.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                if store.favorites.isEmpty {
                    Text("Nhấn ngôi sao trên thanh địa chỉ để lưu trang vào đây.")
                        .foregroundStyle(.secondary)
                }
                ForEach(store.favorites) { page in
                    Button { open(page.url) } label: { PageRow(page: page, starred: false) }
                        .tint(.primary)
                }
            } header: {
                Text("Trang yêu thích")
            }
            Section {
                Button(action: showVideos) {
                    HStack {
                        Label("Video đã tải", systemImage: "play.square.stack")
                        Spacer()
                        Text(verbatim: "\(store.saved.count)").foregroundStyle(.secondary)
                    }
                }
                .tint(.primary)
            }
        }
    }
}

/// A page in a list: its letter, its title, its site.
struct PageRow: View {
    let page: SitePage
    var starred = false

    var body: some View {
        HStack(spacing: Space.m) {
            Avatar(name: page.host, url: nil, size: Size.groupAvatar)
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(verbatim: page.name).lineLimit(1)
                Text(verbatim: page.host).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if starred {
                Image(systemName: "star.fill").font(.caption).foregroundStyle(.yellow)
            }
        }
    }
}

/// The page has several videos: which one to download.
private struct PickVideoScreen: View {
    @Environment(BrowserStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let tab = store.current {
                    ForEach(Array(tab.videos.enumerated()), id: \.element.id) { index, video in
                        Button {
                            store.download(video, from: tab)
                            dismiss()
                        } label: {
                            HStack(spacing: Space.m) {
                                Image(systemName: video.stream ? "dot.radiowaves.left.and.right" : "film")
                                    .font(.title3)
                                    .foregroundStyle(.tint)
                                    .frame(width: Size.swatch)
                                VStack(alignment: .leading, spacing: Space.xxs) {
                                    Text("Video \(index + 1)").font(.body.weight(.semibold))
                                    if video.stream {
                                        Text("Luồng HLS: chọn chất lượng khi tải")
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                    } else {
                                        Text(verbatim: details(video)).font(.footnote).foregroundStyle(.secondary)
                                    }
                                    Text(verbatim: video.url.lastPathComponent)
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .tint(.primary)
                    }
                }
            }
            .navigationTitle("Chọn video để tải")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func details(_ video: PageVideo) -> String {
        var parts: [String] = []
        if video.width > 0, video.height > 0 { parts.append("\(video.width)\u{00D7}\(video.height)") }
        if video.duration > 0 {
            parts.append(Duration.seconds(video.duration).formatted(.time(pattern: .minuteSecond)))
        }
        return parts.joined(separator: " · ")
    }
}
