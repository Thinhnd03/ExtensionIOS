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
                VStack(spacing: 0) {
                    header
                        .padding(.horizontal, Space.l)
                        .padding(.top, Space.xxl)
                        .padding(.bottom, Space.xxl + Radius.card)
                        .frame(maxWidth: .infinity)
                        .background {
                            // the green and its icons also fill the status bar and a pull down
                            AuthPattern()
                                .padding(.top, -600)
                        }
                    form
                        .padding(.top, -Radius.card)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .background(Color(.systemGroupedBackground))
            .toolbarVisibility(.hidden, for: .navigationBar)
            .sensoryFeedback(.error, trigger: error) { _, new in new != nil }
            .sensoryFeedback(.success, trigger: done)
            .animation(.smooth, value: error)
            .onChange(of: mode) {
                error = nil
                focus = nil
            }
        }
    }

    /// The mode, the fields and the button, on a panel with rounded top corners over the green.
    private var form: some View {
        VStack(spacing: Space.xl) {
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
        .padding(.top, Space.xl)
        .padding(.bottom, Space.xxl)
        .frame(maxWidth: Width.form)
        .frame(maxWidth: .infinity)
        .background(
            Color(.systemGroupedBackground),
            in: .rect(topLeadingRadius: Radius.card, topTrailingRadius: Radius.card, style: .continuous))
    }

    /// The logo, the name and what the app does, white on the green.
    private var header: some View {
        VStack(spacing: Space.m) {
            Image("Logo")
                .resizable()
                .frame(width: Size.logo, height: Size.logo)
                .clipShape(.rect(cornerRadius: Radius.tile(Size.logo), style: .continuous))
                // a thin light edge sets the green tile off the green behind it
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.tile(Size.logo), style: .continuous)
                        .strokeBorder(.white.opacity(0.35), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.25), radius: Space.l, y: Space.s)
                .accessibilityHidden(true)
            Text("Extension")
                .font(.largeTitle.bold())
            // CHAT-HIDDEN: "Hộp thư Facebook Page, Telegram, Zalo và những tiện ích dùng mỗi ngày."
            Text("Chi tiêu cá nhân và những tiện ích dùng mỗi ngày.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: Width.form)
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

/// The green behind the sign-in header, like the website's sign-in box: line icons of what Extension does.
private struct AuthPattern: View {
    var body: some View {
        IconPattern(
            symbols: ["bubble.left", "envelope", "play", "music.note", "arrow.down.to.line", "tag", "link", "photo",
                      "heart", "star", "bell", "video", "person", "lock", "paperplane", "number"],
            fromBottom: true)
            .background(LinearGradient(colors: [Color(rgb: 0x1FA81F), Color(rgb: 0x007500)],
                                       startPoint: .top, endPoint: .bottom))
    }
}
