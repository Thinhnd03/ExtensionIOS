import SwiftUI

/// Tiện ích, the app's first page: Chi tiêu cá nhân and Chat (each opens a menu of its own, and needs an account),
/// then the tools free for everyone (apps from IPA files, the computer remote, Rubik, the bank transfer QR code, the
/// TikTok and Facebook downloaders last). More will be added here, like on the web's /extension. Ứng dụng IPA is
/// pushed by value (`IPANavigation`), so the app comes back to it after an app opened full screen.
struct ToolsScreen: View {
    @Environment(AppRouter.self) private var router
    @Environment(AuthStore.self) private var auth
    @State private var ipa = IPANavigation.shared

    var body: some View {
        @Bindable var ipa = ipa
        NavigationStack(path: $ipa.path) {
            List {
                Section {
                    MenuOpener {
                        router.openExpenses(signedIn: auth.phase == .signedIn)
                    } label: {
                        ToolRow(symbol: "chart.pie.fill", color: .orange, title: "Chi tiêu cá nhân",
                                text: "Ghi tiền vào, tiền chi theo chu kỳ; xem chi mỗi ngày và theo danh mục.")
                    }
                    // CHAT-HIDDEN
                    // MenuOpener {
                    //     router.openChat(signedIn: auth.phase == .signedIn)
                    // } label: {
                    //     ToolRow(symbol: "bubble.left.and.bubble.right.fill", color: .green, title: "Chat",
                    //             text: "Tin nhắn Facebook Page, Telegram và Zalo trong một hộp thư.")
                    // }
                    NavigationLink(value: IPARoute.library) {
                        ToolRow(symbol: "square.stack.3d.up.fill", color: .teal, title: "Ứng dụng IPA",
                                text: "Cài, mở và quản lý ứng dụng từ tệp IPA.")
                    }
                    NavigationLink {
                        RemoteConnectScreen()
                    } label: {
                        ToolRow(symbol: "laptopcomputer", color: .indigo, title: "Điều khiển máy tính",
                                text: "Điện thoại làm màn hình, chuột và bàn phím cho máy tính Windows.")
                    }
                    NavigationLink {
                        RubikScreen()
                    } label: {
                        ToolRow(symbol: "square.grid.3x3.fill", color: .purple, title: "Rubik",
                                text: "Học giải Rubik theo nhiều phương pháp và bấm giờ khi giải.")
                    }
                    NavigationLink {
                        BankQRScreen()
                    } label: {
                        ToolRow(symbol: "qrcode", color: .cyan, title: "Mã QR chuyển khoản",
                                text: "Mã QR nhận tiền vào tài khoản ngân hàng, điền sẵn được số tiền và nội dung.")
                    }
                    NavigationLink {
                        DownloadScreen(platform: .tiktok)
                    } label: {
                        ToolRow(symbol: "arrow.down.to.line", color: .pink, title: "Tải video TikTok",
                                text: "Video gốc không logo, lưu vào Ảnh hoặc Tệp.")
                    }
                    NavigationLink {
                        DownloadScreen(platform: .facebook)
                    } label: {
                        ToolRow(symbol: "arrow.down.circle", color: .blue, title: "Tải video Facebook",
                                text: "Video, reel công khai từ link chia sẻ, lưu vào Ảnh hoặc Tệp.")
                    }
                }
            }
            .navigationTitle("Tiện ích")
            .ipaDestinations()
        }
    }
}

/// A row that opens a feature's own menu (not a page of this list), drawn like the rows that open a page.
private struct MenuOpener<RowLabel: View>: View {
    let action: () -> Void
    @ViewBuilder let label: RowLabel

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                label
                Spacer(minLength: Space.s)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .foregroundStyle(.primary)
            .contentShape(.rect)
        }
    }
}

/// A tool in the list, with its icon tile like Settings.
struct ToolRow: View {
    let symbol: String
    let color: Color
    let title: LocalizedStringKey
    let text: LocalizedStringKey

    var body: some View {
        HStack(spacing: Space.m) {
            IconTile(symbol: symbol, color: color)
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(title).font(.body.weight(.semibold))
                Text(text).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, Space.xs)
    }
}
