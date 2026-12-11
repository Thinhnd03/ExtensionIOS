@preconcurrency import AVFoundation
import Foundation
import Observation
import UIKit

/// One time controlling a PC: its screen's size and name, the cursor (moved here at once, the PC's word after), the
/// picture's layer, and the mouse and keys sent to it.
@Observable
final class RemoteSession: Identifiable {
    enum Phase: Equatable {
        case connecting
        case live
        /// Over: why (nil: closed here).
        case ended(String?)
        case wrongCode
        case busy
        /// A saved PC no longer knows this phone ("Quên các điện thoại" on it): its code is needed again.
        case forgotten
    }

    let id = UUID()
    let target: RemoteTarget
    let code: String
    /// A saved PC's key (instead of the code).
    let key: String?
    private(set) var phase: Phase = .connecting
    /// The PC's screen, in its pixels.
    private(set) var screen = CGSize(width: 1920, height: 1080)
    private(set) var name: String
    /// Where the cursor is, in 0...1 of the screen.
    private(set) var cursor = CGPoint(x: 0.5, y: 0.5)
    private(set) var cursorVisible = true
    /// The cursor's picture as the PC shows it now (nil: a PC that does not send it; the phone's own arrow then).
    private(set) var cursorShape: CursorShape?
    /// The PC's screen locked: black, its own keyboard and mouse off, the phone still in control.
    private(set) var locked = false
    /// The picture: the link decodes the screen straight into it.
    let layer = AVSampleBufferDisplayLayer()

    @ObservationIgnored private var link: RemoteLink?
    /// The finger moved the cursor just now: the PC's (late) positions do not pull it back meanwhile.
    @ObservationIgnored private var movedAt = Date.distantPast

    init(target: RemoteTarget, code: String, key: String? = nil) {
        self.target = target
        self.code = code
        self.key = key
        name = target.name
        layer.videoGravity = .resizeAspect
        layer.backgroundColor = UIColor.black.cgColor
        connect()
    }

    func connect() {
        link?.close()
        phase = .connecting
        let link = RemoteLink(
            target: target, code: code, key: key, device: UIDevice.current.name, renderer: layer.sampleBufferRenderer
        ) { [weak self] event in
            guard let self else { return }
            Task { @MainActor in self.handle(event) }
        }
        self.link = link
        link.start()
    }

    private func handle(_ event: RemoteLink.Event) {
        switch event {
        case .welcome(let width, let height, let name, let pc, let port, let addresses, let newKey):
            screen = CGSize(width: max(1, width), height: max(1, height))
            if !name.isEmpty { self.name = name }
            // saved (or kept up to date) for one tap next time
            RemoteSaved.remember(
                pc: pc, name: self.name, hosts: addresses, port: UInt16(clamping: port), key: newKey)
            phase = .live
        case .denied(let reason):
            switch reason {
            case "busy": phase = .busy
            case "forgotten":
                if let key { RemoteSaved.forget(key: key) }
                phase = .forgotten
            default: phase = .wrongCode
            }
        case .locked(let on):
            locked = on
        case .cursor(let x, let y, let visible):
            cursorVisible = visible
            if Date.now.timeIntervalSince(movedAt) > 0.25 { cursor = CGPoint(x: x, y: y) }
        case .shape(let width, let height, let hotX, let hotY, let rgba):
            if let shape = CursorShape(width: width, height: height, hotX: hotX, hotY: hotY, rgba: rgba) {
                cursorShape = shape
            }
        case .ended(let reason):
            locked = false // the PC unlocks itself when the phone goes away
            if case .live = phase {
                phase = .ended(reason)
            } else if phase == .connecting {
                phase = .ended(reason)
            }
        }
    }

    /// Lock or unlock the PC's screen (the PC answers with its state).
    func setLocked(_ on: Bool) {
        link?.send(RemoteMessage.frame(RemoteMessage.privacy, Data([on ? 1 : 0])))
    }

    func stop() {
        link?.close()
        link = nil
    }

    // ---- the mouse and keys ----

    /// The cursor moved by (dx, dy) of the PC's pixels.
    func move(dx: CGFloat, dy: CGFloat) {
        guard phase == .live, dx != 0 || dy != 0 else { return }
        movedAt = .now
        cursor = CGPoint(
            x: min(1, max(0, cursor.x + dx / screen.width)), y: min(1, max(0, cursor.y + dy / screen.height)))
        link?.send(RemoteMessage.frame(RemoteMessage.move, RemoteMessage.floats(Float(dx), Float(dy))))
    }

    func button(right: Bool, down: Bool) {
        link?.send(RemoteMessage.frame(RemoteMessage.button, Data([right ? 1 : 0, down ? 1 : 0])))
    }

    func click(right: Bool = false) {
        button(right: right, down: true)
        button(right: right, down: false)
    }

    /// The wheel: 120 = one notch, > 0 up.
    func scroll(_ amount: Int) {
        guard amount != 0 else { return }
        let value = UInt16(bitPattern: Int16(clamping: amount))
        link?.send(RemoteMessage.frame(RemoteMessage.scroll, Data([UInt8(value >> 8), UInt8(value & 0xFF)])))
    }

    func type(_ text: String) {
        guard !text.isEmpty else { return }
        link?.send(RemoteMessage.frame(RemoteMessage.text, Data(text.utf8)))
    }

    /// enter, backspace, escape, tab, left, right, up, down, delete, home, end
    func key(_ name: String) {
        link?.send(RemoteMessage.frame(RemoteMessage.key, Data(name.utf8)))
    }
}

/// The PC's cursor picture: drawn at the picture's scale, its hot spot on the cursor's place, as on the PC.
struct CursorShape {
    let image: UIImage
    /// In the PC's pixels.
    let size: CGSize
    let hotSpot: CGPoint

    init?(width: Int, height: Int, hotX: Int, hotY: Int, rgba: Data) {
        guard let provider = CGDataProvider(data: rgba as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let picture = CGImage(
                  width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                  space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider,
                  decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        image = UIImage(cgImage: picture)
        size = CGSize(width: width, height: height)
        hotSpot = CGPoint(x: hotX, y: hotY)
    }
}
