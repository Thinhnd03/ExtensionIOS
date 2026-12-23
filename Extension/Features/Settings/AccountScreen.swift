import SwiftUI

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
                // CHAT-HIDDEN: "Xoá tài khoản sẽ ngắt mọi kênh, xoá toàn bộ hội thoại, tin nhắn, tag và dữ liệu chi tiêu. …"
                Text("Xoá tài khoản sẽ xoá toàn bộ dữ liệu của tài khoản, gồm cả dữ liệu chi tiêu. Không thể hoàn tác.")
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
            // CHAT-HIDDEN: "Nhập mật khẩu để xác nhận. Mọi dữ liệu Chat và Chi tiêu của tài khoản sẽ bị xoá."
            Text("Nhập mật khẩu để xác nhận. Mọi dữ liệu của tài khoản sẽ bị xoá.")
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
