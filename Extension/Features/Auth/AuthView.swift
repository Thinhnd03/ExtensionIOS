import SwiftUI

/// Sign in or create an account (the same accounts as thinhnd.id.vn/extension).
struct AuthView: View {
    private enum Mode: Hashable { case signIn, register }
    private enum Field: Hashable { case name, email, password, confirm }

    @Environment(AuthStore.self) private var auth
    @State private var mode = Mode.signIn
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var busy = false
    @State private var error: String?
    @State private var done = 0
    @FocusState private var focus: Field?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Space.xl) {
                    header

                    Picker("Chế độ", selection: $mode.animation(.smooth)) {
                        Text("Đăng nhập").tag(Mode.signIn)
                        Text("Tạo tài khoản").tag(Mode.register)
                    }
                    .pickerStyle(.segmented)

                    fields

                    if let error {
                        Label(error, systemImage: "exclamationmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    Button(action: submit) {
                        Group {
                            if busy {
                                ProgressView()
                            } else {
                                Text(mode == .signIn ? LocalizedStringKey("Đăng nhập") : LocalizedStringKey("Tạo tài khoản"))
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .disabled(busy || !ready)

                    Text("Dùng chung tài khoản với Extension trên thinhnd.id.vn.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.xxl)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .background(Color(.systemGroupedBackground))
            .sensoryFeedback(.error, trigger: error) { _, new in new != nil }
            .sensoryFeedback(.success, trigger: done)
            .animation(.smooth, value: error)
            .onChange(of: mode) {
                error = nil
                focus = nil
            }
        }
    }

    private var header: some View {
        VStack(spacing: Space.m) {
            Image("Logo")
                .resizable()
                .frame(width: 84, height: 84)
                .clipShape(.rect(cornerRadius: Radius.tile(84), style: .continuous))
                .shadow(color: .accentColor.opacity(0.3), radius: Space.l, y: Space.s)
                .accessibilityHidden(true)
            Text("Extension")
                .font(.largeTitle.bold())
            Text("Hộp thư Facebook Page, Telegram, Zalo và các tiện ích nhỏ.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, Space.m)
    }

    private var fields: some View {
        VStack(spacing: 0) {
            if mode == .register {
                field {
                    TextField("Tên hiển thị", text: $name)
                        .textContentType(.name)
                        .focused($focus, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focus = .email }
                }
                Divider().padding(.leading, Space.l)
            }
            field {
                TextField("Email", text: $email)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .email)
                    .submitLabel(.next)
                    .onSubmit { focus = .password }
            }
            Divider().padding(.leading, Space.l)
            field {
                SecureField(
                    mode == .register ? LocalizedStringKey("Mật khẩu (ít nhất 8 ký tự)") : LocalizedStringKey("Mật khẩu"),
                    text: $password)
                    .textContentType(mode == .register ? .newPassword : .password)
                    .focused($focus, equals: .password)
                    .submitLabel(mode == .register ? .next : .go)
                    .onSubmit {
                        if mode == .register { focus = .confirm } else { submit() }
                    }
            }
            if mode == .register {
                Divider().padding(.leading, Space.l)
                field {
                    SecureField("Nhập lại mật khẩu", text: $confirm)
                        .textContentType(.newPassword)
                        .focused($focus, equals: .confirm)
                        .submitLabel(.go)
                        .onSubmit(submit)
                }
            }
        }
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: Radius.card, style: .continuous))
    }

    private func field(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .padding(.horizontal, Space.l)
            .frame(minHeight: Size.field)
    }

    private var ready: Bool {
        let base = !email.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty
        return mode == .signIn ? base : base && !name.trimmingCharacters(in: .whitespaces).isEmpty && !confirm.isEmpty
    }

    private func submit() {
        guard ready, !busy else { return }
        if mode == .register, password != confirm {
            error = APIError.text(for: "PASSWORD_MISMATCH")
            return
        }
        focus = nil
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                let mail = email.trimmingCharacters(in: .whitespaces)
                if mode == .signIn {
                    try await auth.signIn(email: mail, password: password)
                } else {
                    try await auth.register(name: name, email: mail, password: password)
                }
                done += 1
            } catch {
                if !error.isCancellation { self.error = error.shownText }
            }
        }
    }
}
