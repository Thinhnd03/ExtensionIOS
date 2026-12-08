import SwiftUI
import UIKit

/// The open tabs as cards (how each looked when last left): one to show, ✕ to close, a new one, all closed.
struct BrowserTabsScreen: View {
    @Environment(BrowserStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var confirmAll = false

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Space.l)], spacing: Space.l) {
                    ForEach(store.tabs) { tab in
                        TabCard(tab: tab, selected: tab.id == store.currentID) { store.close(tab) }
                            .onTapGesture {
                                store.select(tab)
                                dismiss()
                            }
                    }
                }
                .padding(Space.l)
            }
            .navigationTitle(Text("\(store.tabs.count) tab đang mở"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Đóng tất cả", role: .destructive) { confirmAll = true }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong", systemImage: "checkmark") { dismiss() }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button("Tab mới", systemImage: "plus") {
                        store.newTab()
                        dismiss()
                    }
                }
            }
            .alert("Đóng tất cả tab?", isPresented: $confirmAll) {
                Button("Đóng tất cả", role: .destructive) {
                    store.closeAll()
                    dismiss()
                }
                Button("Huỷ", role: .cancel) {}
            }
        }
    }
}

/// A tab in the grid: its picture, its title, ✕.
private struct TabCard: View {
    let tab: BrowserTab
    let selected: Bool
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Color(.secondarySystemBackground)
                .aspectRatio(3 / 4, contentMode: .fit)
                .overlay {
                    if let image = tab.snapshot {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(systemName: "globe")
                            .font(.largeTitle)
                            .foregroundStyle(.tertiary)
                    }
                }
                .clipped()
            HStack(spacing: Space.xs) {
                if tab.isPrivate {
                    Image(systemName: "hand.raised.fill")
                        .font(.caption)
                        .foregroundStyle(.indigo)
                        .accessibilityLabel(Text("Tab riêng tư"))
                }
                Group {
                    if tab.url == nil, tab.pending == nil {
                        Text("Tab mới")
                    } else {
                        Text(verbatim: tab.title.isEmpty ? ((tab.url ?? tab.pending?.url)?.host() ?? "") : tab.title)
                    }
                }
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                Spacer(minLength: 0)
                Button(action: close) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Đóng tab"))
            }
            .padding(Space.s)
        }
        .background(.background.secondary)
        .clipShape(.rect(cornerRadius: Radius.bubble, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.bubble, style: .continuous)
                .strokeBorder(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator), lineWidth: selected ? 3 : 1)
        }
        .contentShape(.rect(cornerRadius: Radius.bubble))
    }
}

/// The favorites, or the history (by day, with "Xoá lịch sử"): one opens in the tab on screen.
struct BrowserPagesScreen: View {
    enum Kind { case favorites, history }

    let kind: Kind
    @Environment(BrowserStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            List {
                switch kind {
                case .favorites:
                    ForEach(store.favorites) { page in
                        row(page) { store.removeFavorite(page) }
                    }
                case .history:
                    if store.noHistory {
                        Section {
                            Label("Đang không lưu lịch sử: các trang mở mới không được ghi lại.", systemImage: "eye.slash")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    ForEach(days, id: \.self) { day in
                        Section {
                            ForEach(store.history.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }) { page in
                                row(page) { store.removeHistory(page) }
                            }
                        } header: {
                            Text(day, format: .dateTime.weekday(.wide).day().month().year())
                        }
                    }
                }
            }
            .overlay {
                if isEmpty {
                    EmptyState(
                        title: kind == .favorites ? "Chưa có trang yêu thích" : "Chưa có lịch sử",
                        symbol: kind == .favorites ? "star" : "clock",
                        text: kind == .favorites
                            ? String(localized: "Nhấn ngôi sao trên thanh địa chỉ để lưu trang.", bundle: .app)
                            : nil)
                }
            }
            .navigationTitle(kind == .favorites ? Text("Trang yêu thích") : Text("Lịch sử"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong", systemImage: "checkmark") { dismiss() }
                }
                if kind == .history, !store.history.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Xoá lịch sử", role: .destructive) { confirmClear = true }
                    }
                }
            }
            .alert("Xoá toàn bộ lịch sử?", isPresented: $confirmClear) {
                Button("Xoá lịch sử", role: .destructive) { store.clearHistory() }
                Button("Huỷ", role: .cancel) {}
            }
        }
    }

    private var isEmpty: Bool { kind == .favorites ? store.favorites.isEmpty : store.history.isEmpty }

    /// The days of the history, newest first.
    private var days: [Date] {
        var seen = Set<Date>()
        return store.history
            .map { Calendar.current.startOfDay(for: $0.date) }
            .filter { seen.insert($0).inserted }
    }

    private func row(_ page: SitePage, remove: @escaping () -> Void) -> some View {
        Button {
            store.open(page.url)
            dismiss()
        } label: {
            PageRow(page: page)
        }
        .tint(.primary)
        .swipeActions {
            Button("Xoá", systemImage: "trash", role: .destructive, action: remove)
        }
    }
}

/// "Video đã tải": the downloads going on, then the videos kept in the app (newest first) to watch without the
/// network, or delete. They stay in the app: no saving to Photos or Files.
struct DownloadedVideosScreen: View {
    @Environment(BrowserStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var playing: SavedVideo? = nil

    var body: some View {
        NavigationStack {
            List {
                if !store.downloads.isEmpty {
                    Section("Đang tải") {
                        ForEach(store.downloads) { DownloadRow(item: $0) }
                    }
                }
                if !store.saved.isEmpty {
                    Section {
                        ForEach(store.saved) { video in
                            Button { playing = video } label: { SavedRow(video: video) }
                                .tint(.primary)
                                .swipeActions {
                                    Button("Xoá", systemImage: "trash", role: .destructive) { store.delete(video) }
                                }
                        }
                    } footer: {
                        Text("Video chỉ lưu trong app và xem được khi không có mạng. Vuốt sang trái để xoá.")
                    }
                }
            }
            .overlay {
                if store.saved.isEmpty, store.downloads.isEmpty {
                    EmptyState(
                        title: "Chưa có video", symbol: "play.square.stack",
                        text: String(localized: "Mở trang có video rồi nhấn Tải video.", bundle: .app))
                }
            }
            .navigationTitle("Video đã tải")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong", systemImage: "checkmark") { dismiss() }
                }
            }
            .fullScreenCover(item: $playing) { OfflinePlayerScreen(video: $0) }
        }
    }
}

/// A download going on: its progress and size, ✕; or why it failed.
private struct DownloadRow: View {
    let item: VideoDownload
    @Environment(BrowserStore.self) private var store

    var body: some View {
        HStack(spacing: Space.m) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(verbatim: item.video.title.isEmpty ? item.video.url.lastPathComponent : item.video.title)
                    .lineLimit(1)
                if let failure = item.failure {
                    Text(failure).font(.footnote).foregroundStyle(.red)
                } else {
                    if let fraction = item.fraction {
                        ProgressView(value: fraction)
                    } else {
                        ProgressView().progressViewStyle(.linear)
                    }
                    Text(verbatim: sizes)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Button { store.cancel(item) } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Huỷ"))
        }
    }

    private var sizes: String {
        if item.video.stream {
            return (item.fraction ?? 0).formatted(.percent.precision(.fractionLength(0)))
        }
        let received = item.received.formatted(.byteCount(style: .file))
        guard item.total > 0 else { return received }
        return received + " / " + item.total.formatted(.byteCount(style: .file))
    }
}

/// A downloaded video: its first picture, its title, its length and size.
private struct SavedRow: View {
    let video: SavedVideo

    var body: some View {
        HStack(spacing: Space.m) {
            Color.black
                .frame(width: Size.rowAvatar * 16 / 9, height: Size.rowAvatar)
                .overlay {
                    if let image = UIImage(contentsOfFile: video.thumbnail.path) {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        Image(systemName: "play.fill").foregroundStyle(.white)
                    }
                }
                .clipShape(.rect(cornerRadius: Radius.inner(Radius.card, padding: Space.row), style: .continuous))
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(verbatim: video.title).lineLimit(2)
                Text(verbatim: details).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var details: String {
        var parts: [String] = []
        if video.duration > 0 { parts.append(Duration.seconds(video.duration).formatted(.time(pattern: .minuteSecond))) }
        parts.append(video.size.formatted(.byteCount(style: .file)))
        parts.append(video.date.formatted(date: .numeric, time: .omitted))
        return parts.joined(separator: " · ")
    }
}
