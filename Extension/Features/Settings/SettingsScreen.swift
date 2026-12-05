import SwiftUI

/// The account, Chat's settings, the app.
struct SettingsScreen: View {
    @Environment(AuthStore.self) private var auth
    @Environment(\.openURL) private var openURL
    @State private var confirmSignOut = false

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
                }

                Section("Chat") {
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

                Section {
                    Button("Đăng xuất", role: .destructive) { confirmSignOut = true }
                        .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Cài đặt")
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

extension Bundle {
    var version: String {
        let v = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }
}

/// The account: name, password, sign out everywhere, delete.
struct AccountScreen: View {
    @Environment(AuthStore.self) private var auth
    @State private var name = ""
    @State private var current = ""
    @State private var newPassword = ""
    @State private var deletePassword = ""
    @State private var confirmEverywhere = false
    @State private var askDelete = false
    @State private var busy = false
    @State private var error: String?
    @State private var done = 0

    var body: some View {
        Form {
            Section("Tên hiển thị") {
                TextField("Tên hiển thị", text: $name)
                    .textContentType(.name)
                    .submitLabel(.done)
                    .onSubmit(rename)
                if name != auth.user?.displayName, !name.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button("Lưu tên", action: rename).disabled(busy)
                }
            }

            Section {
                SecureField("Mật khẩu hiện tại", text: $current).textContentType(.password)
                SecureField("Mật khẩu mới (ít nhất 8 ký tự)", text: $newPassword).textContentType(.newPassword)
                Button("Đổi mật khẩu", action: changePassword)
                    .disabled(busy || current.isEmpty || newPassword.count < 8)
            } header: {
                Text("Mật khẩu")
            } footer: {
                Text("Các thiết bị khác sẽ bị đăng xuất.")
            }

            Section {
                Button("Đăng xuất mọi thiết bị") { confirmEverywhere = true }
                Button("Xoá tài khoản", role: .destructive) { askDelete = true }
            } footer: {
                Text("Xoá tài khoản sẽ ngắt mọi kênh và xoá toàn bộ hội thoại, tin nhắn, tag. Không thể hoàn tác.")
            }
        }
        .navigationTitle("Tài khoản")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { name = auth.user?.displayName ?? "" }
        .alert("Đăng xuất mọi thiết bị?", isPresented: $confirmEverywhere) {
            Button("Đăng xuất mọi thiết bị", role: .destructive) { run { try await auth.signOutEverywhere() } }
            Button("Huỷ", role: .cancel) {}
        }
        .alert("Xoá tài khoản?", isPresented: $askDelete) {
            SecureField("Mật khẩu", text: $deletePassword)
            Button("Xoá vĩnh viễn", role: .destructive) {
                let pw = deletePassword
                deletePassword = ""
                run { try await auth.deleteAccount(password: pw) }
            }
            Button("Huỷ", role: .cancel) { deletePassword = "" }
        } message: {
            Text("Nhập mật khẩu để xác nhận. Mọi dữ liệu Chat của tài khoản sẽ bị xoá.")
        }
        .errorAlert($error)
        .sensoryFeedback(.success, trigger: done)
    }

    private func rename() {
        let clean = name.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty, clean != auth.user?.displayName else { return }
        run { try await auth.rename(clean) }
    }

    private func changePassword() {
        let (a, b) = (current, newPassword)
        run {
            try await auth.changePassword(current: a, new: b)
            current = ""
            newPassword = ""
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await work()
                done += 1
            } catch {
                self.error = error.shownText
            }
        }
    }
}
