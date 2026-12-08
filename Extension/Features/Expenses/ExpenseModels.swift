import Foundation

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
