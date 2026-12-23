import SwiftUI

/// "Mã QR chuyển khoản": the QR code of one bank account, set once. It opens on the code with no amount and no note
/// (the one who pays types them); an amount, a note or both make another one with "Tạo QR". While what is typed is not
/// what the code holds, the code is faded and its picture can be neither shared nor saved: nobody scans the amount
/// before.
struct BankQRScreen: View {
    /// On the menu by itself (Cài đặt → Menu): a large title and the tab bar stays.
    var asTab = false
    @Environment(\.locale) private var locale
    @AppStorage(ReceivingAccount.key) private var stored = ""
    @State private var amount: Int?
    @State private var note = ""
    /// What "Tạo QR" last made.
    @State private var made = TransferDetails()
    @State private var picture: BankQRPicture?
    @State private var settingUp = false
    @State private var copied = false
    @State private var saved = false
    @State private var madeCount = 0
    @State private var savedCount = 0
    @State private var error: String?

    /// What the picture is made from: anything of it changed, another picture.
    private nonisolated struct Source: Equatable, Sendable {
        var account: ReceivingAccount?
        var details: TransferDetails
        var locale: Locale
    }

    private static let top = "code"

    private var account: ReceivingAccount? { ReceivingAccount(stored: stored) }
    private var isEmpty: Bool { (amount ?? 0) == 0 && note.trimmingCharacters(in: .whitespaces).isEmpty }
    private var wanted: TransferDetails {
        TransferDetails(amount: (amount ?? 0) > 0 ? amount : nil, note: TransferCode.note(note))
    }
    /// What the code on screen holds: nothing typed is the default code.
    private var shown: TransferDetails { isEmpty ? TransferDetails() : made }
    private var isOld: Bool { wanted != shown }
    private var tooMuch: Bool { (amount ?? 0) >= TransferCode.limit }

    var body: some View {
        Group {
            if let account {
                form(account)
            } else {
                EmptyState(
                    title: "Chưa có tài khoản nhận tiền", symbol: "qrcode",
                    text: String(
                        localized: "Nhập tài khoản một lần, mã QR luôn có sẵn mỗi khi bạn mở màn này.", bundle: .app),
                    action: EmptyAction(title: "Thiết lập tài khoản", symbol: "plus") { settingUp = true })
            }
        }
        .navigationTitle("Mã QR chuyển khoản")
        .navigationBarTitleDisplayMode(asTab ? .large : .inline)
        .toolbar {
            if account != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { settingUp = true } label: { Label("Cài đặt tài khoản", systemImage: "gearshape") }
                }
            }
        }
        .sheet(isPresented: $settingUp) {
            BankAccountSheet(account: account) { stored = $0?.stored ?? "" }
        }
        .onChange(of: Source(account: account, details: shown, locale: locale), initial: true) { _, now in
            picture = now.account.flatMap { BankQRPicture(account: $0, details: now.details, locale: now.locale) }
            saved = false
        }
        .sensoryFeedback(.selection, trigger: madeCount)
        .sensoryFeedback(.success, trigger: savedCount)
        .errorAlert($error)
    }

    private func form(_ account: ReceivingAccount) -> some View {
        ScrollViewReader { scroller in
            Form {
                Section {
                    VStack(spacing: Space.l) {
                        code(account)
                        facts(account)
                        buttons
                    }
                    .frame(maxWidth: .infinity)
                    .cardInsets()
                    .id(Self.top)
                }
                Section {
                    AmountField(amount: $amount)
                } header: {
                    Text("Số tiền")
                } footer: {
                    if tooMuch {
                        Text("Mỗi lần chuyển nhanh phải dưới 500 triệu đồng.").foregroundStyle(.red)
                    } else {
                        Text("Để trống thì người chuyển tự nhập.")
                    }
                }
                Section {
                    TextField("Ví dụ: Tien an trua", text: $note)
                        .submitLabel(.done)
                        .onSubmit { create(scroller) }
                } header: {
                    Text("Nội dung")
                } footer: {
                    noteHelp
                }
                Section {
                    VStack(spacing: Space.m) {
                        Button { create(scroller) } label: {
                            Text("Tạo QR").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .disabled(!isOld || tooMuch)
                        if !isEmpty {
                            Button { reset(scroller) } label: {
                                Text("Về mã mặc định").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.glass)
                        }
                    }
                    .font(.body.weight(.semibold))
                    .controlSize(.large)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    /// Black on white in dark mode too, or scanners miss it.
    private func code(_ account: ReceivingAccount) -> some View {
        ZStack {
            if let picture {
                Image(uiImage: picture.code)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .opacity(isOld ? 0.06 : 1)
                    .accessibilityLabel(Text("Mã QR chuyển khoản"))
            }
            if isOld {
                Text("Bấm Tạo QR để lấy mã mới")
                    .font(.headline)
                    .foregroundStyle(.black)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(width: Size.qr, height: Size.qr)
        .padding(Space.s)
        .background(.white, in: Self.edge)
        // its edge shown: on the white card of the light theme, the room around the code would look uneven
        .overlay { Self.edge.strokeBorder(Color(.separator)) }
    }

    private static let edge = RoundedRectangle(
        cornerRadius: Radius.inner(Radius.card, padding: Space.row), style: .continuous)

    private func facts(_ account: ReceivingAccount) -> some View {
        VStack(spacing: Space.xs) {
            Button { copy(account.number) } label: {
                HStack(spacing: Space.s) {
                    Text(verbatim: account.number).font(.title3.bold().monospacedDigit())
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.subheadline)
                        .foregroundStyle(.tint)
                        .contentTransition(.symbolEffect(.replace))
                }
                .foregroundStyle(Color.primary)
                .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityHint(Text("Sao chép số tài khoản"))
            Text(verbatim: account.bank?.name ?? "")
            if !account.holder.isEmpty { Text(verbatim: account.holder) }
            if let amount = shown.amount {
                Text(verbatim: Money.text(amount, locale))
                    .font(.title3.bold().monospacedDigit())
                    .foregroundStyle(.tint)
            } else {
                Text("Người chuyển tự nhập số tiền").foregroundStyle(.secondary)
            }
            if !shown.note.isEmpty { Text(verbatim: shown.note) }
        }
        .font(.subheadline)
        .multilineTextAlignment(.center)
    }

    /// Side by side, or one under the other where the words do not fit.
    private var buttons: some View {
        GlassEffectContainer(spacing: Space.m) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.m) { shareButton; saveButton }
                VStack(spacing: Space.m) { shareButton; saveButton }
            }
        }
        .controlSize(.large)
        .disabled(isOld)
    }

    @ViewBuilder private var shareButton: some View {
        if let file = picture?.file {
            ShareLink(item: file) {
                Label("Chia sẻ ảnh", systemImage: "square.and.arrow.up")
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
        }
    }

    private var saveButton: some View {
        Button(action: save) {
            Label(saved ? "Đã lưu" : "Lưu ảnh", systemImage: saved ? "checkmark" : "square.and.arrow.down")
                .lineLimit(1)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .disabled(saved || picture == nil)
    }

    @ViewBuilder private var noteHelp: some View {
        if wanted.note.isEmpty, !note.trimmingCharacters(in: .whitespaces).isEmpty {
            Text("Nội dung chỉ dùng được chữ cái không dấu và số.").foregroundStyle(.red)
        } else if !wanted.note.isEmpty, wanted.note != note.trimmingCharacters(in: .whitespaces) {
            Text("Trong mã: \(wanted.note)")
        } else {
            Text("Không bắt buộc. Tối đa \(TransferCode.noteMax) ký tự, tự bỏ dấu.")
        }
    }

    // ---- actions ----

    private func create(_ scroller: ScrollViewProxy) {
        guard isOld, !tooMuch else { return }
        made = wanted
        madeCount += 1
        showCode(scroller)
    }

    private func reset(_ scroller: ScrollViewProxy) {
        amount = nil
        note = ""
        made = TransferDetails()
        showCode(scroller)
    }

    /// The keyboard away, the code in view.
    private func showCode(_ scroller: ScrollViewProxy) {
        _ = UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        withAnimation(.smooth) { scroller.scrollTo(Self.top, anchor: .top) }
    }

    private func copy(_ number: String) {
        UIPasteboard.general.string = number
        withAnimation { copied = true }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation { copied = false }
        }
    }

    private func save() {
        guard let png = picture?.png else { return }
        Task {
            if await PhotoSaver.saveImage(png) {
                saved = true
                savedCount += 1
            } else {
                error = String(
                    localized: "Không lưu được vào Ảnh. Hãy cho phép ứng dụng thêm ảnh trong Cài đặt.", bundle: .app)
            }
        }
    }
}
