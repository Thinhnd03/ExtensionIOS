import SwiftUI

/// Tiện ích, the app's first page: Chat and Chi tiêu cá nhân (each opens a menu of its own, and needs an account),
/// then the tools free for everyone (Rubik, TikTok, Facebook videos). More will be added here, like on the web's /extension.
struct ToolsScreen: View {
    @Environment(AppRouter.self) private var router
    @Environment(AuthStore.self) private var auth

    var body: some View {
        NavigationStack {
            List {
                Section {
                    MenuOpener {
                        router.openChat(signedIn: auth.phase == .signedIn)
                    } label: {
                        ToolRow(symbol: "bubble.left.and.bubble.right.fill", color: .green, title: "Chat",
                                text: "Tin nhắn Facebook Page, Telegram và Zalo trong một hộp thư.")
                    }
                    MenuOpener {
                        router.openExpenses(signedIn: auth.phase == .signedIn)
                    } label: {
                        ToolRow(symbol: "chart.pie.fill", color: .orange, title: "Chi tiêu cá nhân",
                                text: "Ghi tiền vào, tiền chi theo chu kỳ; xem chi mỗi ngày và theo danh mục.")
                    }
                    NavigationLink {
                        RubikScreen()
                    } label: {
                        ToolRow(symbol: "square.grid.3x3.fill", color: .purple, title: "Rubik",
                                text: "Học giải Rubik theo nhiều phương pháp và bấm giờ khi giải.")
                    }
                    NavigationLink {
                        RemoteConnectScreen()
                    } label: {
                        ToolRow(symbol: "laptopcomputer", color: .indigo, title: "Điều khiển máy tính",
                                text: "Điện thoại làm chuột và bàn phím cho laptop Windows cùng Wi-Fi.")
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
                } footer: {
                    Text("Các tiện ích mới sẽ được thêm vào đây.")
                }
            }
            .navigationTitle("Tiện ích")
        }
    }
}

/// A row that opens a feature's own menu (not a page of this list), drawn like the rows that open a page.
private struct MenuOpener<RowLabel: View>: View {
    let action: () -> Void
    @ViewBuilder let label: RowLabel

    var body: some View {
        Button(action: action) {
            HStack {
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
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(color.gradient, in: .rect(cornerRadius: Radius.tile(34), style: .continuous))
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(title).font(.body.weight(.semibold))
                Text(text).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, Space.xs)
    }
}
