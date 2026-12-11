import SwiftUI
import UIKit

/// Controlling the PC: its screen held sideways and fixed (the iPhone's notch on the left, so nothing on the right is
/// hidden), the picture in the PC's own shape, as tall as the phone and in the middle; in the black band on the
/// right, the left and right buttons, the wheel and the keyboard (over the picture's edge when the band is narrow);
/// "Trang chủ" in the band on the left, level with the lock on the right (the two bands are as wide), after a
/// question. The screen stays on.
struct RemoteScreen: View {
    let session: RemoteSession
    /// "Trang chủ": back to Tiện ích.
    let goHome: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var typing = false
    @State private var confirmHome = false
    @State private var leftDown = false
    @State private var rightDown = false
    @State private var lastScroll: CGFloat = 0

    /// The buttons' column (they lie over the picture's edge when the band beside it is narrower).
    private let band = Size.field + Space.l * 2

    var body: some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            let full = CGSize(width: geo.size.width + insets.leading + insets.trailing,
                              height: geo.size.height + insets.top + insets.bottom)
            let ratio = session.screen.width / max(1, session.screen.height)
            // the PC's screen in its own shape, as tall as the phone, in the middle
            let pictureWidth = min(full.width, full.height * ratio)
            let side = (full.width - pictureWidth) / 2
            ZStack {
                RemoteSurface(session: session, typing: $typing)
                    .frame(width: full.width, height: full.height)
                // the same column as the controls, mirrored: the home button where the lock is
                ZStack(alignment: .top) {
                    controls.hidden()
                    homeButton
                }
                .frame(width: max(side, band))
                .frame(maxWidth: .infinity, alignment: .leading)
                controls
                    .frame(width: max(side, band))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                state
            }
            .frame(width: full.width, height: full.height)
            .background(Color.black)
            .ignoresSafeArea()
        }
        // the reader keeps the safe area (its insets place the picture past the notch); what it draws ignores it
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
        .onAppear {
            Orientation.lock(.landscapeRight)
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            session.stop()
            Orientation.lock(AppDelegate.free)
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .alert("Thoát điều khiển máy tính?", isPresented: $confirmHome) {
            Button("Về trang chủ") {
                session.stop()
                goHome()
                dismiss()
            }
            Button("Ở lại", role: .cancel) {}
        } message: {
            Text("Máy tính sẽ được ngắt kết nối.")
        }
        .sensoryFeedback(.impact(weight: .light), trigger: leftDown) { _, down in down }
        .sensoryFeedback(.impact(weight: .light), trigger: rightDown) { _, down in down }
    }

    // ---- the band on the right ----

    private var controls: some View {
        // fits the shortest phone held sideways (375 pt): 2 circles, 2 buttons, the wheel
        GlassEffectContainer(spacing: Space.s) {
            VStack(spacing: Space.s) {
                Button { session.setLocked(!session.locked) } label: {
                    Image(systemName: session.locked ? "lock.fill" : "lock.open")
                        .font(.title3)
                        .frame(width: Size.field, height: Size.field)
                }
                .buttonStyle(.plain)
                .glassEffect(
                    session.locked ? .regular.tint(.orange).interactive() : .regular.interactive(), in: .circle)
                .accessibilityLabel(session.locked ? Text("Mở khoá màn hình máy tính") : Text("Khoá màn hình máy tính"))

                Button { typing.toggle() } label: {
                    Image(systemName: typing ? "keyboard.chevron.compact.down" : "keyboard")
                        .font(.title3)
                        .frame(width: Size.field, height: Size.field)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel(Text("Bàn phím"))

                mouseButton(right: false, down: $leftDown)
                mouseButton(right: true, down: $rightDown)

                wheel
            }
        }
        .foregroundStyle(.white)
        .disabled(session.phase != .live)
        .opacity(session.phase == .live ? 1 : 0.4)
    }

    /// A mouse button: down while the finger is on it (with the other hand on the picture: a drag).
    private func mouseButton(right: Bool, down: Binding<Bool>) -> some View {
        (right ? Text("Phải") : Text("Trái"))
            .font(.subheadline.weight(.semibold))
            .frame(width: Size.field, height: Size.field * 1.25)
            .background(down.wrappedValue ? Color.white.opacity(0.25) : .clear, in: .rect(cornerRadius: Radius.control))
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: Radius.control))
            .contentShape(.rect(cornerRadius: Radius.control))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !down.wrappedValue else { return }
                        down.wrappedValue = true
                        session.button(right: right, down: true)
                    }
                    .onEnded { _ in
                        down.wrappedValue = false
                        session.button(right: right, down: false)
                    })
            .accessibilityLabel(right ? Text("Chuột phải") : Text("Chuột trái"))
            .accessibilityAddTraits(.isButton)
    }

    /// The wheel: slide up and down on it (the page follows the finger, like on the phone).
    private var wheel: some View {
        VStack(spacing: Space.xs) {
            Image(systemName: "chevron.up")
            Image(systemName: "line.3.horizontal")
            Image(systemName: "chevron.down")
        }
        .font(.caption.weight(.semibold))
        .frame(width: Size.field, height: Size.field * 1.6)
        .glassEffect(.regular.interactive(), in: .capsule)
        .contentShape(.capsule)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    let step = drag.translation.height - lastScroll
                    lastScroll = drag.translation.height
                    session.scroll(Int(step * 6))
                }
                .onEnded { _ in lastScroll = 0 })
        .accessibilityLabel(Text("Cuộn"))
    }

    private var homeButton: some View {
        Button { confirmHome = true } label: {
            Image(systemName: "house.fill")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: Size.field, height: Size.field)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(Text("Trang chủ"))
    }

    // ---- connecting, over ----

    @ViewBuilder private var state: some View {
        switch session.phase {
        case .live:
            EmptyView()
        case .connecting:
            VStack(spacing: Space.m) {
                ProgressView().controlSize(.large)
                Text("Đang kết nối tới \(session.name)…")
            }
            .foregroundStyle(.white)
            .padding(Space.xl)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.card))
        case .ended, .wrongCode, .busy, .forgotten:
            VStack(spacing: Space.l) {
                Text(endedText)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                HStack(spacing: Space.m) {
                    if case .ended = session.phase {
                        Button("Kết nối lại", systemImage: "arrow.clockwise") { session.connect() }
                            .buttonStyle(.glassProminent)
                    }
                    Button("Về trang chủ", systemImage: "house") {
                        goHome()
                        dismiss()
                    }
                    .buttonStyle(.glass)
                }
                .controlSize(.large)
            }
            .padding(Space.xl)
            .frame(maxWidth: 420)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.card))
        }
    }

    private var endedText: String {
        switch session.phase {
        case .wrongCode:
            String(localized: "Mã không đúng. Xem lại mã 6 số trên màn hình máy tính.", bundle: .app)
        case .busy:
            String(localized: "Máy tính đang được một điện thoại khác điều khiển.", bundle: .app)
        case .forgotten:
            String(localized: "Máy tính đã quên điện thoại này. Quét mã QR hoặc nhập mã 6 số để lưu lại.", bundle: .app)
        case .ended(let reason) where reason == "bye":
            String(localized: "Máy tính đã ngắt kết nối.", bundle: .app)
        case .ended(let reason?):
            String(localized: "Mất kết nối với máy tính: \(reason)", bundle: .app)
        default:
            String(localized: "Mất kết nối với máy tính.", bundle: .app)
        }
    }
}

/// The app's turning: free, or held one way (the PC's screen held sideways).
enum Orientation {
    static func lock(_ mask: UIInterfaceOrientationMask) {
        AppDelegate.orientations = mask
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
            for window in scene.windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
        }
    }
}
