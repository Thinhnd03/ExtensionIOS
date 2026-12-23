import SwiftUI

/// The code, who receives and how much, and its buttons: the picture to share or save, the account's number to copy.
struct BankQRCard: View {
    let account: ReceivingAccount
    /// What the code holds besides the account.
    let details: TransferDetails
    /// Not what is typed any more: faded, its picture can be neither shared nor saved.
    let isOld: Bool
    /// "Bấm Tạo QR…" over the faded code (not when there is nothing to make either).
    let showsHint: Bool
    @Environment(\.locale) private var locale
    @State private var code: UIImage?
    /// The picture's file, made after the code is on screen: it takes longer.
    @State private var picture: URL?
    @State private var copied = false
    @State private var saved = false
    @State private var savedCount = 0
    @State private var error: String?

    /// What the picture is made from: anything of it changed, another picture.
    private nonisolated struct Source: Equatable, Sendable {
        var account: ReceivingAccount
        var details: TransferDetails
        var locale: Locale
    }

    private var source: Source { Source(account: account, details: details, locale: locale) }

    var body: some View {
        VStack(spacing: Space.l) {
            codeSquare
            facts
            buttons
        }
        .frame(maxWidth: .infinity)
        .onChange(of: source, initial: true) {
            code = BankQRPicture.code(account, details)
            picture = nil // the one before is of other values
            saved = false
        }
        .task(id: source) {
            if let code, picture == nil { picture = BankQRPicture.file(code, account, details, locale) }
        }
        .sensoryFeedback(.success, trigger: savedCount)
        .errorAlert($error)
    }

    /// Black on white in dark mode too, or scanners miss it.
    private var codeSquare: some View {
        Color.white
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let code {
                    Image(uiImage: code)
                        .interpolation(.none)
                        .resizable()
                        .opacity(isOld ? 0.06 : 1)
                        .accessibilityLabel(Text("Mã QR chuyển khoản"))
                }
            }
            .overlay {
                if showsHint {
                    Text("Bấm Tạo QR để lấy mã mới")
                        .font(.headline)
                        .foregroundStyle(.black)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: Size.qr)
            .padding(Space.s)
            .background(.white, in: Self.edge)
            // its edge shown: on the white card of the light theme, the room around the code would look uneven
            .overlay { Self.edge.strokeBorder(Color(.separator)) }
    }

    private static let edge = RoundedRectangle(
        cornerRadius: Radius.inner(Radius.card, padding: Space.row), style: .continuous)

    private var facts: some View {
        VStack(spacing: Space.xs) {
            Button(action: copy) {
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
            if let amount = details.amount {
                Text(verbatim: Money.text(amount, locale))
                    .font(.title3.bold().monospacedDigit())
                    .foregroundStyle(.tint)
            } else {
                Text("Người chuyển tự nhập số tiền").foregroundStyle(.secondary)
            }
            if !details.note.isEmpty { Text(verbatim: details.note) }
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
        .allowsHitTesting(picture != nil) // while it is made, for a moment: not greyed, that would blink
    }

    @ViewBuilder private var shareButton: some View {
        if let picture {
            ShareLink(item: picture) { buttonLabel("Chia sẻ ảnh", "square.and.arrow.up") }
                .buttonStyle(.glassProminent)
        } else {
            // the same button while the picture is being made: nothing moves when it is there
            Button {} label: { buttonLabel("Chia sẻ ảnh", "square.and.arrow.up") }
                .buttonStyle(.glassProminent)
        }
    }

    private var saveButton: some View {
        Button(action: save) {
            buttonLabel(saved ? "Đã lưu" : "Lưu ảnh", saved ? "checkmark" : "square.and.arrow.down")
        }
        .buttonStyle(.glass)
        .disabled(saved)
    }

    private func buttonLabel(_ title: LocalizedStringKey, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .lineLimit(1)
            .frame(maxWidth: .infinity)
    }

    private func copy() {
        UIPasteboard.general.string = account.number
        withAnimation { copied = true }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation { copied = false }
        }
    }

    private func save() {
        guard let picture else { return }
        Task {
            if await PhotoSaver.saveImage(at: picture) {
                saved = true
                savedCount += 1
            } else {
                error = String(
                    localized: "Không lưu được vào Ảnh. Hãy cho phép ứng dụng thêm ảnh trong Cài đặt.", bundle: .app)
            }
        }
    }
}
