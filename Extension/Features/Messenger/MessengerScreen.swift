import SwiftUI
import WebKit

/// The Messenger tab: Facebook's Messenger web app (personal accounts), signed in on this iPhone. Its own top bar
/// keeps to back, reload and the menu; the rest is Facebook's.
struct MessengerScreen: View {
    @Environment(MessengerWeb.self) private var messenger
    @State private var confirmSignOut = false

    var body: some View {
        NavigationStack {
            MessengerView(webView: messenger.webView)
                .overlay {
                    if messenger.failed {
                        EmptyState(
                            title: "Chưa mở được Messenger",
                            symbol: "wifi.exclamationmark",
                            text: String(localized: "Kiểm tra kết nối mạng rồi thử lại.", bundle: .app),
                            action: EmptyAction(title: "Thử lại", symbol: "arrow.clockwise") { messenger.reload() })
                            .background(Color(.systemBackground))
                    }
                }
                .navigationTitle("Messenger")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if messenger.canGoBack {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Quay lại", systemImage: "chevron.backward") { messenger.goBack() }
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button("Tải lại", systemImage: "arrow.clockwise") { messenger.reload() }
                            Button("Về danh sách chat", systemImage: "house") { messenger.goHome() }
                            Button("Đăng xuất Messenger", systemImage: "rectangle.portrait.and.arrow.right",
                                   role: .destructive) { confirmSignOut = true }
                        } label: {
                            Label("Tuỳ chọn", systemImage: "ellipsis")
                        }
                    }
                }
                .alert("Đăng xuất Messenger khỏi iPhone này?", isPresented: $confirmSignOut) {
                    Button("Đăng xuất", role: .destructive) { Task { await messenger.signOut() } }
                    Button("Huỷ", role: .cancel) {}
                } message: {
                    Text("Tài khoản Extension vẫn đăng nhập; chỉ Facebook / Messenger bị đăng xuất.")
                }
        }
        .onAppear { messenger.open() }
    }
}

/// The one web view of `MessengerWeb`, placed on screen.
private struct MessengerView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ view: WKWebView, context: Context) {}
}
