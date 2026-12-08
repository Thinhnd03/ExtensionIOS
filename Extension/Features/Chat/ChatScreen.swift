import SwiftUI

/// Chat as an app of its own: its inbox (no menu bar; a round "Trang chủ" button floats in the inbox's corner).
/// Without an account: the sign-in, with a way back to Tiện ích. Locked in Cài đặt → Khoá chức năng: Face ID first.
struct ChatScreen: View {
    @Environment(AuthStore.self) private var auth

    var body: some View {
        if auth.phase == .signedIn {
            FeatureLockGate(feature: .chat) { InboxScreen() }
        } else {
            SignInPrompt(
                title: "Chat", symbol: "bubble.left.and.bubble.right",
                text: String(localized: "Đăng nhập để gộp tin nhắn Facebook Page, Telegram và Zalo vào một hộp thư.", bundle: .app),
                showsHome: true)
        }
    }
}

/// "Trang chủ" of Chat: a round glass button. A tap asks first (it is easy to touch by mistake); held for half a
/// second it gives a tap of the phone and leaves at once.
struct ChatHomeButton: View {
    let ask: () -> Void
    let leave: () -> Void

    var body: some View {
        Image(systemName: "house.fill")
            .font(.title3.weight(.semibold))
            .foregroundStyle(.primary)
            .frame(width: Size.field, height: Size.field)
            .glassEffect(.regular.interactive(), in: .circle)
            .contentShape(.circle)
            .onTapGesture(perform: ask)
            .onLongPressGesture(minimumDuration: 0.5) {
                Haptics.leave()
                leave()
            }
            .accessibilityElement()
            .accessibilityLabel(Text("Trang chủ"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { ask() }
    }
}
