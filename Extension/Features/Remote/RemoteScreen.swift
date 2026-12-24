import SwiftUI
import UIKit

/// Controlling the PC: its screen held sideways and fixed (the iPhone's notch on the left, so nothing on the right is
/// hidden), the picture in the PC's own shape, as tall as the phone and in the middle; in the black band on the
/// right, the left and right buttons, the wheel and the keyboard (over the picture's edge when the band is narrow);
/// "Trang chủ" in the band on the left, level with the lock on the right (the two bands are as wide), after a
/// question (or, with several saved PCs, another PC). The screen stays on. While the connection is made again, a small
/// line says so at the top and everything stays in place.
struct RemoteScreen: View {
    let session: RemoteSession
    /// Other saved PCs: "Đổi máy tính" goes back to the list.
    let canSwitch: Bool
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
            if canSwitch {
                Button("Đổi máy tính") {
                    session.stop()
                    dismiss()
                }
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
        .disabled(!session.isLive)
        .opacity(session.isLive ? 1 : 0.4)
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

    // ---- connecting, stopped ----

    @ViewBuilder private var state: some View {
        switch session.phase {
        case .live:
            EmptyView()
        case .connecting, .searching, .reconnecting:
            // small, at the top: the picture and the controls stay as they are
            VStack(spacing: Space.xs) {
                HStack(spacing: Space.s) {
                    ProgressView()
                        .tint(.white)
                    Text(waitingText)
                }
                .font(.subheadline.weight(.semibold))
                if let hint = session.hint {
                    Text(hintText(hint))
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: Width.message)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.s)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.control))
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, Space.l)
        case .stopped(let stop):
            VStack(spacing: Space.l) {
                Text(stoppedText(stop))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                HStack(spacing: Space.m) {
                    if stop.canRetry {
                        Button("Kết nối lại", systemImage: "arrow.clockwise") { session.retryNow() }
                            .buttonStyle(.glassProminent)
                    } else {
                        // back to the list, where the QR code is scanned again
                        Button("Quét lại mã QR", systemImage: "qrcode.viewfinder") { dismiss() }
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
            .frame(maxWidth: Width.message)
            .glassEffect(.regular, in: .rect(cornerRadius: Radius.card))
        }
    }

    private func hintText(_ hint: RemoteSession.Hint) -> String {
        switch hint {
        case .offline:
            String(localized: "Không thấy máy tính. Hãy kiểm tra máy tính đang bật, có mạng và đang mở Extension Remote.", bundle: .app)
        case .relayBusy:
            String(localized: "Kết nối qua Internet đang tạm quá tải, hãy thử lại sau. Cùng Wi-Fi với máy tính vẫn dùng được.", bundle: .app)
        case .onlyNear:
            String(localized: "Đang khác mạng? Hãy cập nhật Extension Remote trên máy tính rồi kết nối một lần khi cùng Wi-Fi.", bundle: .app)
        }
    }

    private var waitingText: String {
        switch session.phase {
        case .reconnecting: String(localized: "Đang kết nối lại…", bundle: .app)
        case .searching: String(localized: "Đang tìm \(session.name)…", bundle: .app)
        default: String(localized: "Đang kết nối tới \(session.name)…", bundle: .app)
        }
    }

    private func stoppedText(_ stop: RemoteSession.Stop) -> String {
        switch stop {
        case .byUser:
            String(localized: "Đã ngắt kết nối.", bundle: .app)
        case .pcDisconnected:
            String(localized: "Máy tính đã ngắt kết nối.", bundle: .app)
        case .replaced:
            String(localized: "Một kết nối khác vừa điều khiển máy tính này.", bundle: .app)
        case .forgotten:
            String(localized: "Máy tính đã quên iPhone này. Quét lại mã QR trên máy tính để ghép đôi.", bundle: .app)
        case .qrExpired:
            String(localized: "Mã QR đã đổi. Quét mã QR đang hiện trên máy tính.", bundle: .app)
        case .unsupported:
            String(localized: "Phiên bản trên máy tính và iPhone không khớp. Hãy cập nhật cả hai ứng dụng.", bundle: .app)
        case .localNetworkDenied:
            String(localized: "Extension chưa được phép dùng mạng cục bộ: Cài đặt → Extension → bật Mạng cục bộ.", bundle: .app)
        }
    }
}

private extension RemoteSession.Stop {
    /// Worth trying again from here (the others need the QR code, an update, or nothing).
    var canRetry: Bool {
        switch self {
        case .byUser, .pcDisconnected, .replaced, .localNetworkDenied: true
        case .forgotten, .qrExpired, .unsupported: false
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
