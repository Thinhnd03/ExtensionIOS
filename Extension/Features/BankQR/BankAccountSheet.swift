import SwiftUI

/// "Tài khoản nhận tiền": the account the code is for (its bank, its number, the name to show), set once.
struct BankAccountSheet: View {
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

/// The banks, the most used first; found by name or by the short code people know ("VCB").
private struct BankPicker: View {
    @Binding var selection: String
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        List {
            if searching {
                rows(Bank.matching(query))
            } else {
                Section("Phổ biến") { rows(Bank.popular) }
                Section("Ngân hàng khác") { rows(Bank.others) }
            }
        }
        .overlay {
            if searching, Bank.matching(query).isEmpty {
                EmptyState(title: "Không tìm thấy ngân hàng", symbol: "magnifyingglass")
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Tìm ngân hàng"))
        .autocorrectionDisabled()
        .navigationTitle("Ngân hàng")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func rows(_ banks: [Bank]) -> some View {
        ForEach(banks) { bank in
            Button {
                selection = bank.bin
                dismiss()
            } label: {
                HStack(spacing: Space.s) {
                    Text(verbatim: bank.name).foregroundStyle(Color.primary)
                    Spacer(minLength: Space.s)
                    if bank.bin == selection {
                        Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(.tint)
                    }
                }
                .contentShape(.rect)
            }
            .accessibilityAddTraits(bank.bin == selection ? .isSelected : [])
        }
    }
}
