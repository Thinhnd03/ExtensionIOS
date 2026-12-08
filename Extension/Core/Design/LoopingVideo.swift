import AVFoundation
import SwiftUI
import UIKit

/// A GIF sent as a short silent video (Telegram): plays by itself, over and over, without sound or controls, like
/// the picture it is. Only while on screen (the list makes it when it appears and drops it when it leaves).
struct LoopingVideo: UIViewRepresentable {
    let url: URL

    final class Coordinator {
        var player: AVQueuePlayer?
        var looper: AVPlayerLooper?
    }

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.playerLayer.videoGravity = .resizeAspect
        view.backgroundColor = .clear
        let player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        context.coordinator.looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        context.coordinator.player = player
        view.playerLayer.player = player
        player.play()
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {}

    static func dismantleUIView(_ view: PlayerView, coordinator: Coordinator) {
        coordinator.player?.pause()
        coordinator.looper?.disableLooping()
        view.playerLayer.player = nil
    }
}

/// The app's sound: silent GIFs never stop the music of another app; a video or voice message opened full screen
/// plays its sound (and pauses other apps') until it is closed.
enum AppAudio {
    static func ambient() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
    }

    /// Trình duyệt: the pages' videos have their sound with the phone on silent (the session is made active only when
    /// one plays, so music of another app goes on until then).
    static func media() {
        try? AVAudioSession.sharedInstance().setCategory(.playback)
    }

    static func playback() {
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
    }
}
