import SwiftUI

/// "Tháng X năm YYYY": the salary received (needed), the money sent home and the rent (each may be left empty: not
/// written, unlike 0), written or changed; a month written can be cleared back to "Chưa nhập", after a confirmation.
struct SalaryMonthSheet: View {
    let year: Int
    let month: Int
    @Environment(SalaryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var salary: Int?
    @State private var home: Int?
    @State private var rent: Int?
    @State private var filled = false
    @State private var clearing = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AmountField(amount: $salary, autofocus: written == nil)
                } header: {
                    Text("Tiền lương đã nhận")
                }
                Section {
                    AmountField(amount: $home)
                } header: {
                    Text("Tiền gửi về nhà")
                }
                Section {
                    AmountField(amount: $rent)
                } header: {
                    Text("Tiền thuê nhà")
                } footer: {
                    Text("Không bắt buộc. Được thống kê riêng, không trừ vào tiền lương.")
                }
                if written != nil {
                    Section {
                        Button("Xoá dữ liệu tháng này", systemImage: "trash", role: .destructive) { clearing = true }
                            .disabled(busy)
                    }
                }
            }
            .navigationTitle(Text("\(Money.monthName(month, locale)) năm \(String(year))"))
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: save)
                        .disabled(busy || salary == nil || !changed)
                }
            }
            .alert(Text("Xoá dữ liệu \(Money.monthName(month, locale))?"), isPresented: $clearing) {
                Button("Huỷ", role: .cancel) {}
                Button("Xoá", role: .destructive, action: clear)
            } message: {
                Text("Tháng này sẽ trở về “Chưa nhập”.")
            }
            .errorAlert($error)
            .onAppear(perform: fill)
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(busy)
    }

    private var written: SalaryMonth? { store.year(year)?.month(month) }

    /// Something differs from what is saved (nothing to save otherwise).
    private var changed: Bool {
        guard let written else { return true }
        return salary.map { Int64($0) } != written.salary || home.map { Int64($0) } != written.home
            || rent.map { Int64($0) } != written.rent
    }

    /// What is saved, once, when the sheet opens.
    private func fill() {
        guard !filled else { return }
        filled = true
        if let written {
            salary = Int(written.salary)
            home = written.home.map { Int($0) }
            rent = written.rent.map { Int($0) }
        }
    }

    private func save() {
        guard let salary, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await store.saveMonth(
                    month, of: year, salary: Int64(salary), home: home.map { Int64($0) }, rent: rent.map { Int64($0) })
                dismiss()
            } catch {
                self.error = error.shownText
            }
        }
    }

    private func clear() {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await store.clearMonth(month, of: year)
                dismiss()
            } catch {
                self.error = error.shownText
            }
        }
    }
}
