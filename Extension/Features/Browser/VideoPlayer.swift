import AVFoundation
import AVKit
import Observation
import SwiftUI
import UIKit

/// What the app's own player plays: a downloaded video (no network), or a video of a page (its file or HLS
/// playlist, with the page's headers, from where it was).
struct PlayerSource: Identifiable {
    let id = UUID()
    let url: URL
    let title: String
    var headers: [String: String] = [:]
    var start: Double = 0
    var duration: Double = 0

    init(url: URL, title: String, headers: [String: String] = [:], start: Double = 0, duration: Double = 0) {
        self.url = url
        self.title = title
        self.headers = headers
        self.start = start
        self.duration = duration
    }

    init(saved video: SavedVideo) {
        self.init(url: video.url, title: video.title, duration: video.duration)
    }
}

/// A video playing in the app's own player: where it is, how long it is, at the speed of Trình duyệt, 2x while
/// held; in its little window when the app is left while it plays.
@Observable
final class VideoPlayback {
    let player: AVPlayer
    private(set) var time = 0.0
    private(set) var duration = 0.0
    private(set) var playing = false
    /// Held: playing at 2x.
    private(set) var fast = false
    /// Why it cannot play (a stream whose key is on the network, a file iOS cannot read).
    private(set) var failure: String? = nil
    @ObservationIgnored private var rateBefore: Float = 1
    @ObservationIgnored private var observer: Any?
    @ObservationIgnored private var pip: AVPictureInPictureController?

    init(_ source: PlayerSource, speed: Double) {
        let options: [String: Any] = source.headers.isEmpty ? [:] : ["AVURLAssetHTTPHeaderFieldsKey": source.headers]
        player = AVPlayer(playerItem: AVPlayerItem(asset: AVURLAsset(url: source.url, options: options)))
        player.defaultRate = Float(speed)
        duration = source.duration
        time = source.start
        if source.start > 0 {
            player.seek(to: CMTime(seconds: source.start, preferredTimescale: 600))
        }
        observer = player.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: 4), queue: .main
        ) { [weak self] now in
            guard let self else { return }
            MainActor.assumeIsolated { self.tick(now) }
        }
    }

    private func tick(_ now: CMTime) {
        time = now.seconds.isFinite ? now.seconds : 0
        playing = player.timeControlStatus != .paused
        if let length = player.currentItem?.duration.seconds, length.isFinite, length > 0 { duration = length }
        if player.currentItem?.status == .failed, failure == nil {
            failure = player.currentItem?.error?.localizedDescription
                ?? String(localized: "Không phát được video này.", bundle: .app)
        }
    }

    /// The picture's layer: picture in picture from it (by itself when the app is left while it plays).
    func attach(_ layer: AVPlayerLayer) {
        guard pip == nil, AVPictureInPictureController.isPictureInPictureSupported() else { return }
        let controller = AVPictureInPictureController(playerLayer: layer)
        controller?.canStartPictureInPictureAutomaticallyFromInline = true
        pip = controller
    }

    var canPictureInPicture: Bool { AVPictureInPictureController.isPictureInPictureSupported() }

    func pictureInPicture() {
        guard let pip else { return }
        if pip.isPictureInPictureActive { pip.stopPictureInPicture() } else { pip.startPictureInPicture() }
    }

    func play() {
        if duration > 0, time >= duration - 0.5 { seek(to: 0) }
        player.play()
        playing = true
    }

    func toggle() {
        if playing {
            player.pause()
            playing = false
        } else {
            play()
        }
    }

    func seek(to seconds: Double) {
        let target = max(0, duration > 0 ? min(duration, seconds) : seconds)
        time = target
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func skip(_ seconds: Double) {
        seek(to: player.currentTime().seconds + seconds)
    }

    /// Held while playing: 2x until let go.
    func startFast() {
        guard player.timeControlStatus == .playing, !fast else { return }
        rateBefore = player.rate
        player.rate = 2
        fast = true
    }

    func endFast() {
        guard fast else { return }
        player.rate = rateBefore
        fast = false
    }

    func stop() {
        pip?.stopPictureInPicture()
        pip = nil
        player.pause()
        if let observer { player.removeTimeObserver(observer) }
        observer = nil
    }
}

/// A video on the whole screen: a tap shows or hides the controls, two taps on the left / right half
/// jump back / forward (the step of Trình duyệt), held while playing it plays at 2x.
struct VideoPlayerScreen: View {
    let source: PlayerSource
    @Environment(BrowserStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var playback: VideoPlayback? = nil
    @State private var controls = true
    /// The last double tap: which side, shown for a moment.
    @State private var jump: Jump? = nil
    @State private var holding: Task<Void, Never>? = nil
    @State private var releasedAt = Date.distantPast

    private struct Jump: Equatable {
        let back: Bool
        let id = UUID()
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()
                if let playback {
                    PlayerSurface(player: playback.player) { playback.attach($0) }.ignoresSafeArea()
                }
                Color.clear
                    .contentShape(.rect)
                    .ignoresSafeArea()
                    .gesture(
                        SpatialTapGesture(count: 2)
                            .onEnded { tap in skip(back: tap.location.x < geo.size.width / 2) }
                            .exclusively(before: TapGesture().onEnded { tapped() }))
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { drag in pressed(drag) }
                            .onEnded { _ in released() })
                if playback?.fast == true {
                    VStack {
                        badge(Text(verbatim: "2\u{00D7}"))
                            .padding(.top, Space.xl)
                        Spacer()
                    }
                }
                if let jump {
                    HStack {
                        if !jump.back { Spacer() }
                        badge(Label("\(store.seek) giây", systemImage: jump.back ? "gobackward" : "goforward"))
                            .frame(width: geo.size.width / 2)
                        if jump.back { Spacer() }
                    }
                    .transition(.opacity)
                }
                if controls, let playback {
                    controlsLayer(playback)
                        .transition(.opacity)
                }
                if let failure = playback?.failure {
                    badge(Label(failure, systemImage: "exclamationmark.triangle.fill"))
                        .padding(Space.xl)
                }
            }
        }
        .animation(.smooth(duration: 0.2), value: controls)
        .animation(.smooth(duration: 0.2), value: jump)
        .statusBarHidden(!controls)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            guard playback == nil else { return }
            let playback = VideoPlayback(source, speed: store.speed)
            self.playback = playback
            playback.play()
        }
        .onDisappear { playback?.stop() }
        // the controls go away by themselves while it plays
        .task(id: controls) {
            guard controls else { return }
            try? await Task.sleep(for: .seconds(3))
            if playback?.playing == true { controls = false }
        }
        .task(id: jump) {
            guard jump != nil else { return }
            try? await Task.sleep(for: .milliseconds(700))
            jump = nil
        }
    }

    private func badge(_ content: some View) -> some View {
        content
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.s)
            .glassEffect(.regular, in: .capsule)
    }

    private func controlsLayer(_ playback: VideoPlayback) -> some View {
        VStack(spacing: Space.l) {
            HStack(spacing: Space.m) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .frame(width: Size.control, height: Size.control)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel(Text("Đóng"))
                Text(source.title)
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if playback.canPictureInPicture {
                    Button { playback.pictureInPicture() } label: {
                        Image(systemName: "pip.enter")
                            .font(.body.weight(.semibold))
                            .frame(width: Size.control, height: Size.control)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .accessibilityLabel(Text("Hình trong hình"))
                }
            }
            Spacer()
            Button { playback.toggle() } label: {
                Image(systemName: playback.playing ? "pause.fill" : "play.fill")
                    .font(.largeTitle)
                    .frame(width: Size.control * 2, height: Size.control * 2)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            Spacer()
            VStack(spacing: Space.xs) {
                Slider(
                    value: Binding(get: { playback.time }, set: { playback.seek(to: $0) }),
                    in: 0...max(playback.duration, 1))
                HStack {
                    Text(clock(playback.time))
                    Spacer()
                    Text(clock(playback.duration))
                }
                .font(.caption.monospacedDigit())
            }
            .padding(Space.l)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.card))
        }
        .foregroundStyle(.white)
        .padding(Space.l)
    }

    private func clock(_ seconds: Double) -> String {
        Duration.seconds(seconds.isFinite ? max(0, seconds) : 0)
            .formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }

    private func tapped() {
        // letting go after 2x is not a tap
        guard Date.now.timeIntervalSince(releasedAt) > 0.6 else { return }
        controls.toggle()
    }

    private func skip(back: Bool) {
        playback?.skip(Double(back ? -store.seek : store.seek))
        jump = Jump(back: back)
    }

    private func pressed(_ drag: DragGesture.Value) {
        if holding == nil {
            holding = Task {
                try? await Task.sleep(for: .milliseconds(450))
                guard !Task.isCancelled else { return }
                playback?.startFast()
            }
        }
        if hypot(drag.translation.width, drag.translation.height) > Space.row { holding?.cancel() }
    }

    private func released() {
        holding?.cancel()
        holding = nil
        if playback?.fast == true {
            playback?.endFast()
            releasedAt = .now
        }
    }
}

/// The video's picture (AVPlayerLayer), fitted in the screen.
private struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer
    /// Its layer, once made (picture in picture).
    let made: (AVPlayerLayer) -> Void

    final class Surface: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.backgroundColor = .black
        view.playerLayer.videoGravity = .resizeAspect
        view.playerLayer.player = player
        made(view.playerLayer)
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {
        if view.playerLayer.player !== player { view.playerLayer.player = player }
    }
}
