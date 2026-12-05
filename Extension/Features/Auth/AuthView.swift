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
        .frame(maxWidth: 480)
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
                .frame(width: 84, height: 84)
                .clipShape(.rect(cornerRadius: Radius.tile(84), style: .continuous))
                // a thin light edge sets the green tile off the green behind it
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.tile(84), style: .continuous)
                        .strokeBorder(.white.opacity(0.35), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.25), radius: Space.l, y: Space.s)
                .accessibilityHidden(true)
            Text("Extension")
                .font(.largeTitle.bold())
            Text("Hộp thư Facebook Page, Telegram, Zalo và các tiện ích nhỏ.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: 480)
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

/// The green behind the sign-in header, like the website's sign-in box: line icons of what Extension does (chat,
/// mail, video, music, download...), one per cell of a grid, moved inside its cell, turned and sized at random. The
/// random numbers come from a fixed seed: the same picture every time.
private struct AuthPattern: View {
    private static let symbols = [
        "bubble.left", "envelope", "play", "music.note", "arrow.down.to.line", "tag", "link", "photo", "heart",
        "star", "bell", "video", "person", "lock", "paperplane", "number",
    ]
    /// Icons per row; the rows follow from the height.
    private static let columns = 5

    var body: some View {
        GeometryReader { geo in
            let cell = geo.size.width / CGFloat(Self.columns)
            let rows = max(1, Int((geo.size.height / cell).rounded(.up)))
            ZStack(alignment: .topLeading) {
                ForEach(Self.place(rows: rows)) { p in
                    Image(systemName: p.symbol)
                        .font(.system(size: p.size * cell, weight: .regular))
                        .foregroundStyle(.white.opacity(p.opacity))
                        .rotationEffect(.degrees(p.rotation))
                        .position(x: p.x * cell, y: geo.size.height - p.y * cell)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .background(LinearGradient(colors: [Self.top, Self.bottom], startPoint: .top, endPoint: .bottom))
        .clipped()
        .accessibilityHidden(true)
    }

    /// The app icon's greens.
    private static let top = Color(red: 0x1F / 255, green: 0xA8 / 255, blue: 0x1F / 255)
    private static let bottom = Color(red: 0, green: 0x75 / 255, blue: 0)

    private struct Placed: Identifiable {
        let id: Int
        let symbol: String
        /// The center, in cells: x from the left, y from the bottom.
        let x: CGFloat
        let y: CGFloat
        /// The icon's size, as a part of a cell.
        let size: CGFloat
        let rotation: Double
        let opacity: Double
    }

    /// Counted from the bottom row up, so the icons nearest the form stay the same whatever the height.
    private static func place(rows: Int) -> [Placed] {
        var random = Seeded(seed: 20261202)
        var out: [Placed] = []
        var k = Int(random.next() * Double(symbols.count))
        for r in 0..<rows {
            for c in 0..<columns {
                k = (k + 1 + Int(random.next() * 3)) % symbols.count
                out.append(Placed(
                    id: r * columns + c,
                    symbol: symbols[k],
                    x: CGFloat(c) + 0.5 + CGFloat(random.next() - 0.5) * 0.5,
                    y: CGFloat(r) + 0.5 + CGFloat(random.next() - 0.5) * 0.5,
                    size: 0.26 + CGFloat(random.next()) * 0.18,
                    rotation: (random.next() - 0.5) * 70,
                    opacity: 0.12 + random.next() * 0.2))
            }
        }
        return out
    }
}

/// A small random generator from a seed (mulberry32, as the website's): the same numbers every time.
private struct Seeded {
    private var state: UInt32

    init(seed: UInt32) { state = seed }

    /// 0 ..< 1
    mutating func next() -> Double {
        state = state &+ 0x6D2B_79F5
        var t = state
        t = (t ^ (t >> 15)) &* (t | 1)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
        return Double(t ^ (t >> 14)) / 4_294_967_296
    }
}
