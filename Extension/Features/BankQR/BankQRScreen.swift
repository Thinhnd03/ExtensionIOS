import SwiftUI

/// "Mã QR chuyển khoản": the QR code of one bank account, set once. It opens on the code with no amount and no note
/// (the one who pays types them); an amount, a note or both make another one with "Tạo QR". While what is typed is not
/// what the code holds, the code is faded and its picture can be neither shared nor saved: nobody scans the amount
/// before.
struct BankQRScreen: View {
    /// On the menu by itself (Cài đặt → Menu): a large title and the tab bar stays.
    var asTab = false
    @AppStorage(ReceivingAccount.key) private var stored = ""
    @State private var amount: Int?
    @State private var note = ""
    /// What "Tạo QR" last made.
    @State private var made = TransferDetails()
    @State private var madeCount = 0
    @State private var settingUp = false

    private var typedNote: String { note.trimmingCharacters(in: .whitespaces) }
    private var isEmpty: Bool { (amount ?? 0) == 0 && typedNote.isEmpty }
    private var wanted: TransferDetails {
        TransferDetails(amount: amount == 0 ? nil : amount, note: TransferCode.note(note))
    }
    /// What the code on screen holds: nothing typed is the default code.
    private var shown: TransferDetails { isEmpty ? TransferDetails() : made }
    private var tooMuch: Bool { (amount ?? 0) >= TransferCode.limit }
    private var canCreate: Bool { wanted != shown && !tooMuch }

    var body: some View {
        let account = ReceivingAccount(stored: stored)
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
            ReceivingAccountSheet(account: account) { stored = $0?.stored ?? "" }
        }
        .sensoryFeedback(.selection, trigger: madeCount)
    }

    private static let top = "code"

    private func form(_ account: ReceivingAccount) -> some View {
        ScrollViewReader { scroller in
            Form {
                Section {
                    BankQRCard(account: account, details: shown, isOld: wanted != shown, showsHint: canCreate)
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
                    buttons(scroller)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    @ViewBuilder private var noteHelp: some View {
        if wanted.note.isEmpty, !typedNote.isEmpty {
            Text("Nội dung chỉ dùng được chữ cái không dấu và số.").foregroundStyle(.red)
        } else if wanted.note != typedNote {
            Text("Trong mã: \(wanted.note)")
        } else {
            Text("Không bắt buộc. Tối đa \(TransferCode.noteMax) ký tự, tự bỏ dấu.")
        }
    }

    private func buttons(_ scroller: ScrollViewProxy) -> some View {
        VStack(spacing: Space.m) {
            Button { create(scroller) } label: {
                Text("Tạo QR").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .disabled(!canCreate)
            if !isEmpty {
                Button { reset(scroller) } label: {
                    Text("Về mã mặc định").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            }
        }
        .font(.body.weight(.semibold))
        .controlSize(.large)
    }

    private func create(_ scroller: ScrollViewProxy) {
        guard canCreate else { return }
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
}
