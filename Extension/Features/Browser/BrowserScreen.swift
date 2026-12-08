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

private struct BrowserMain: View {
    @Environment(BrowserStore.self) private var store
    @Environment(AppRouter.self) private var router
    @State private var showsVideos = false
    @State private var showsTabs = false
    @State private var editing = false
    @State private var text = ""
    @State private var barHeight: CGFloat = 0
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var store = store
        let tab = store.current
        let barShown = editing || tab?.compact != true
        ZStack(alignment: .bottom) {
            if let tab {
                // the page ends above the bar (its own bottom menu, fixed to the bottom, stays in sight, like in
                // Safari); with the bar away, it reaches the bottom of the screen
                WebContainer(webView: tab.webView)
                    .padding(.bottom, barShown ? barHeight : 0)
                    .ignoresSafeArea(.container, edges: barShown ? [] : .bottom)
                if tab.url == nil, tab.pending == nil {
                    BrowserStartView { store.open($0) }
                }
            }
            if editing {
                suggestions
            }
            bar(tab)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
                .offset(y: barShown ? 0 : barHeight + Space.xxl)
                .opacity(barShown ? 1 : 0)
                .allowsHitTesting(barShown)
        }
        .animation(.smooth(duration: 0.25), value: barShown)
        .onAppear { store.ensureTab() }
        .onChange(of: store.currentID, initial: true) { store.current?.wake() }
        .sheet(isPresented: $showsVideos) { DownloadedVideosScreen() }
        .fullScreenCover(item: $store.playing) { VideoPlayerScreen(source: $0) }
        .sheet(item: $store.choosing) { StreamQualityScreen(choice: $0) }
        .fullScreenCover(isPresented: $showsTabs) {
            BrowserTabsScreen(showsPrivate: store.current?.isPrivate == true)
        }
        .errorAlert($store.message)
    }

    // ---- the bar ----

    private func bar(_ tab: BrowserTab?) -> some View {
        VStack(alignment: .trailing, spacing: Space.s) {
            if !editing, !store.downloads.isEmpty || store.preparing {
                downloads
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
                        history(tab)
                        address(tab)
                        tabsButton(tab)
                    }
                }
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.s)
    }

    /// Back and forward in one capsule, like Safari: forward only when there is a page to go forward to; back
    /// always there, dimmed when there is none.
    private func history(_ tab: BrowserTab?) -> some View {
        let back = tab?.canGoBack == true
        let forward = tab?.canGoForward == true
        return HStack(spacing: 0) {
            Button { tab?.webView.goBack() } label: {
                Image(systemName: "chevron.backward")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(back ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                    .frame(width: Size.control, height: Size.control)
                    .contentShape(.rect)
            }
            .disabled(!back)
            .accessibilityLabel(Text("Quay lại"))
            if forward {
                Button { tab?.webView.goForward() } label: {
                    Image(systemName: "chevron.forward")
                        .font(.body.weight(.semibold))
                        .frame(width: Size.control, height: Size.control)
                        .contentShape(.rect)
                }
                .accessibilityLabel(Text("Tới"))
                .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
        .animation(.smooth(duration: 0.2), value: forward)
    }

    /// The menu, the site (or "Tìm kiếm hoặc nhập địa chỉ"), reload (stop while loading); the page's loading under
    /// it. A tap on the site edits the address. A private tab's bar is tinted.
    private func address(_ tab: BrowserTab?) -> some View {
        let url = tab?.url ?? tab?.pending?.url
        let isPrivate = tab?.isPrivate == true
        return HStack(spacing: 0) {
            menu(tab)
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
            .frame(maxWidth: .infinity, minHeight: Size.control)
            .contentShape(.rect)
            .onTapGesture { startEditing(tab) }
            if let tab, tab.url != nil {
                Button {
                    if tab.isLoading { tab.webView.stopLoading() } else { tab.webView.reload() }
                } label: {
                    Image(systemName: tab.isLoading ? "xmark" : "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: Size.control, height: Size.control)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.isLoading ? Text("Dừng tải") : Text("Tải lại"))
            } else {
                Color.clear.frame(width: Size.control, height: Size.control)
            }
        }
        .frame(height: Size.control)
        .overlay(alignment: .bottom) {
            if let tab, tab.isLoading {
                ProgressView(value: tab.progress)
                    .progressViewStyle(.linear)
                    .padding(.horizontal, Space.l)
                    .padding(.bottom, Space.xxs)
            }
        }
        .glassEffect(isPrivate ? .regular.tint(.indigo.opacity(0.35)).interactive() : .regular.interactive(), in: .capsule)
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
                showsTabs = true
                return
            }
            Task {
                tab.snapshot = try? await tab.webView.takeSnapshot(configuration: nil)
                showsTabs = true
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
            if let page {
                Section {
                    if store.isFavorite(page.url) {
                        Button("Bỏ yêu thích", systemImage: "star.slash") { store.toggleFavorite(page) }
                    } else {
                        Button("Thêm vào yêu thích", systemImage: "star") { store.toggleFavorite(page) }
                    }
                    Button("Video đã tải", systemImage: "play.square.stack") { showsVideos = true }
                }
            } else {
                Button("Video đã tải", systemImage: "play.square.stack") { showsVideos = true }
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
            Image(systemName: "line.3.horizontal")
                .font(.body.weight(.semibold))
                .frame(width: Size.control, height: Size.control)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Thêm"))
    }

    /// The downloads going on (to "Video đã tải"), and a stream being read.
    private var downloads: some View {
        HStack(spacing: Space.s) {
            if store.preparing {
                HStack(spacing: Space.xs) {
                    ProgressView().controlSize(.small)
                    Text("Đang đọc video…")
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, Space.l)
                .frame(height: Size.control)
                .glassEffect(.regular, in: .capsule)
            }
            if !store.downloads.isEmpty {
                Button { showsVideos = true } label: {
                    HStack(spacing: Space.xs) {
                        ProgressView().controlSize(.small)
                        Text("Đang tải \(store.downloads.count)")
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.glass)
                .controlSize(.large)
            }
        }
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
/// scrolled.
private struct WebContainer: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        attach(to: view)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        guard webView.superview !== view else { return }
        view.subviews.forEach { $0.removeFromSuperview() }
        attach(to: view)
    }

    private func attach(to view: UIView) {
        webView.removeFromSuperview()
        webView.frame = view.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(webView)
    }
}

/// A new tab, like Safari's start page: the favorites as icons to open (held: open in a new tab, or take off);
/// nothing when there are none. A private tab says what it keeps.
private struct BrowserStartView: View {
    let open: (URL) -> Void
    @Environment(BrowserStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                if store.current?.isPrivate == true {
                    VStack(spacing: Space.s) {
                        Image(systemName: "hand.raised.fill")
                            .font(.largeTitle)
                            .foregroundStyle(.indigo)
                        Text("Tab riêng tư")
                            .font(.title3.weight(.semibold))
                        Text("Trang không vào lịch sử, đăng nhập và cookie mất khi đóng tab.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                }
                if !store.favorites.isEmpty {
                    VStack(alignment: .leading, spacing: Space.l) {
                        Text("Yêu thích")
                            .font(.title2.bold())
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: FavoriteTile.width), spacing: Space.l, alignment: .top)],
                            spacing: Space.xl
                        ) {
                            ForEach(store.favorites) { page in
                                FavoriteTile(page: page) { open(page.url) }
                                    .contextMenu {
                                        Button("Mở trong tab mới", systemImage: "plus.square.on.square") {
                                            store.newTab(url: page.url)
                                        }
                                        Button("Xoá khỏi yêu thích", systemImage: "star.slash", role: .destructive) {
                                            store.removeFavorite(page)
                                        }
                                    }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.top, Space.xxl)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemBackground))
    }
}

/// A favorite: the site's icon on a rounded tile, its name under it.
private struct FavoriteTile: View {
    /// The tile's side (and the grid's narrowest column).
    static let width = Size.field + Space.l

    let page: SitePage
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(spacing: Space.s) {
                SiteIcon(url: page.url, isPrivate: false, size: Size.inner, letter: page.host)
                    .frame(width: Self.width, height: Self.width)
                    .background(
                        Color(.secondarySystemBackground),
                        in: .rect(cornerRadius: Radius.tile(Self.width), style: .continuous))
                Text(verbatim: page.name)
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(width: Self.width + Space.l)
            }
        }
        .buttonStyle(.plain)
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
