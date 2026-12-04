import AVKit
import SwiftUI

/// A picture (pinch and double tap to zoom) or a video / voice message, full screen.
struct MediaViewer: View {
    let item: MediaItem

    @Environment(\.dismiss) private var dismiss
    @State private var saved = 0
    @State private var failed = 0

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                switch item.kind {
                case .image: ZoomableImage(item: item)
                case .video: Player(url: item.url)
                }
            }
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .close) { dismiss() }
                }
                if let url = item.url {
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: url)
                    }
                    if item.kind == .image {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                Task { if await PhotoSaver.saveImage(from: url) { saved += 1 } else { failed += 1 } }
                            } label: {
                                Label("Lưu vào Ảnh", systemImage: "square.and.arrow.down")
                            }
                        }
                    }
                }
            }
        }
        // dark only inside the viewer (preferredColorScheme would switch the whole app for a moment: a flash)
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(.success, trigger: saved)
        .sensoryFeedback(.error, trigger: failed)
    }
}

private struct ZoomableImage: View {
    let item: MediaItem
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        Group {
            if let data = item.localImage, item.url == nil, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                // the bubble's picture (in memory) at once, then the full size over it: no blank frame while zooming
                RemoteImage(url: item.url, size: 2400, contentMode: .fit) {
                    RemoteImage(url: item.url, size: MessageBubble.pictureSize, contentMode: .fit) {
                        ProgressView().tint(.white)
                    }
                }
            }
        }
        .scaleEffect(scale)
        .offset(offset)
        .gesture(
            MagnifyGesture()
                .onChanged { scale = max(1, min(5, lastScale * $0.magnification)) }
                .onEnded { _ in
                    lastScale = scale
                    if scale == 1 { withAnimation(.smooth) { offset = .zero }; lastOffset = .zero }
                }
                .simultaneously(with: DragGesture()
                    .onChanged { value in
                        guard scale > 1 else { return }
                        offset = CGSize(width: lastOffset.width + value.translation.width,
                                        height: lastOffset.height + value.translation.height)
                    }
                    .onEnded { _ in lastOffset = offset }))
        .onTapGesture(count: 2) {
            withAnimation(.smooth) {
                scale = scale > 1 ? 1 : 2.5
                lastScale = scale
                offset = .zero
                lastOffset = .zero
            }
        }
        .accessibilityAddTraits(.isImage)
    }
}

private struct Player: View {
    let url: URL?
    @State private var player: AVPlayer?

    var body: some View {
        VideoPlayer(player: player)
            .onAppear {
                AppAudio.playback() // its sound plays (a silent switch too), other apps pause
                guard player == nil, let url else { return }
                let p = AVPlayer(url: url)
                player = p
                p.play()
            }
            .onDisappear {
                player?.pause()
                AppAudio.ambient()
            }
    }
}
