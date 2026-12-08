import SwiftUI

/// The tabs of Chi tiêu's own menu.
nonisolated enum ExpenseTab: Hashable, Sendable {
    case entry, history, report, cycles, home
}

/// Chi tiêu cá nhân as an app of its own: its menu (Ghi chi, Khoản chi, Báo cáo, Chu kỳ) and "Trang chủ", back to
/// the app's menu on Chat. Shown only after Face ID / the passcode (again after the app was in the background).
struct ExpenseTabs: View {
    @Environment(AppRouter.self) private var router
    @Environment(ExpenseStore.self) private var store
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var router = router
        Group {
            if router.expensesUnlocked {
                TabView(selection: $router.expensesTab) {
                    Tab("Ghi chi", systemImage: "square.and.pencil", value: ExpenseTab.entry) {
                        NavigationStack { QuickEntryScreen() }
                    }
                    Tab("Khoản chi", systemImage: "list.bullet", value: ExpenseTab.history) {
                        NavigationStack { ExpenseHistoryScreen() }
                    }
                    Tab("Báo cáo", systemImage: "chart.pie.fill", value: ExpenseTab.report) {
                        NavigationStack { ExpenseReportScreen() }
                    }
                    Tab("Chu kỳ", systemImage: "calendar", value: ExpenseTab.cycles) {
                        NavigationStack { ExpensesScreen() }
                    }
                    Tab("Trang chủ", systemImage: "house.fill", value: ExpenseTab.home) {
                        Color.clear // never shown: the tab goes back to the app's menu
                    }
                }
                .tabBarMinimizeBehavior(.onScrollDown)
                .onChange(of: router.expensesTab) { old, new in
                    guard new == .home else { return }
                    router.expensesTab = old == .home ? .entry : old
                    router.closeExpenses()
                }
                .transition(.opacity)
            } else {
                ExpenseLock()
                    .transition(.opacity)
            }
        }
        .animation(.smooth, value: router.expensesUnlocked)
        // the app came back (or opened again on Chi tiêu): Face ID by itself, once
        .onChange(of: phase, initial: true) { _, now in
            if now == .active, !router.expensesUnlocked, !router.expensesAsked {
                Task { await router.unlockExpenses() }
            }
        }
    }
}

/// Chi tiêu locked: Face ID / the passcode to open it, or back to the app's menu.
private struct ExpenseLock: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(spacing: Space.xl) {
            EmptyState(
                title: "Chi tiêu cá nhân", symbol: "lock.fill",
                text: String(localized: "Xác thực bằng Face ID hoặc mật mã để mở.", bundle: .app),
                action: EmptyAction(title: "Mở khoá", symbol: "faceid") {
                    Task { await router.unlockExpenses() }
                })
            Button("Về trang chủ", systemImage: "house") { router.closeExpenses() }
                .buttonStyle(.glass)
                .controlSize(.large)
                .padding(.bottom, Space.xl)
        }
    }
}

/// While no cycle runs: the button to start one (each tab of Chi tiêu shows it).
private struct NoRunningCycle: View {
    @Environment(ExpenseStore.self) private var store
    @State private var creating = false

    var body: some View {
        Group {
            if !store.loaded && store.cycles.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                EmptyState(
                    title: "Chưa có chu kỳ đang chạy", symbol: "chart.pie",
                    text: String(localized: "Tạo chu kỳ với số tiền đang có để bắt đầu ghi chi tiêu.", bundle: .app),
                    action: EmptyAction(title: "Tạo chu kỳ", symbol: "plus") { creating = true })
            }
        }
        .sheet(isPresented: $creating) { NewCycleSheet() }
    }
}

/// "Ghi chi", the tab Chi tiêu opens on: the amount (keyboard up at once), the category, the day, a note, then
/// "Lưu khoản chi"; the form is emptied for the next one. The balance (*** until shown) at the top.
struct QuickEntryScreen: View {
    @Environment(ExpenseStore.self) private var store
    @Environment(\.locale) private var locale
    @State private var amount: Int?
    @State private var categoryId: String?
    @State private var day = Date.now
    @State private var note = ""
    @State private var hidden = true
    @State private var busy = false
    @State private var saved = 0
    @State private var newCategory = false
    @State private var error: String?

    var body: some View {
        Group {
            if let cycle = store.running {
                form(cycle)
            } else {
                NoRunningCycle()
            }
        }
        .navigationTitle("Ghi chi")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if store.running != nil {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: save)
                        .disabled(busy || !valid)
                }
            }
        }
        .sheet(isPresented: $newCategory) {
            CategoryEditor(category: nil) { c in categoryId = c.id }
        }
        .sensoryFeedback(.success, trigger: saved)
        .errorAlert($error)
        .task { try? await store.loadRunning() }
    }

    private func form(_ cycle: ExpenseCycle) -> some View {
        Form {
            Section {
                HStack(spacing: Space.s) {
                    VStack(alignment: .leading, spacing: Space.xxs) {
                        Text(verbatim: cycle.name)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(verbatim: hidden ? "***" : Money.text(cycle.balance, locale))
                            .font(.title3.bold().monospacedDigit())
                            .foregroundStyle(cycle.balance < 0 && !hidden ? Color.red : Color.primary)
                            .contentTransition(.numericText())
                    }
                    Spacer(minLength: Space.s)
                    Button {
                        withAnimation(.smooth) { hidden.toggle() }
                    } label: {
                        Image(systemName: hidden ? "eye.slash" : "eye")
                            .frame(width: Size.control, height: Size.control)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, -Space.m) // a 44 pt target that does not make the card taller
                    .accessibilityLabel(Text(hidden ? LocalizedStringKey("Hiện số dư") : LocalizedStringKey("Ẩn số dư")))
                    PiggyBank(fraction: cycle.remaining)
                        .frame(width: Size.control)
                }
                .cardInsets()
            } header: {
                Text("Số dư hiện tại")
            }
            Section("Số tiền") {
                AmountField(prompt: "0", amount: $amount, autofocus: true)
            }
            Section("Danh mục") {
                if store.categories.isEmpty {
                    Text("Chưa có danh mục nào. Tạo một danh mục để ghi khoản chi.")
                        .foregroundStyle(.secondary)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: Space.s)], spacing: Space.s) {
                        ForEach(store.categories) { c in
                            Button { categoryId = c.id } label: {
                                CategoryChip(category: c, selected: c.id == categoryId)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .cardInsets()
                }
                Button("Danh mục mới", systemImage: "plus") { newCategory = true }
            }
            Section {
                DatePicker("Ngày", selection: $day, in: ...Date.now, displayedComponents: .date)
            }
            Section("Ghi chú") {
                TextField("Không bắt buộc", text: $note)
                    .submitLabel(.done)
            }
            Section {
                Button(action: save) {
                    Text("Lưu khoản chi")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .disabled(busy || !valid)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var cleanNote: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var valid: Bool {
        guard let amount, amount > 0 else { return false }
        return categoryId != nil
    }

    private func save() {
        guard let cycle = store.running, let amount, valid, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await store.add(
                    .spending, to: cycle.id, amount: amount, note: cleanNote, categoryId: categoryId, at: day)
                // ready for the next one (same category: often several in a row)
                self.amount = nil
                note = ""
                day = .now
                saved += 1
            } catch {
                self.error = error.shownText
            }
        }
    }
}

/// "Khoản chi": the running cycle's money added and spent, newest first (a tap changes one, a swipe deletes it), and
/// "Thêm tiền".
struct ExpenseHistoryScreen: View {
    @Environment(ExpenseStore.self) private var store
    @State private var editing: EntryEditor.Target?
    @State private var error: String?

    var body: some View {
        Group {
            if let cycle = store.running {
                List {
                    HistorySection(
                        entries: store.entries(of: cycle.id) ?? [], editable: true, store: store,
                        edit: { editing = .edit($0) }, delete: delete)
                }
            } else {
                NoRunningCycle()
            }
        }
        .navigationTitle("Khoản chi")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let cycle = store.running {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Thêm tiền", systemImage: "plus") { editing = .new(cycle.id, .income) }
                }
            }
        }
        .sheet(item: $editing) { target in EntryEditor(target: target) }
        .errorAlert($error)
        .refreshable { try? await store.loadRunning() }
        .task { try? await store.loadRunning() }
    }

    private func delete(_ entry: ExpenseEntry) {
        Task {
            do { try await store.delete(entry) } catch { self.error = error.shownText }
        }
    }
}

/// "Báo cáo": the running cycle's balance and piggy bank, its spending per day and by category.
struct ExpenseReportScreen: View {
    @Environment(ExpenseStore.self) private var store
    @State private var hidden = true

    var body: some View {
        Group {
            if let cycle = store.running {
                List {
                    Section {
                        BalanceCard(cycle: cycle, hidden: $hidden)
                            .cardInsets()
                    }
                    CycleCharts(spending: (store.entries(of: cycle.id) ?? []).filter { $0.kind == .spending }, store: store)
                }
            } else {
                NoRunningCycle()
            }
        }
        .navigationTitle("Báo cáo")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { try? await store.loadRunning() }
        .task { try? await store.loadRunning() }
    }
}
