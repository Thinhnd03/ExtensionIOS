import SwiftUI

/// "Tài khoản nhận tiền": the account the code is for (its bank, its number, the name to show), set once.
struct ReceivingAccountSheet: View {
    let account: ReceivingAccount?
    /// The account to keep; nil: taken away.
    let save: (ReceivingAccount?) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typesNumber: Bool
    @State private var bin: String
    @State private var number: String
    @State private var holder: String

    init(account: ReceivingAccount?, save: @escaping (ReceivingAccount?) -> Void) {
        self.account = account
        self.save = save
        _bin = State(initialValue: account?.bin ?? "")
        _number = State(initialValue: account?.number ?? "")
        _holder = State(initialValue: account?.holder ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        BankPicker(selection: $bin)
                    } label: {
                        LabeledContent("Ngân hàng") {
                            if let bank = Bank.of(bin) { Text(verbatim: bank.name) } else { Text("Chọn ngân hàng") }
                        }
                    }
                    LabeledContent("Số tài khoản") {
                        TextField("Nhập số tài khoản", text: $number)
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.numbersAndPunctuation)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .focused($typesNumber)
                    }
                } footer: {
                    // judged once the field is left, not at its first digit
                    if !typesNumber, !cleanNumber.isEmpty, !ReceivingAccount.isNumber(cleanNumber) {
                        Text("Số tài khoản có từ 6 đến 19 chữ số hoặc chữ cái không dấu.").foregroundStyle(.red)
                    } else {
                        Text("Chỉ lưu trên điện thoại này, không gửi đi đâu. Lưu xong, bạn nên tự quét thử một lần.")
                    }
                }
                Section {
                    TextField("Không bắt buộc", text: $holder)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                } header: {
                    Text("Tên chủ tài khoản")
                } footer: {
                    Text("Chỉ hiện dưới mã QR. Khi quét, ứng dụng ngân hàng tự hiện tên thật.")
                }
                if account != nil {
                    Section {
                        Button("Xoá tài khoản này", role: .destructive) {
                            save(nil)
                            dismiss()
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Tài khoản nhận tiền")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: keep)
                        .disabled(Bank.of(bin) == nil || !ReceivingAccount.isNumber(cleanNumber))
                }
            }
        }
        .presentationDetents([.large])
    }

    private var cleanNumber: String { ReceivingAccount.number(from: number) }

    private func keep() {
        let name = holder.trimmingCharacters(in: .whitespacesAndNewlines)
        save(ReceivingAccount(bin: bin, number: cleanNumber, holder: name))
        dismiss()
    }
}
