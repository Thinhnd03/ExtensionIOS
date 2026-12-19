import SwiftUI

/// Quản lý lương: the years made, newest first, each with its salaries, the money sent home and the rent (*** until
/// the eye is tapped and Face ID said yes); a tap opens the year, "+" adds one. Saved on the server for the signed-in
/// account.
struct SalaryYearsScreen: View {
    @Environment(SalaryStore.self) private var store
    @Environment(\.locale) private var locale
    @State private var adding = false
    @State private var deleting: SalaryYear?
    @State private var error: String?
    @State private var failed = false

    var body: some View {
        content
            .navigationTitle("Quản lý lương")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !store.years.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) { AmountsEye() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Thêm năm", systemImage: "plus") { adding = true }
                        .disabled(!store.loaded && store.years.isEmpty)
                }
            }
            .sheet(isPresented: $adding) { NewSalaryYearSheet() }
            .confirmationDialog(
                Text("Xoá năm \(String(deleting?.year ?? 0))?"),
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                titleVisibility: .visible,
                presenting: deleting
            ) { year in
                Button("Xoá năm", role: .destructive) { delete(year) }
                Button("Huỷ", role: .cancel) {}
            } message: { _ in
                Text("Mọi tháng đã nhập trong năm này sẽ bị xoá và không khôi phục được.")
            }
            .refreshable { await load() }
            .task { await load() }
            .errorAlert($error)
    }

    @ViewBuilder private var content: some View {
        if store.years.isEmpty {
            if !store.loaded && !failed {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                EmptyState(
                    title: "Chưa có năm nào", symbol: "banknote",
                    text: String(localized: "Thêm một năm rồi nhập lương từng tháng để theo dõi thu nhập và tiền gửi về nhà.", bundle: .app),
                    action: EmptyAction(title: "Thêm năm", symbol: "plus") { adding = true })
            }
        } else {
            List {
                ForEach(store.years) { year in
                    NavigationLink {
                        SalaryYearScreen(year: year.year)
                    } label: {
                        YearRow(year: year, hidden: !store.amountsShown)
                    }
                    .swipeActions {
                        Button("Xoá", systemImage: "trash", role: .destructive) { deleting = year }
                    }
                }
            }
        }
    }

    private func load() async {
        do {
            try await store.load()
            failed = false
        } catch {
            failed = true
            if !error.isCancellation, store.years.isEmpty { self.error = error.shownText }
        }
    }

    private func delete(_ year: SalaryYear) {
        Task {
            do {
                try await store.deleteYear(year.year)
            } catch {
                self.error = error.shownText
            }
        }
    }
}

/// A year in the list: the year, its salaries under it, then the money sent home and the rent (each when written).
private struct YearRow: View {
    let year: SalaryYear
    let hidden: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(verbatim: String(year.year))
                .font(.title3.bold().monospacedDigit())
            Text(verbatim: Money.shown(year.totalSalary, hidden: hidden, locale))
                .font(.headline.monospacedDigit())
                .foregroundStyle(SalaryColors.salary)
                .contentTransition(.numericText())
            VStack(alignment: .leading, spacing: Space.xxs) {
                if year.totalHome > 0 {
                    Text("Gửi về nhà: \(Money.shown(year.totalHome, hidden: hidden, locale))")
                        .foregroundStyle(SalaryColors.home)
                }
                if year.totalRent > 0 {
                    Text("Tiền thuê nhà: \(Money.shown(year.totalRent, hidden: hidden, locale))")
                        .foregroundStyle(SalaryColors.rent)
                }
            }
            .font(.footnote.monospacedDigit())
            .contentTransition(.numericText())
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.vertical, Space.xs)
        .accessibilityElement(children: .combine)
    }
}

/// A new year: this year by default, any year not made yet.
private struct NewSalaryYearSheet: View {
    @Environment(SalaryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var year = Calendar.current.component(.year, from: .now)
    @State private var busy = false
    @State private var error: String?

    private static let years = Array((2000...2100).reversed())

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Năm", selection: $year) {
                        ForEach(Self.years, id: \.self) { y in
                            Text(verbatim: String(y)).tag(y)
                        }
                    }
                    .pickerStyle(.wheel)
                    .labelsHidden()
                } footer: {
                    if taken {
                        Text("Đã có năm \(String(year)).")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Thêm năm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: save).disabled(busy || taken)
                }
            }
            .errorAlert($error)
        }
        .presentationDetents([.medium])
    }

    private var taken: Bool { store.year(year) != nil }

    private func save() {
        guard !taken, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await store.addYear(year)
                dismiss()
            } catch {
                self.error = error.shownText
            }
        }
    }
}
