import SwiftUI
import UIKit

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
            .fullScreenCover(item: $playing) { VideoPlayerScreen(source: PlayerSource(saved: $0)) }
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
