import SwiftUI

/// The account (or "Đăng nhập"), Chat's settings and Chi tiêu's categories (with an account), the app.
struct SettingsScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(AuthStore.self) private var auth
    @Environment(ChatStore.self) private var chat
    @Environment(\.openURL) private var openURL
    @State private var confirmSignOut = false
    @AppStorage(Notifier.offKey) private var alertsOff = false
    @AppStorage(StartPage.key) private var startPage = StartPage.tools

    var body: some View {
        NavigationStack {
            List {
                if let user = auth.user {
                    Section {
                        NavigationLink {
                            AccountScreen()
                        } label: {
                            HStack(spacing: Space.m) {
                                Avatar(name: user.displayName, url: nil, size: 56)
                                VStack(alignment: .leading, spacing: Space.xxs) {
                                    Text(user.displayName).font(.title3.weight(.semibold))
                                    Text(user.email).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, Space.xs)
                        }
                    }
                } else {
                    // no account: the free tools work; Chat and Chi tiêu need one
                    Section {
                        Button { app.router.signingIn = true } label: {
                            HStack(spacing: Space.m) {
                                Image(systemName: "person.crop.circle.fill")
                                    .font(.system(size: 56))
                                    .symbolRenderingMode(.hierarchical)
                                    .foregroundStyle(.tint)
                                VStack(alignment: .leading, spacing: Space.xxs) {
                                    Text("Đăng nhập").font(.title3.weight(.semibold))
                                    Text("Để dùng Chat và Chi tiêu cá nhân.").font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, Space.xs)
                        }
                        .tint(.primary)
                    }
                }

                if auth.user != nil {
                    Section {
                        NavigationLink(value: ChatRoute.connections) {
                            SettingRow(symbol: "link", color: .blue, title: "Kết nối kênh")
                        }
                        NavigationLink(value: ChatRoute.tags) {
                            SettingRow(symbol: "tag.fill", color: .orange, title: "Tag")
                        }
                        NavigationLink(value: ChatRoute.plan) {
                            HStack {
                                SettingRow(symbol: "creditcard.fill", color: .green, title: "Gói Chat")
                                Spacer()
                                if let user = auth.user { planText(user).foregroundStyle(.secondary) }
                            }
                        }
                        Toggle(isOn: $alertsOff) {
                            SettingRow(symbol: "bell.slash.fill", color: .red, title: "Tắt thông báo")
                        }
                    } header: {
                        Text("Chat")
                    } footer: {
                        Text("Khi bật: tin nhắn mới không báo ra ngoài app và biểu tượng app không hiện số tin chưa đọc.")
                    }

                    // the only place the categories are made or changed (the expense forms only pick one)
                    Section("Chi tiêu") {
                        NavigationLink {
                            ExpenseCategoriesScreen()
                        } label: {
                            SettingRow(symbol: "square.grid.2x2.fill", color: .pink, title: "Danh mục chi tiêu")
                        }
                    }
                }

                Section {
                    NavigationLink {
                        AppearanceScreen()
                    } label: {
                        HStack {
                            SettingRow(symbol: "paintbrush.fill", color: .indigo, title: "Giao diện")
                            Spacer()
                            Text(verbatim: AppLanguage(rawValue: AppLanguage.current.resolved)?.nativeName ?? "")
                                .foregroundStyle(.secondary)
                        }
                    }
                    NavigationLink {
                        MenuSettingsScreen()
                    } label: {
                        SettingRow(symbol: "dock.rectangle", color: .blue, title: "Menu")
                    }
                    NavigationLink {
                        FeatureLockSettingsScreen()
                    } label: {
                        SettingRow(symbol: "lock.fill", color: .teal, title: "Khoá chức năng")
                    }
                    // the page the app opens on ("Trang chủ" in Chat and Chi tiêu always goes to Tiện ích)
                    Picker(selection: $startPage) {
                        Text("Tiện ích").tag(StartPage.tools)
                        Text("Chat").tag(StartPage.chat)
                        Text("Chi tiêu cá nhân").tag(StartPage.expenses)
                        Text("Trình duyệt").tag(StartPage.browser)
                    } label: {
                        SettingRow(symbol: "house.fill", color: .gray, title: "Trang mặc định")
                    }
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        SettingRow(symbol: "bell.badge.fill", color: .red, title: "Thông báo, ảnh")
                    }
                    .tint(.primary)
                } footer: {
                    Text("Quyền gửi thông báo và lưu vào Ảnh nằm trong Cài đặt của iPhone.")
                }

                Section {
                    Link(destination: AppConfig.site.appending(path: "extension/privacy")) {
                        SettingRow(symbol: "hand.raised.fill", color: .blue, title: "Chính sách bảo mật")
                    }
                    .tint(.primary)
                    Link(destination: AppConfig.site.appending(path: "extension")) {
                        SettingRow(symbol: "safari.fill", color: .cyan, title: "Extension trên web")
                    }
                    .tint(.primary)
                    LabeledContent("Phiên bản", value: Bundle.main.version)
                }

                if auth.user != nil {
                    Section {
                        Button("Đăng xuất", role: .destructive) { confirmSignOut = true }
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle("Cài đặt")
            // Chat's alerts off: no count on the app's icon either (on again: the unread count comes back)
            .onChange(of: alertsOff) { app.notifier.setBadge(chat.unreadTotal) }
            .chatDestinations()
            // an alert in the middle of the screen (a confirmation dialog would point at the whole list, at the top)
            .alert("Đăng xuất khỏi thiết bị này?", isPresented: $confirmSignOut) {
                Button("Đăng xuất", role: .destructive) { Task { await auth.signOut() } }
                Button("Huỷ", role: .cancel) {}
            }
        }
    }

    private func planText(_ user: User) -> Text {
        if user.admin { return Text("Admin") }
        if let until = user.chatUntil, until > .now { return Text("Đến \(until.formatted(date: .numeric, time: .omitted))") }
        return Text("Chưa đăng ký")
    }
}

/// A settings row with its colored icon tile.
struct SettingRow: View {
    let symbol: String
    let color: Color
    let title: LocalizedStringKey

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(color.gradient, in: .rect(cornerRadius: Radius.tile(29), style: .continuous))
        }
    }
}
