import Foundation
import Observation

// Chi tiêu cá nhân: what the API gives (D:\Tool\ExtensionApi\src\expenses\router.ts). Amounts are VND, whole.

/// A period of spending ("Tháng 12"): money at its start, then money added and spent until it is stopped.
nonisolated struct ExpenseCycle: Codable, Sendable, Identifiable, Hashable {
    var id: String
    var name: String
    var startAmount: Int
    var startedAt: Date
    var endedAt: Date?
    /// The money really there when it was stopped (the next cycle's start).
    var endAmount: Int?
    /// The running cycle (one at most): money is added and spent only there.
    var active: Bool
    var added: Int
    var spent: Int

    /// Money of the cycle: its start and everything added.
    var total: Int { startAmount + added }
    /// What is left: the money of the cycle minus what was spent.
    var balance: Int { total - spent }
    /// The part left, 0...1 (0 when nothing was ever there, or more was spent than there was).
    var remaining: Double { total > 0 ? min(1, max(0, Double(balance) / Double(total))) : 0 }
}

/// Money added to a cycle (`income`, with where it came from) or spent (`spending`, in a category).
nonisolated struct ExpenseEntry: Codable, Sendable, Identifiable, Hashable {
    nonisolated enum Kind: String, Codable, Sendable {
        case income = "in"
        case spending = "out"
    }

    var id: String
    var cycleId: String
    var kind: Kind
    var amount: Int
    var note: String?
    var categoryId: String?
    /// The day it happened.
    var at: Date
    var createdAt: Date
}

/// A category of spending, the person's own, kept from one cycle to the next.
nonisolated struct ExpenseCategory: Codable, Sendable, Identifiable, Hashable {
    var id: String
    var name: String
    /// "#RRGGBB".
    var color: String
}

// the bodies of the calls (nil fields are left out)
private nonisolated struct NewCycleBody: Encodable, Sendable { var name: String; var startAmount: Int }
private nonisolated struct RenameBody: Encodable, Sendable { var name: String }
private nonisolated struct CloseBody: Encodable, Sendable { var amount: Int; var name: String }
private nonisolated struct EntryBody: Encodable, Sendable {
    var kind: String?
    var amount: Int
    var note: String
    var categoryId: String?
    var at: Date?
}
private nonisolated struct CategoryBody: Encodable, Sendable { var name: String; var color: String }

private nonisolated struct CyclesAnswer: Decodable, Sendable { var cycles: [ExpenseCycle] }
private nonisolated struct CycleAnswer: Decodable, Sendable { var cycle: ExpenseCycle }
private nonisolated struct DetailAnswer: Decodable, Sendable { var cycle: ExpenseCycle; var entries: [ExpenseEntry] }
private nonisolated struct CloseAnswer: Decodable, Sendable { var closed: ExpenseCycle; var cycle: ExpenseCycle }
private nonisolated struct EntryAnswer: Decodable, Sendable { var entry: ExpenseEntry; var cycle: ExpenseCycle }
private nonisolated struct CategoriesAnswer: Decodable, Sendable { var categories: [ExpenseCategory] }
private nonisolated struct CategoryAnswer: Decodable, Sendable {
    var category: ExpenseCategory
    var categories: [ExpenseCategory]
}

/// Chi tiêu cá nhân for the whole app: the cycles, each one's money added and spent, the categories. Kept in the
/// cache so the screens show them at once (and offline); the server stays the source of truth.
@Observable
final class ExpenseStore {
    let api: APIClient

    /// Newest first; the running one (if any) is the first.
    private(set) var cycles: [ExpenseCycle] = []
    private(set) var categories: [ExpenseCategory] = []
    /// A cycle's money added and spent, newest first (by cycle id).
    private(set) var entries: [String: [ExpenseEntry]] = [:]
    /// The server has given the cycles since sign-in: until then an empty list means "not known yet".
    private(set) var loaded = false
    private(set) var categoriesLoaded = false

    private static let cyclesKey = "expenses.cycles"
    private static let categoriesKey = "expenses.categories"
    private static func entriesKey(_ id: String) -> String { "expenses.cycle.\(id)" }

    init(api: APIClient) {
        self.api = api
        cycles = Cache.read([ExpenseCycle].self, Self.cyclesKey) ?? []
        categories = Cache.read([ExpenseCategory].self, Self.categoriesKey) ?? []
    }

    var running: ExpenseCycle? { cycles.first { $0.active } }

    func cycle(_ id: String) -> ExpenseCycle? { cycles.first { $0.id == id } }

    func category(_ id: String?) -> ExpenseCategory? {
        guard let id else { return nil }
        return categories.first { $0.id == id }
    }

    /// The cycle's money added and spent: what is known (cached or loaded).
    func entries(of id: String) -> [ExpenseEntry]? {
        if let list = entries[id] { return list }
        return Cache.read([ExpenseEntry].self, Self.entriesKey(id))
    }

    // ---- loading ----

    /// The cycles and the categories.
    func load() async throws {
        async let c: CyclesAnswer = api.send("GET", "expenses/cycles")
        async let k: CategoriesAnswer = api.send("GET", "expenses/categories")
        let (cyclesAnswer, categoriesAnswer) = try await (c, k)
        setCycles(cyclesAnswer.cycles)
        setCategories(categoriesAnswer.categories)
        loaded = true
    }

    func loadCategories() async throws {
        let a: CategoriesAnswer = try await api.send("GET", "expenses/categories")
        setCategories(a.categories)
    }

    /// The cycles and categories, then the running cycle's money added and spent (the tabs of Chi tiêu's menu).
    func loadRunning() async throws {
        try await load()
        if let running { try await loadCycle(running.id) }
    }

    /// One cycle with its money added and spent.
    func loadCycle(_ id: String) async throws {
        let a: DetailAnswer = try await api.send("GET", "expenses/cycles/\(id)")
        put(a.cycle)
        setEntries(a.entries, of: id)
    }

    // ---- cycles ----

    /// The first running cycle.
    @discardableResult
    func createCycle(name: String, startAmount: Int) async throws -> ExpenseCycle {
        let a: CycleAnswer = try await api.send(
            "POST", "expenses/cycles", json: NewCycleBody(name: name, startAmount: startAmount))
        put(a.cycle)
        setEntries([], of: a.cycle.id)
        return a.cycle
    }

    func rename(_ id: String, to name: String) async throws {
        let a: CycleAnswer = try await api.send("PATCH", "expenses/cycles/\(id)", json: RenameBody(name: name))
        put(a.cycle)
    }

    /// "Dừng và mở chu kỳ mới": the running cycle ends with the money really there, which starts the new one.
    func close(_ id: String, amount: Int, newName: String) async throws -> ExpenseCycle {
        let a: CloseAnswer = try await api.send(
            "POST", "expenses/cycles/\(id)/close", json: CloseBody(amount: amount, name: newName))
        put(a.closed)
        put(a.cycle)
        setEntries([], of: a.cycle.id)
        return a.cycle
    }

    // ---- money added and spent ----

    func add(
        _ kind: ExpenseEntry.Kind, to cycleId: String, amount: Int, note: String, categoryId: String?, at: Date
    ) async throws {
        let body = EntryBody(kind: kind.rawValue, amount: amount, note: note, categoryId: categoryId, at: at)
        let a: EntryAnswer = try await api.send("POST", "expenses/cycles/\(cycleId)/entries", json: body)
        put(a.cycle)
        var list = entries(of: cycleId) ?? []
        list.append(a.entry)
        setEntries(list, of: cycleId)
    }

    func update(_ entry: ExpenseEntry, amount: Int, note: String, categoryId: String?, at: Date) async throws {
        let body = EntryBody(kind: nil, amount: amount, note: note, categoryId: categoryId, at: at)
        let a: EntryAnswer = try await api.send("PATCH", "expenses/entries/\(entry.id)", json: body)
        put(a.cycle)
        var list = entries(of: entry.cycleId) ?? []
        if let i = list.firstIndex(where: { $0.id == entry.id }) { list[i] = a.entry } else { list.append(a.entry) }
        setEntries(list, of: entry.cycleId)
    }

    func delete(_ entry: ExpenseEntry) async throws {
        let a: CycleAnswer = try await api.send("DELETE", "expenses/entries/\(entry.id)")
        put(a.cycle)
        setEntries((entries(of: entry.cycleId) ?? []).filter { $0.id != entry.id }, of: entry.cycleId)
    }

    // ---- categories ----

    /// A new category, or *existing* changed.
    @discardableResult
    func saveCategory(_ existing: ExpenseCategory?, name: String, color: String) async throws -> ExpenseCategory {
        let body = CategoryBody(name: name, color: color)
        let a: CategoryAnswer = if let existing {
            try await api.send("PATCH", "expenses/categories/\(existing.id)", json: body)
        } else {
            try await api.send("POST", "expenses/categories", json: body)
        }
        setCategories(a.categories)
        return a.category
    }

    func deleteCategory(_ category: ExpenseCategory) async throws {
        let _: Empty = try await api.send("DELETE", "expenses/categories/\(category.id)")
        setCategories(categories.filter { $0.id != category.id })
    }

    /// Signed out: nothing of the account stays (the cache is cleared by the sign-out itself).
    func reset() {
        cycles = []
        categories = []
        entries = [:]
        loaded = false
        categoriesLoaded = false
    }

    // ---- state ----

    private func setCycles(_ list: [ExpenseCycle]) {
        cycles = list.sorted { a, b in
            if a.active != b.active { return a.active }
            return a.startedAt > b.startedAt
        }
        Cache.write(cycles, Self.cyclesKey)
    }

    /// One cycle as the server has it now (its totals changed, it was renamed, stopped or made).
    private func put(_ cycle: ExpenseCycle) {
        var list = cycles
        if let i = list.firstIndex(where: { $0.id == cycle.id }) { list[i] = cycle } else { list.append(cycle) }
        setCycles(list)
    }

    private func setEntries(_ list: [ExpenseEntry], of id: String) {
        let sorted = list.sorted { a, b in a.at != b.at ? a.at > b.at : a.createdAt > b.createdAt }
        entries[id] = sorted
        Cache.write(sorted, Self.entriesKey(id))
    }

    private func setCategories(_ list: [ExpenseCategory]) {
        categories = list
        categoriesLoaded = true
        Cache.write(list, Self.categoriesKey)
    }
}
