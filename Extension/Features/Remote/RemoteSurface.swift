@preconcurrency import AVFoundation
import SwiftUI
import UIKit

/// The PC's screen, a touchpad over it:
/// - one finger moves the cursor (like a laptop's touchpad: by how far it slides, finer when zoomed in);
/// - a tap clicks where the cursor is, a two-finger tap is a right click;
/// - held (a short moment) then moved: drag (the left button stays down until the finger lifts);
/// - two fingers pinch to zoom in anywhere and slide the zoomed picture; zoomed in, the picture follows the cursor.
struct RemoteSurface: UIViewRepresentable {
    let session: RemoteSession
    /// The phone's keyboard, typing into the PC.
    @Binding var typing: Bool

    func makeUIView(context: Context) -> SurfaceView {
        SurfaceView(session: session, typing: $typing)
    }

    func updateUIView(_ view: SurfaceView, context: Context) {
        view.typingBinding = $typing
        view.update()
        if typing, !view.keys.isFirstResponder {
            view.keys.becomeFirstResponder()
        } else if !typing, view.keys.isFirstResponder {
            view.keys.resignFirstResponder()
        }
    }
}

final class SurfaceView: UIView, UIGestureRecognizerDelegate {
    private let session: RemoteSession
    var typingBinding: Binding<Bool>
    /// The picture, zoomed and slid (the cursor is drawn above it, at the picture's scale, as on the PC).
    private let content = UIView()
    private let arrow = UIImageView()
    let keys: KeyCatcher

    private var scale: CGFloat = 1
    /// Where the zoomed picture is, from the picture at rest.
    private var shift = CGPoint.zero
    private var lastPan = CGPoint.zero
    private var lastHold = CGPoint.zero
    /// Two fingers on the picture (zooming or sliding it): the one-finger slide does not move the cursor meanwhile.
    private var zooming = false

    init(session: RemoteSession, typing: Binding<Bool>) {
        self.session = session
        typingBinding = typing
        keys = KeyCatcher(session: session)
        super.init(frame: .zero)
        backgroundColor = .black
        clipsToBounds = true
        content.layer.addSublayer(session.layer)
        addSubview(content)
        arrow.image = Self.ownArrow
        arrow.contentMode = .scaleToFill
        // a thin light edge: the PC's black I-beam shows on dark parts too
        arrow.layer.shadowColor = UIColor.white.cgColor
        arrow.layer.shadowOpacity = 0.9
        arrow.layer.shadowRadius = 0.75
        arrow.layer.shadowOffset = .zero
        addSubview(arrow)
        addSubview(keys)
        // the keyboard gone some other way (an iPad's hide key): the keyboard button follows
        keys.onHide = { [weak self] in
            Task { @MainActor in
                if self?.typingBinding.wrappedValue == true { self?.typingBinding.wrappedValue = false }
            }
        }
        gestures()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // ---- the picture ----

    /// The screen fitted in the view, at rest.
    private var rest: CGRect {
        let size = session.screen
        guard bounds.width > 0, bounds.height > 0, size.width > 0 else { return bounds }
        let fit = min(bounds.width / size.width, bounds.height / size.height)
        let width = size.width * fit
        let height = size.height * fit
        return CGRect(x: (bounds.width - width) / 2, y: (bounds.height - height) / 2, width: width, height: height)
    }

    /// The picture now: at rest, zoomed by `scale`, slid by `shift`.
    private var shown: CGRect {
        let base = rest
        return CGRect(
            x: base.minX + shift.x, y: base.minY + shift.y, width: base.width * scale, height: base.height * scale)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        update()
    }

    /// The picture and the cursor where they are now (no animation).
    func update() {
        clamp()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let frame = shown
        content.frame = frame
        session.layer.frame = content.bounds
        let point = cursorPoint
        arrow.isHidden = !session.cursorVisible || session.phase != .live
        if let shape = session.cursorShape {
            // the PC's own cursor at the picture's scale (bigger when zoomed in, as the screen is), never too small
            // to find
            let scale = max(frame.width / max(1, session.screen.width), Self.smallest / max(1, shape.size.height))
            if arrow.image !== shape.image { arrow.image = shape.image }
            arrow.frame = CGRect(
                x: point.x - shape.hotSpot.x * scale, y: point.y - shape.hotSpot.y * scale,
                width: shape.size.width * scale, height: shape.size.height * scale)
        } else {
            // a PC that does not send its cursor: the phone's own arrow, its tip at the top left, a little in
            if arrow.image !== Self.ownArrow { arrow.image = Self.ownArrow }
            let size = Self.ownArrow?.size ?? .zero
            arrow.frame = CGRect(
                x: point.x - size.width * 0.3, y: point.y - size.height * 0.12, width: size.width, height: size.height)
        }
        CATransaction.commit()
    }

    /// The cursor's smallest height on the phone (a PC's 32 px cursor is drawn at the picture's scale above it).
    private static let smallest: CGFloat = 16
    private static let ownArrow = UIImage(
        systemName: "cursorarrow", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .regular))?
        .withTintColor(.black, renderingMode: .alwaysOriginal)

    private var cursorPoint: CGPoint {
        let frame = shown
        return CGPoint(x: frame.minX + session.cursor.x * frame.width, y: frame.minY + session.cursor.y * frame.height)
    }

    /// The zoomed picture never leaves a gap it could fill; smaller than the view on one side: centred on it.
    private func clamp() {
        scale = min(6, max(1, scale))
        let base = rest
        let width = base.width * scale
        let height = base.height * scale
        if width <= bounds.width {
            shift.x = (bounds.width - width) / 2 - base.minX
        } else {
            shift.x = min(-base.minX, max(bounds.width - width - base.minX, shift.x))
        }
        if height <= bounds.height {
            shift.y = (bounds.height - height) / 2 - base.minY
        } else {
            shift.y = min(-base.minY, max(bounds.height - height - base.minY, shift.y))
        }
    }

    /// Zoomed in: the cursor kept in sight (the picture slides when it nears an edge).
    private func follow() {
        guard scale > 1 else { return }
        let point = cursorPoint
        let margin: CGFloat = 48
        if point.x < margin { shift.x += margin - point.x }
        if point.x > bounds.width - margin { shift.x -= point.x - (bounds.width - margin) }
        if point.y < margin { shift.y += margin - point.y }
        if point.y > bounds.height - margin { shift.y -= point.y - (bounds.height - margin) }
    }

    // ---- the fingers ----

    private func gestures() {
        let move = UIPanGestureRecognizer(target: self, action: #selector(moved(_:)))
        move.maximumNumberOfTouches = 1
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.minimumPressDuration = 0.35
        hold.allowableMovement = 12
        move.require(toFail: hold)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        let rightTap = UITapGestureRecognizer(target: self, action: #selector(rightTapped))
        rightTap.numberOfTouchesRequired = 2
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:)))
        let slide = UIPanGestureRecognizer(target: self, action: #selector(slid(_:)))
        slide.minimumNumberOfTouches = 2
        slide.maximumNumberOfTouches = 2
        pinch.delegate = self
        slide.delegate = self
        rightTap.require(toFail: pinch)
        for recognizer in [move, hold, tap, rightTap, pinch, slide] { addGestureRecognizer(recognizer) }
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        // pinch and the two-finger slide together
        (gestureRecognizer is UIPinchGestureRecognizer && other is UIPanGestureRecognizer)
            || (gestureRecognizer is UIPanGestureRecognizer && other is UIPinchGestureRecognizer)
    }

    /// A finger's slide, in the PC's pixels: as far on the PC as on the picture, faster when the finger is fast.
    private func pixels(_ delta: CGPoint, speed: CGFloat) -> CGPoint {
        let frame = shown
        guard frame.width > 0 else { return .zero }
        let boost = 1.3 + min(1.7, speed / 1200)
        let ratio = session.screen.width / frame.width * boost
        return CGPoint(x: delta.x * ratio, y: delta.y * ratio)
    }

    private func moveCursor(by delta: CGPoint, speed: CGFloat) {
        let step = pixels(delta, speed: speed)
        session.move(dx: step.x, dy: step.y)
        follow()
        update()
    }

    @objc private func moved(_ pan: UIPanGestureRecognizer) {
        guard !zooming else {
            lastPan = pan.translation(in: self)
            return
        }
        let now = pan.translation(in: self)
        switch pan.state {
        case .began:
            lastPan = .zero
            fallthrough
        case .changed:
            let velocity = pan.velocity(in: self)
            moveCursor(by: CGPoint(x: now.x - lastPan.x, y: now.y - lastPan.y), speed: hypot(velocity.x, velocity.y))
            lastPan = now
        default:
            lastPan = .zero
        }
    }

    @objc private func held(_ press: UILongPressGestureRecognizer) {
        let point = press.location(in: self)
        switch press.state {
        case .began:
            lastHold = point
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            session.button(right: false, down: true)
        case .changed:
            moveCursor(by: CGPoint(x: point.x - lastHold.x, y: point.y - lastHold.y), speed: 0)
            lastHold = point
        case .ended, .cancelled, .failed:
            session.button(right: false, down: false)
        default:
            break
        }
    }

    @objc private func tapped() {
        session.click()
    }

    @objc private func rightTapped() {
        session.click(right: true)
    }

    @objc private func pinched(_ pinch: UIPinchGestureRecognizer) {
        switch pinch.state {
        case .began, .changed:
            zooming = true
        default:
            zooming = false
            return
        }
        guard pinch.numberOfTouches == 2 else { return }
        let center = pinch.location(in: self)
        let before = shown
        let next = min(6, max(1, scale * pinch.scale))
        let factor = next / scale
        pinch.scale = 1
        // the point under the fingers stays under them
        let newX = center.x - (center.x - before.minX) * factor
        let newY = center.y - (center.y - before.minY) * factor
        scale = next
        let base = rest
        shift = CGPoint(x: newX - base.minX, y: newY - base.minY)
        update()
    }

    @objc private func slid(_ pan: UIPanGestureRecognizer) {
        zooming = pan.state == .began || pan.state == .changed
        let moved = pan.translation(in: self)
        pan.setTranslation(.zero, in: self)
        guard scale > 1 else { return }
        shift.x += moved.x
        shift.y += moved.y
        update()
    }
}

/// The phone's keyboard, its keys sent to the PC as they are typed (with a bar of the keys a phone lacks).
final class KeyCatcher: UIView, UIKeyInput {
    private let session: RemoteSession
    var onHide: (() -> Void)?
    /// The bar's controller, kept (only its view is given to the keyboard).
    private var barHost: UIHostingController<KeyBar>?
    private lazy var bar: UIView = {
        let host = UIHostingController(rootView: KeyBar(send: { [weak self] key in self?.session.key(key) }))
        host.view.backgroundColor = .clear
        host.sizingOptions = .intrinsicContentSize
        // the notch's side kept clear, as the keyboard's keys do
        host.safeAreaRegions = .container
        host.view.frame = CGRect(x: 0, y: 0, width: 0, height: Size.control + Space.s * 2)
        barHost = host
        return host.view
    }()

    init(session: RemoteSession) {
        self.session = session
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var canBecomeFirstResponder: Bool { true }

    @discardableResult
    override func resignFirstResponder() -> Bool {
        let gone = super.resignFirstResponder()
        if gone { onHide?() }
        return gone
    }
    override var inputAccessoryView: UIView? { bar }

    var hasText: Bool { true }
    var autocorrectionType: UITextAutocorrectionType = .no
    var autocapitalizationType: UITextAutocapitalizationType = .none
    var spellCheckingType: UITextSpellCheckingType = .no
    var smartQuotesType: UITextSmartQuotesType = .no
    var smartDashesType: UITextSmartDashesType = .no
    var smartInsertDeleteType: UITextSmartInsertDeleteType = .no
    var keyboardType: UIKeyboardType = .default
    var returnKeyType: UIReturnKeyType = .default

    func insertText(_ text: String) {
        if text == "\n" {
            session.key("enter")
        } else {
            session.type(text)
        }
    }

    func deleteBackward() {
        session.key("backspace")
    }
}

/// The keys a phone's keyboard lacks, in one row above it: Esc and Tab over its first keys, the arrows over its last
/// (the keyboard has its own delete; it goes away from the keyboard button beside the picture).
private struct KeyBar: View {
    let send: (String) -> Void

    var body: some View {
        GlassEffectContainer(spacing: Space.s) {
            HStack(spacing: Space.s) {
                key("Esc", "escape")
                key("Tab", "tab")
                Spacer(minLength: 0)
                icon("arrow.left", "left")
                icon("arrow.up", "up")
                icon("arrow.down", "down")
                icon("arrow.right", "right")
            }
            .font(.body.weight(.semibold))
            // in line with the keyboard's first and last letters (Q, P), which sit further in than the safe area,
            // so the outer keys stay clear of the buttons on both sides of the picture
            .padding(.horizontal, Space.row + Space.m)
            .padding(.vertical, Space.s)
        }
    }

    private func key(_ title: String, _ name: String) -> some View {
        Button { send(name) } label: {
            Text(verbatim: title)
                .padding(.horizontal, Space.m)
                .frame(height: Size.control)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private func icon(_ symbol: String, _ name: String) -> some View {
        Button { send(name) } label: {
            Image(systemName: symbol)
                .frame(width: Size.control, height: Size.control)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
    }
}
