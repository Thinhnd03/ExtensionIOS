import SwiftUI

/// Telegram sign-in: the phone number, the code Telegram sends to the account's apps, then the 2-step password.
struct TelegramConnectSheet: View {
    private enum Step { case phone, code, password }

    @Environment(ChatStore.self) private var chat
    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.phone
    @State private var phone = ""
    @State private var code = ""
    @State private var password = ""
    @State private var loginId: String?
    @State private var busy = false
    @State private var error: String?
    @State private var done = 0
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    switch step {
                    case .phone:
                        TextField("Số điện thoại", text: $phone)
                            .keyboardType(.phonePad)
                            .textContentType(.telephoneNumber)
                            .focused($focused)
                    case .code:
                        TextField("Mã đăng nhập", text: $code)
                            .keyboardType(.numberPad)
                            .textContentType(.oneTimeCode)
                            .focused($focused)
                    case .password:
                        SecureField("Mật khẩu 2 lớp", text: $password)
                            .textContentType(.password)
                            .focused($focused)
                    }
                } footer: {
                    switch step {
                    case .phone: Text("Ví dụ 0912 345 678 hoặc +84 912 345 678. Telegram sẽ gửi mã vào ứng dụng Telegram của tài khoản này.")
                    case .code: Text("Mở Telegram trên máy đang đăng nhập tài khoản này để xem mã (tin từ Telegram).")
                    case .password: Text("Tài khoản có bật xác minh 2 bước: nhập mật khẩu đó.")
                    }
                }

                if let error {
                    Section { Label(error, systemImage: "exclamationmark.circle.fill").foregroundStyle(.red) }
                }
            }
            .navigationTitle("Kết nối Telegram")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ", role: .cancel) { cancel() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if busy {
                        ProgressView()
                    } else {
                        Button(step == .password ? "Kết nối" : "Tiếp", action: next).disabled(!ready)
                    }
                }
            }
            .onAppear { focused = true }
            .sensoryFeedback(.success, trigger: done)
            .sensoryFeedback(.error, trigger: error) { _, new in new != nil }
            .animation(.smooth, value: step)
        }
        .interactiveDismissDisabled(loginId != nil)
    }

    private var ready: Bool {
        switch step {
        case .phone: phone.filter(\.isNumber).count >= 8
        case .code: !code.trimmingCharacters(in: .whitespaces).isEmpty
        case .password: !password.isEmpty
        }
    }

    private func next() {
        struct Started: Decodable { var loginId: String }
        struct Coded: Decodable { var needPassword: Bool?; var channel: Channel? }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                switch step {
                case .phone:
                    let s: Started = try await chat.api.send("POST", "chat/telegram/start", json: ["phone": phone])
                    loginId = s.loginId
                    step = .code
                case .code:
                    let r: Coded = try await chat.api.send(
                        "POST", "chat/telegram/code", json: ["loginId": loginId ?? "", "code": code.filter(\.isNumber)])
                    if let ch = r.channel { finish(ch) } else { step = .password }
                case .password:
                    let r: Coded = try await chat.api.send(
                        "POST", "chat/telegram/password", json: ["loginId": loginId ?? "", "password": password])
                    if let ch = r.channel { finish(ch) }
                }
                focused = true
            } catch {
                self.error = error.shownText
                if let e = error as? APIError, e.code == "TG_LOGIN_EXPIRED" {
                    step = .phone
                    loginId = nil
                }
            }
        }
    }

    private func finish(_ ch: Channel) {
        loginId = nil
        chat.upsert(ch)
        done += 1
        Task { await chat.loadConversations() }
        dismiss()
    }

    private func cancel() {
        if let loginId {
            let api = chat.api
            Task { let _: Empty? = try? await api.send("POST", "chat/telegram/cancel", json: ["loginId": loginId]) }
        }
        dismiss()
    }
}
