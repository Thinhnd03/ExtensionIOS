import SwiftUI
import UIKit

/// The open tabs on the whole screen, like Safari: their pictures in two columns (✕ on each, the site's icon and
/// title under it); at the top, search and the menu (new tabs, close all); at the bottom, a new tab, the private
/// tabs or the others, and ✓ back to the tab on screen.
struct BrowserTabsScreen: View {
    @Environment(BrowserStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var showsPrivate: Bool
    @State private var searching = false
    @State private var query = ""
    @State private var confirmAll = false
    @FocusState private var focused: Bool
    @Namespace private var segment

    init(showsPrivate: Bool) {
        _showsPrivate = State(initialValue: showsPrivate)
    }

    /// The tabs of the side picked, those matching the search.
    private var list: [BrowserTab] {
        let words = query.trimmingCharacters(in: .whitespaces)
        return store.tabs.filter { tab in
            guard tab.isPrivate == showsPrivate else { return false }
            guard !words.isEmpty else { return true }
            let address = (tab.url ?? tab.pending?.url)?.absoluteString ?? ""
            return tab.title.localizedCaseInsensitiveContains(words) || address.localizedCaseInsensitiveContains(words)
        }
    }

    var body: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 150), spacing: Space.l, alignment: .top)],
                spacing: Space.xl
            ) {
                ForEach(list) { tab in
                    TabCard(tab: tab, selected: tab.id == store.currentID) {
                        withAnimation(.smooth) { store.close(tab) }
                    }
                    .onTapGesture { show(tab) }
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.s)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .overlay {
            if list.isEmpty {
                if !query.isEmpty {
                    EmptyState(title: "Không có tab nào khớp", symbol: "magnifyingglass")
                } else if showsPrivate {
                    EmptyState(
                        title: "Tab riêng tư", symbol: "hand.raised.fill",
                        text: String(localized: "Trang không vào lịch sử, đăng nhập và cookie mất khi đóng tab. Nhấn + để mở.", bundle: .app))
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .animation(.smooth, value: showsPrivate)
        .alert(showsPrivate ? Text("Đóng tất cả tab riêng tư?") : Text("Đóng tất cả tab?"), isPresented: $confirmAll) {
            Button("Đóng tất cả", role: .destructive) {
                store.closeAll(isPrivate: showsPrivate)
                if !showsPrivate { dismiss() }
            }
            Button("Huỷ", role: .cancel) {}
        }
    }

    // ---- the bars ----

    private var topBar: some View {
        GlassEffectContainer(spacing: Space.s) {
            HStack(spacing: Space.s) {
                if searching {
                    HStack(spacing: Space.xs) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Tìm trong các tab", text: $query)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .focused($focused)
                            .onAppear { focused = true }
                    }
                    .padding(.horizontal, Space.l)
                    .frame(height: Size.field)
                    .glassEffect(.regular, in: .capsule)
                    Button("Huỷ") {
                        query = ""
                        searching = false
                    }
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, Space.l)
                    .frame(height: Size.field)
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                } else {
                    round("magnifyingglass", label: "Tìm trong các tab") { searching = true }
                    Spacer(minLength: 0)
                    Menu {
                        Button("Tab mới", systemImage: "plus.square.on.square") { add(isPrivate: false) }
                        Button("Tab riêng tư mới", systemImage: "hand.raised") { add(isPrivate: true) }
                        if !list.isEmpty {
                            Section {
                                Button(role: .destructive) { confirmAll = true } label: {
                                    if showsPrivate {
                                        Label("Đóng tất cả tab riêng tư", systemImage: "xmark.square")
                                    } else {
                                        Label("Đóng tất cả tab", systemImage: "xmark.square")
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.title3.weight(.semibold))
                            .frame(width: Size.field, height: Size.field)
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .accessibilityLabel(Text("Thêm"))
                }
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.s)
    }

    private var bottomBar: some View {
        GlassEffectContainer(spacing: Space.s) {
            HStack(spacing: Space.s) {
                round("plus", label: showsPrivate ? "Tab riêng tư mới" : "Tab mới") { add(isPrivate: showsPrivate) }
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    side(Text("Riêng tư"), on: showsPrivate) { showsPrivate = true }
                    side(Text("\(normalCount) tab"), on: !showsPrivate) { showsPrivate = false }
                }
                .padding(Space.xs)
                .glassEffect(.regular, in: .capsule)
                Spacer(minLength: 0)
                Button { done() } label: {
                    Image(systemName: "checkmark")
                        .font(.title3.weight(.semibold))
                        .frame(width: Size.field, height: Size.field)
                }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .accessibilityLabel(Text("Xong"))
            }
        }
        .padding(.horizontal, Space.l)
        .padding(.bottom, Space.s)
    }

    private var normalCount: Int { store.tabs.filter { !$0.isPrivate }.count }

    private func round(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .frame(width: Size.field, height: Size.field)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(Text(label))
    }

    /// One side of "Riêng tư | N tab": the one picked on a light capsule that slides between them.
    private func side(_ title: Text, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            title
                .font(.body.weight(.semibold))
                .foregroundStyle(on ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                .padding(.horizontal, Space.l)
                .frame(height: Size.control)
                .background {
                    if on {
                        Capsule()
                            .fill(.background.opacity(0.85))
                            .matchedGeometryEffect(id: "side", in: segment)
                    }
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // ---- actions ----

    private func show(_ tab: BrowserTab) {
        store.select(tab)
        dismiss()
    }

    private func add(isPrivate: Bool) {
        store.newTab(isPrivate: isPrivate)
        dismiss()
    }

    /// ✓: back to the tab on screen; on the other side, its last tab (none there: a new one).
    private func done() {
        if store.current?.isPrivate != showsPrivate {
            if let last = store.tabs.last(where: { $0.isPrivate == showsPrivate }) {
                store.select(last)
            } else {
                store.newTab(isPrivate: showsPrivate)
            }
        }
        dismiss()
    }
}

/// A tab in the grid: its picture with ✕, the site's icon and title under it.
private struct TabCard: View {
    let tab: BrowserTab
    let selected: Bool
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Color(.secondarySystemBackground)
                .aspectRatio(3 / 4, contentMode: .fit)
                .overlay(alignment: .top) {
                    if let image = tab.snapshot {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(systemName: tab.isPrivate ? "hand.raised.fill" : "globe")
                            .font(.largeTitle)
                            .foregroundStyle(.tertiary)
                            .frame(maxHeight: .infinity)
                    }
                }
                .clipShape(.rect(cornerRadius: Radius.bubble, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.bubble, style: .continuous)
                        .strokeBorder(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator), lineWidth: selected ? 3 : 0.5)
                }
                .overlay(alignment: .topTrailing) {
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.secondary)
                            .frame(width: Size.inner, height: Size.inner)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .padding(Space.s)
                    .accessibilityLabel(Text("Đóng tab"))
                }
                .shadow(color: .black.opacity(0.08), radius: Space.s, y: Space.xs)
            HStack(spacing: Space.xs) {
                SiteIcon(url: tab.isPrivate ? nil : (tab.url ?? tab.pending?.url), isPrivate: tab.isPrivate)
                Group {
                    if tab.url == nil, tab.pending == nil {
                        Text("Tab mới")
                    } else {
                        Text(verbatim: tab.title.isEmpty ? ((tab.url ?? tab.pending?.url)?.host() ?? "") : tab.title)
                    }
                }
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            }
            .padding(.horizontal, Space.xxs)
        }
        .contentShape(.rect)
    }
}

/// A site's own icon (/favicon.ico); while there is none, the site's first letter (`letter`) or a globe.
struct SiteIcon: View {
    let url: URL?
    let isPrivate: Bool
    var size: CGFloat = Space.l
    /// The site's name, for its letter when it has no icon.
    var letter: String? = nil

    var body: some View {
        Group {
            if let icon {
                AsyncImage(url: icon) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    placeholder
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: Radius.tile(size), style: .continuous))
    }

    @ViewBuilder private var placeholder: some View {
        if let first = letter?.first(where: { $0.isLetter || $0.isNumber }) {
            Text(verbatim: String(first).uppercased())
                .font(.system(size: size * 0.7, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
        } else {
            Image(systemName: isPrivate ? "hand.raised.fill" : "globe")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.secondary)
        }
    }

    private var icon: URL? {
        guard let url, let scheme = url.scheme, let host = url.host() else { return nil }
        return URL(string: "\(scheme)://\(host)/favicon.ico")
    }
}
