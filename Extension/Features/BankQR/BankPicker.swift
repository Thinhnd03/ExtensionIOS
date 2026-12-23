import SwiftUI

/// The banks, the most used first; found by name or by the short code people know ("VCB").
struct BankPicker: View {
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
